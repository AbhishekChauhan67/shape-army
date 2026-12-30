extends Node
## Music and pooled sound effects. If a file is missing or audio is unavailable
## the game simply stays silent.

const DIR := "res://assets/audio/"
const VOICES := 14
## Minimum gap between two plays of the same sound, so 300 swords
## do not become white noise.
const GAPS := {"melee": 0.07, "arrow": 0.08, "impact": 0.07, "charge": 0.25, "death": 0.09, "blast": 0.12, "heal": 0.2, "coin": 0.05}
const FILES := ["melee", "arrow", "impact", "charge", "death", "victory", "defeat", "click", "place", "deny", "horn", "war_start", "blast", "heal", "coin", "buy", "whoosh"]
const TRACKS := ["menu", "deploy", "battle", "victory", "defeat"]

var _sounds := {}
var _music := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
var _music_player: AudioStreamPlayer      # the one fading in or playing
var _music_old: AudioStreamPlayer         # the one fading out
var _fade: Tween
var _track := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "SFX"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	for f in FILES:
		_sounds[f] = _load(f)
	for m in TRACKS:
		var s := _load("music_" + m) as AudioStreamWAV
		if s:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_end = int(s.get_length() * s.mix_rate)
			_music[m] = s
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	for i in 2:
		_music_old = _music_player
		_music_player = AudioStreamPlayer.new()
		_music_player.bus = "Music"
		add_child(_music_player)
	apply_volumes()
	EventManager.settings_changed.connect(apply_volumes)


func _load(file: String) -> AudioStream:
	var path := DIR + file + ".wav"
	return load(path) if ResourceLoader.exists(path) else null


func apply_volumes() -> void:
	var s: Dictionary = SaveManager.data.settings
	for pair in [["Master", s.master], ["Music", s.music], ["SFX", s.sfx]]:
		var bus := AudioServer.get_bus_index(pair[0])
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(pair[1], 0.0001)))
		AudioServer.set_bus_mute(bus, pair[1] <= 0.001)


func play(sound: String, volume_db := 0.0, vary := 0.08) -> void:
	var stream: AudioStream = _sounds.get(sound)
	if stream == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last.get(sound, -10.0) < GAPS.get(sound, 0.0):
		return
	_last[sound] = now
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - vary, 1.0 + vary)
	p.play()


## Crossfades to another track. An empty name fades out to silence.
func music(track: String, fade := 0.9, delay := 0.0) -> void:
	if track == _track:
		return
	_track = track
	var out := _music_player
	_music_player = _music_old
	_music_old = out
	if _fade:
		_fade.kill()
	_fade = create_tween().set_parallel()
	_fade.tween_property(out, "volume_db", -50.0, fade).set_ease(Tween.EASE_IN)
	_fade.tween_callback(out.stop).set_delay(fade)
	_music_player.stop()
	if _music.has(track):
		_music_player.stream = _music[track]
		_music_player.volume_db = -50.0
		_fade.tween_callback(_music_player.play).set_delay(delay)
		_fade.tween_property(_music_player, "volume_db", 0.0, fade).set_delay(delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)


func current_track() -> String:
	return _track
