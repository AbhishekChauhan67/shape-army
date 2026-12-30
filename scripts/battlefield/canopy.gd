class_name Canopy
extends Node2D
## Jungle treetops, drawn above the soldiers so that they really disappear
## between the trees. Swaying costs nothing: the graphics card does it.

const SWAY := "
shader_type canvas_item;
void vertex() {
	float k = float(INSTANCE_ID);
	VERTEX += vec2(sin(TIME * 1.1 + k * 0.7), cos(TIME * 0.8 + k * 1.3)) * 0.09;
}"


func setup(theme: String, terrain: Terrain) -> void:
	var col: Color = Ground.THEMES[theme].tree if Ground.THEMES.has(theme) else Ground.THEMES.meadow.tree
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SWAY
	var layers: Array[Batch] = []
	for i in 4:
		var b := Batch.new().setup(ShapeLib.disc_mesh())
		b.material = mat
		b.begin()
		add_child(b)
		layers.append(b)
	var rng := RandomNumberGenerator.new()
	for f in terrain.features:
		if f.type != "jungle":
			continue
		rng.seed = int(f.x * 5 + f.y)
		var gap := 35.0
		var row := 0
		var y: float = -f.ry
		while y <= f.ry:
			var x: float = -f.rx + (gap / 2.0 if row % 2 else 0.0)
			while x <= f.rx:
				if Vector2(x / f.rx, y / f.ry).length_squared() < 0.97:
					var p := Vector2(f.x + x, f.y + y) + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4))
					var r := rng.randf_range(10.5, 14.5)
					var c := col.lightened(rng.randf() * 0.1).darkened(rng.randf() * 0.12)
					layers[0].add(p + Vector2(7, 9), 0, r, r, Color(0, 0, 0, 0.3))
					layers[1].add(p + Vector2(0, 5), 0, r, r, c.darkened(0.5))
					layers[2].add(p, 0, r, r, c)
					layers[3].add(p - Vector2(r, r) * 0.22, 0, r * 0.55, r * 0.55, c.lightened(0.12))
				x += gap
			y += gap * 0.86
			row += 1
	for b in layers:
		b.commit()
