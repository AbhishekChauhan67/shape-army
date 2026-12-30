// Turns Godot's recording (motion JPEG + PCM in an AVI) into an H.264 MP4.
//   swift encode.swift in.avi out.mp4 fps bitrate
import AVFoundation
import AppKit

let a = CommandLine.arguments
let data = try! Data(contentsOf: URL(fileURLWithPath: a[1]), options: .mappedIfSafe)
let fps = Int32(a[3])!, bitrate = Int(a[4])!
func u32(_ o: Int) -> Int { (0..<4).reduce(0) { $0 | Int(data[o + $1]) << (8 * $1) } }
func u16(_ o: Int) -> Int { Int(data[o]) | Int(data[o + 1]) << 8 }
func tag(_ o: Int) -> String { String(bytes: data[o..<o + 4], encoding: .isoLatin1)! }

var frames: [Range<Int>] = [], sound: [Range<Int>] = [], format = 0, sawAudio = false
func walk(_ from: Int, _ to: Int) {
    var o = from
    while o + 8 <= to {
        let t = tag(o), n = u32(o + 4), body = o + 8
        if t == "RIFF" || t == "LIST" { walk(body + 4, min(to, body + n)) }
        else if t == "strh" { sawAudio = tag(body) == "auds" }
        else if t == "strf" && sawAudio { format = body }
        else if t.hasSuffix("db") || t.hasSuffix("dc") { frames.append(body..<min(to, body + n)) }
        else if t.hasSuffix("wb") { sound.append(body..<min(to, body + n)) }
        o = body + n + (n & 1)
    }
}
walk(0, data.count)
let channels = u16(format + 2), rate = u32(format + 4), bits = u16(format + 14)
let first = NSBitmapImageRep(data: data.subdata(in: frames[0]))!
let w = first.pixelsWide, h = first.pixelsHigh
print("\(frames.count) frames \(w)x\(h), audio \(rate) Hz \(channels) ch \(bits) bit")

let url = URL(fileURLWithPath: a[2])
try? FileManager.default.removeItem(at: url)
let out = try! AVAssetWriter(outputURL: url, fileType: .mp4)
out.shouldOptimizeForNetworkUse = true
let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
    AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel]])
let pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
    AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: channels, AVEncoderBitRateKey: 192000])
out.add(video); out.add(audio)
guard out.startWriting() else { fatalError("\(out.error!)") }
out.startSession(atSourceTime: .zero)

let group = DispatchGroup()
var i = 0
group.enter()
video.requestMediaDataWhenReady(on: DispatchQueue(label: "video")) {
    while video.isReadyForMoreMediaData {
        if i == frames.count { video.markAsFinished(); group.leave(); return }
        autoreleasepool {
            let source = CGImageSourceCreateWithData(data.subdata(in: frames[i]) as CFData, nil)!
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
            var b: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pixels.pixelBufferPool!, &b)
            CVPixelBufferLockBaseAddress(b!, [])
            let c = CGContext(data: CVPixelBufferGetBaseAddress(b!), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b!),
                space: image.colorSpace!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            CVPixelBufferUnlockBaseAddress(b!, [])
            pixels.append(b!, withPresentationTime: CMTime(value: Int64(i), timescale: fps))
        }
        i += 1
    }
}
var desc: CMAudioFormatDescription?
let step = channels * bits / 8
var asbd = AudioStreamBasicDescription(mSampleRate: Double(rate), mFormatID: kAudioFormatLinearPCM,
    mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: UInt32(step), mFramesPerPacket: 1,
    mBytesPerFrame: UInt32(step), mChannelsPerFrame: UInt32(channels), mBitsPerChannel: UInt32(bits), mReserved: 0)
CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &desc)
var k = 0, at: Int64 = 0
group.enter()
audio.requestMediaDataWhenReady(on: DispatchQueue(label: "audio")) {
    while audio.isReadyForMoreMediaData {
        if k == sound.count { audio.markAsFinished(); group.leave(); return }
        let part = data.subdata(in: sound[k]), n = part.count / step
        k += 1
        if n == 0 { continue }
        var block: CMBlockBuffer?, sample: CMSampleBuffer?
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: part.count, blockAllocator: nil, customBlockSource: nil,
            offsetToData: 0, dataLength: part.count, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        part.withUnsafeBytes { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block!, offsetIntoDestination: 0, dataLength: part.count) }
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block!, formatDescription: desc!, sampleCount: n,
            presentationTimeStamp: CMTime(value: at, timescale: Int32(rate)), packetDescriptions: nil, sampleBufferOut: &sample)
        audio.append(sample!)
        at += Int64(n)
    }
}
group.wait()
let done = DispatchSemaphore(value: 0)
out.finishWriting { done.signal() }
done.wait()
print(out.status == .completed ? "wrote \(a[2])" : "failed: \(out.error!)")
exit(out.status == .completed ? 0 : 1)
