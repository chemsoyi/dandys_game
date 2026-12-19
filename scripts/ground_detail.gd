extends RefCounted
## Biome detail on the arena floor, and edges that lift platforms off it.
## Ground detail is made of blobs and broken lines, never rings or discs, because round marks on
## the ground are reserved for attack warnings. It uses its own seed, so it never moves gameplay.

## Maps whose ground is dark: their platform lips are pale; the others get dark lips.
const DARK_GROUND := ["night", "volcano", "core"]


static func add(parent: Node3D, theme_id: String, radius: float) -> Node3D:
	var root := Node3D.new()
	root.name = "GroundDetail"
	parent.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(theme_id + "ground")
	var th := Scenery.theme(theme_id)
	var dark: Color = th["ground_dark"]
	var light: Color = th["ground_light"]
	match theme_id:
		"frost":
			for i in 26:
				_blob(root, _spot(rng, radius), Color(0.93, 0.97, 1.0), rng, 1.6, 0.14)
			for i in 14:
				_crack(root, _spot(rng, radius), Color(0.25, 0.42, 0.62), rng, 0.0)
		"desert":
			for i in 18:
				_ripples(root, _spot(rng, radius), dark.darkened(0.12), rng)
			for i in 10:
				_blob(root, _spot(rng, radius), light.lightened(0.2), rng, 1.8, 0.05)
		"night":
			for i in 14:
				var at := _spot(rng, radius)
				for k in 3:
					var off := Vector3(rng.randf_range(-0.8, 0.8), 0.0, rng.randf_range(-0.8, 0.8))
					_blob(root, at + off, Color(0.3, 0.95, 0.75), rng, 0.45, 0.05, 1.2)
			for i in 12:
				_blob(root, _spot(rng, radius), dark.darkened(0.3), rng, 2.0, 0.04)
		"volcano":
			for i in 14:
				_blob(root, _spot(rng, radius), Color(0.1, 0.07, 0.07), rng, 1.8, 0.05)
			for i in 16:
				_crack(root, _spot(rng, radius), Color(1.0, 0.42, 0.1), rng, 2.2)
		"core":
			for i in 16:
				_crack(root, _spot(rng, radius), Color(0.95, 0.35, 0.85), rng, 1.8)
			for i in 10:
				_blob(root, _spot(rng, radius), dark.darkened(0.35), rng, 1.8, 0.04)
		_:
			for i in 16:
				_blob(root, _spot(rng, radius), dark.lerp(light, 0.2).darkened(0.1), rng, 1.6, 0.04)
			for i in 10:
				_blob(root, _spot(rng, radius), Color(0.48, 0.36, 0.24), rng, 0.9, 0.04)
	for mi: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	CharacterModel.merge_scenery(root)
	return root


## A soft contact shadow round a platform's foot, and a lip at its top edge in a colour that
## stands out from this map's ground (dark on pale maps, pale on dark ones).
static func footing(body: Node3D, r: float, top_h: float, theme_id: String, top_color: Color) -> void:
	var shade := CharacterModel.cylinder(body, r + 0.45, 0.02, Color(0.02, 0.02, 0.05), Vector3.UP * 0.02)
	shade.material_override = CharacterModel.shared_mat(Color(0.02, 0.02, 0.05), 0.0, 0.35)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lip := CharacterModel.cylinder(body, r * 1.05, 0.12, lip_color(theme_id, top_color), Vector3.UP * (top_h - 0.1))
	lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func lip_color(theme_id: String, top_color: Color) -> Color:
	return top_color.lightened(0.45) if theme_id in DARK_GROUND else top_color.darkened(0.55)


static func _spot(rng: RandomNumberGenerator, radius: float) -> Vector3:
	var a := rng.randf() * TAU
	var d := sqrt(rng.randf()) * (radius - 1.0)
	return Vector3(cos(a) * d, 0.0, sin(a) * d)


## An irregular low patch: a few overlapping flattened lumps.
static func _blob(root: Node3D, at: Vector3, color: Color, rng: RandomNumberGenerator, size: float,
		height: float, glow := 0.0) -> void:
	for k in 3:
		var off := Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5)) * size
		var s := Vector3(rng.randf_range(0.6, 1.0), height, rng.randf_range(0.4, 0.8)) * size
		var lump := CharacterModel.sphere(root, 1.0, color, at + off + Vector3.UP * 0.01, s, glow)
		lump.rotation.y = rng.randf() * TAU


## A broken line across the ground (an ice or lava crack, a blight vein).
static func _crack(root: Node3D, at: Vector3, color: Color, rng: RandomNumberGenerator, glow: float) -> void:
	var heading := rng.randf() * TAU
	var p := at
	for k in rng.randi_range(3, 5):
		heading += rng.randf_range(-0.9, 0.9)
		var length := rng.randf_range(0.6, 1.3)
		var dir := Vector3(sin(heading), 0.0, cos(heading))
		CharacterModel.box(root, Vector3(0.07, 0.03, length), color, p + dir * length * 0.5 + Vector3.UP * 0.02,
			Vector3(0.0, heading, 0.0), glow)
		p += dir * length


## Wind ripples in sand: a few parallel wavy bands.
static func _ripples(root: Node3D, at: Vector3, color: Color, rng: RandomNumberGenerator) -> void:
	var heading := rng.randf() * TAU
	var across := Vector3(cos(heading), 0.0, -sin(heading))
	for k in 4:
		var length := rng.randf_range(1.8, 3.0)
		CharacterModel.box(root, Vector3(0.09, 0.03, length), color, at + across * (k * 0.45) + Vector3.UP * 0.02,
			Vector3(0.0, heading + rng.randf_range(-0.08, 0.08), 0.0))
