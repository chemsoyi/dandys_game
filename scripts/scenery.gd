class_name Scenery
extends RefCounted
## Sky, lighting, and the floating island for each map theme.

const THEMES := {
	"garden": {
		"sky_top": Color(0.3, 0.55, 0.95), "sky_horizon": Color(0.78, 0.88, 1.0), "fog": Color(0.75, 0.86, 1.0),
		"ground_dark": Color(0.27, 0.5, 0.2), "ground_light": Color(0.47, 0.7, 0.3), "dirt": Color(0.5, 0.34, 0.22),
		"water": Color(0.25, 0.55, 0.88), "water_glow": 0.0, "ambient": 0.5, "sun": 1.35, "sun_color": Color(1.0, 0.96, 0.88),
		"decor": "flowers", "trees": "round", "tuft": Color(0.4, 0.68, 0.28),
		"pillar": Color(0.52, 0.5, 0.48), "pillar_top": Color(0.36, 0.62, 0.26),
	},
	"frost": {
		"sky_top": Color(0.45, 0.62, 0.92), "sky_horizon": Color(0.88, 0.94, 1.0), "fog": Color(0.85, 0.92, 1.0),
		"ground_dark": Color(0.72, 0.8, 0.9), "ground_light": Color(0.93, 0.96, 1.0), "dirt": Color(0.5, 0.55, 0.66),
		"water": Color(0.35, 0.6, 0.8), "water_glow": 0.0, "ambient": 0.6, "sun": 1.2, "sun_color": Color(0.95, 0.97, 1.0),
		"decor": "snow", "trees": "pine", "tuft": Color(0.6, 0.8, 0.9),
		"pillar": Color(0.6, 0.78, 0.9), "pillar_top": Color(0.95, 0.97, 1.0),
	},
	"desert": {
		"sky_top": Color(0.4, 0.45, 0.85), "sky_horizon": Color(1.0, 0.72, 0.45), "fog": Color(1.0, 0.8, 0.6),
		"ground_dark": Color(0.78, 0.6, 0.38), "ground_light": Color(0.95, 0.8, 0.55), "dirt": Color(0.65, 0.42, 0.25),
		"water": Color(0.25, 0.6, 0.7), "water_glow": 0.0, "ambient": 0.55, "sun": 1.45, "sun_color": Color(1.0, 0.85, 0.65),
		"decor": "cactus", "trees": "cactus", "tuft": Color(0.65, 0.6, 0.3),
		"pillar": Color(0.85, 0.6, 0.4), "pillar_top": Color(0.95, 0.8, 0.55),
	},
	"night": {
		"sky_top": Color(0.04, 0.06, 0.18), "sky_horizon": Color(0.2, 0.2, 0.42), "fog": Color(0.15, 0.18, 0.35),
		"ground_dark": Color(0.1, 0.22, 0.22), "ground_light": Color(0.18, 0.36, 0.32), "dirt": Color(0.18, 0.13, 0.18),
		"water": Color(0.1, 0.15, 0.4), "water_glow": 0.3, "ambient": 0.45, "sun": 0.7, "sun_color": Color(0.6, 0.72, 1.0),
		"decor": "glow", "trees": "round_dark", "tuft": Color(0.2, 0.45, 0.4),
		"pillar": Color(0.3, 0.32, 0.42), "pillar_top": Color(0.2, 0.42, 0.38),
	},
	"volcano": {
		"sky_top": Color(0.25, 0.1, 0.1), "sky_horizon": Color(0.75, 0.35, 0.2), "fog": Color(0.55, 0.3, 0.22),
		"ground_dark": Color(0.2, 0.16, 0.15), "ground_light": Color(0.36, 0.28, 0.24), "dirt": Color(0.14, 0.1, 0.1),
		"water": Color(1.0, 0.4, 0.1), "water_glow": 1.5, "ambient": 0.5, "sun": 1.1, "sun_color": Color(1.0, 0.7, 0.5),
		"decor": "embers", "trees": "dead", "tuft": Color(0.35, 0.3, 0.25),
		"pillar": Color(0.25, 0.22, 0.22), "pillar_top": Color(0.4, 0.3, 0.25),
	},
	"core": {
		"sky_top": Color(0.15, 0.04, 0.22), "sky_horizon": Color(0.55, 0.2, 0.5), "fog": Color(0.4, 0.18, 0.4),
		"ground_dark": Color(0.22, 0.13, 0.28), "ground_light": Color(0.38, 0.22, 0.4), "dirt": Color(0.18, 0.08, 0.18),
		"water": Color(0.5, 0.15, 0.55), "water_glow": 1.0, "ambient": 0.5, "sun": 1.0, "sun_color": Color(1.0, 0.7, 0.95),
		"decor": "crystal", "trees": "crystal", "tuft": Color(0.5, 0.3, 0.55),
		"pillar": Color(0.4, 0.25, 0.5), "pillar_top": Color(0.6, 0.35, 0.7),
	},
}


static func theme(id: String) -> Dictionary:
	return THEMES.get(id, THEMES["garden"])


static func add_sky_and_sun(parent: Node, theme_id: String = "garden") -> void:
	var th := theme(theme_id)
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = th["sky_top"]
	sky_mat.sky_horizon_color = th["sky_horizon"]
	sky_mat.ground_horizon_color = th["sky_horizon"]
	sky_mat.ground_bottom_color = (th["sky_top"] as Color).darkened(0.3)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = th["ambient"]
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.92
	# Ambient occlusion darkens creases and contact points, which gives real depth.
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.5
	env.ssao_power = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.3
	env.fog_enabled = true
	env.fog_light_color = th["fog"]
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	env_node.environment = env
	parent.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 40.0, 0.0)
	sun.light_energy = th["sun"]
	sun.light_color = th["sun_color"]
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	parent.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30.0, -140.0, 0.0)
	fill.light_energy = 0.3
	fill.light_color = Color(0.6, 0.75, 1.0)
	parent.add_child(fill)


static func _ground_material(th: Dictionary) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var dark: Color = th["ground_dark"]
	var light: Color = th["ground_light"]
	var ramp := Gradient.new()
	ramp.set_color(0, dark)
	ramp.set_color(1, light)
	ramp.add_point(0.55, dark.lerp(light, 0.5))
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 0.9
	m.uv1_scale = Vector3(3.0, 3.0, 3.0)
	return m


static func add_island(parent: Node3D, radius: float, rng: RandomNumberGenerator, theme_id: String = "garden") -> void:
	var th := theme(theme_id)
	var top_r := radius + 3.0

	var ground := StaticBody3D.new()
	ground.collision_layer = 4
	ground.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = top_r
	shape.height = 2.0
	cs.shape = shape
	cs.position.y = -1.0
	ground.add_child(cs)
	parent.add_child(ground)

	var top := CylinderMesh.new()
	top.top_radius = top_r
	top.bottom_radius = top_r
	top.height = 0.3
	top.radial_segments = 64
	var top_mi := MeshInstance3D.new()
	top_mi.mesh = top
	top_mi.material_override = _ground_material(th)
	top_mi.position.y = -0.15
	ground.add_child(top_mi)

	var dirt := CylinderMesh.new()
	dirt.top_radius = top_r - 0.1
	dirt.bottom_radius = top_r * 0.55
	dirt.height = 4.0
	dirt.radial_segments = 48
	var dirt_mi := MeshInstance3D.new()
	dirt_mi.mesh = dirt
	dirt_mi.material_override = CharacterModel.mat(th["dirt"])
	dirt_mi.position.y = -2.3
	ground.add_child(dirt_mi)

	var water := PlaneMesh.new()
	water.size = Vector2(400, 400)
	var water_mi := MeshInstance3D.new()
	water_mi.mesh = water
	var glow: float = th["water_glow"]
	var wm := CharacterModel.mat(th["water"], glow, 0.92 if glow <= 0.0 else 1.0)
	wm.roughness = 0.15
	wm.metallic_specular = 0.8
	water_mi.material_override = wm
	water_mi.position.y = -2.0
	parent.add_child(water_mi)

	var deco := Node3D.new()
	deco.name = "Decor"
	parent.add_child(deco)
	_scatter_decor(deco, String(th["decor"]), radius, rng)

	var tuft_color: Color = th["tuft"]
	var tuft_count := int(radius * radius * 0.2)
	for i in tuft_count:
		var pos := _random_spot(rng, radius)
		var shade := tuft_color.darkened(0.15).lerp(tuft_color.lightened(0.15), rng.randf())
		for k in 3:
			var off := Vector3(rng.randf_range(-0.12, 0.12), 0.0, rng.randf_range(-0.12, 0.12))
			CharacterModel.cone(deco, 0.05, rng.randf_range(0.25, 0.4), shade, pos + off + Vector3(0, 0.15, 0),
				Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3)))

	var stone_base: Color = (th["pillar"] as Color).darkened(0.1)
	var stone_count := int(radius * 1.5)
	for i in stone_count:
		var pos := _random_spot(rng, radius - 0.5)
		var s := rng.randf_range(0.15, 0.4)
		CharacterModel.sphere(deco, s, stone_base.lerp(stone_base.lightened(0.15), rng.randf()),
			pos + Vector3(0, s * 0.2, 0), Vector3(1.4, 0.45, 1.1))

	var tree_count := int(radius * 1.2)
	for i in tree_count:
		var a := TAU * i / float(tree_count) + rng.randf_range(-0.08, 0.08)
		var d := radius + rng.randf_range(1.2, 2.4)
		var pos := Vector3(cos(a) * d, 0.0, sin(a) * d)
		if i % 3 == 0:
			CharacterModel.sphere(deco, rng.randf_range(0.5, 0.9), stone_base, pos + Vector3(0, 0.2, 0), Vector3(1.3, 0.7, 1.0))
			continue
		_tree(deco, String(th["trees"]), pos, rng)


static func _scatter_decor(deco: Node3D, style: String, radius: float, rng: RandomNumberGenerator) -> void:
	var count := int(radius * radius * 0.12)
	for i in count:
		var pos := _random_spot(rng, radius - 1.0)
		match style:
			"flowers":
				var petals := [Color(1.0, 0.55, 0.7), Color(1.0, 0.85, 0.3), Color(0.65, 0.55, 1.0), Color(1, 1, 1), Color(1.0, 0.5, 0.35)]
				CharacterModel.cylinder(deco, 0.03, 0.3, Color(0.3, 0.6, 0.28), pos + Vector3(0, 0.15, 0))
				CharacterModel.sphere(deco, 0.13, petals[rng.randi() % petals.size()], pos + Vector3(0, 0.33, 0), Vector3(1.0, 0.5, 1.0), 0.15)
				CharacterModel.sphere(deco, 0.05, Color(1.0, 0.9, 0.4), pos + Vector3(0, 0.38, 0))
			"snow":
				if i % 2 == 0:
					CharacterModel.sphere(deco, rng.randf_range(0.2, 0.4), Color(0.97, 0.98, 1.0), pos, Vector3(1.3, 0.5, 1.1))
				else:
					CharacterModel.cone(deco, 0.12, 0.35, Color(0.6, 0.9, 1.0), pos + Vector3(0, 0.15, 0), Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3)), 1.2)
			"cactus":
				if i % 3 == 0:
					CharacterModel.sphere(deco, 0.18, Color(0.4, 0.62, 0.3), pos + Vector3(0, 0.2, 0), Vector3(1.0, 1.4, 1.0))
					CharacterModel.sphere(deco, 0.06, Color(1.0, 0.5, 0.6), pos + Vector3(0, 0.46, 0))
				else:
					CharacterModel.sphere(deco, rng.randf_range(0.1, 0.2), Color(0.95, 0.9, 0.8), pos, Vector3(1.4, 0.6, 1.0))
			"glow":
				var col := Color(0.4, 0.9, 1.0) if i % 2 == 0 else Color(0.85, 0.5, 1.0)
				CharacterModel.cylinder(deco, 0.04, 0.25, Color(0.85, 0.85, 0.8), pos + Vector3(0, 0.12, 0))
				CharacterModel.sphere(deco, 0.14, col, pos + Vector3(0, 0.27, 0), Vector3(1.0, 0.5, 1.0), 2.0)
			"embers":
				if i % 2 == 0:
					CharacterModel.sphere(deco, rng.randf_range(0.15, 0.3), Color(0.15, 0.12, 0.12), pos, Vector3(1.3, 0.6, 1.0))
				else:
					CharacterModel.sphere(deco, 0.07, Color(1.0, 0.45, 0.1), pos + Vector3(0, 0.05, 0), Vector3.ONE, 3.0)
			"crystal":
				var cc := Color(0.75, 0.4, 1.0) if i % 2 == 0 else Color(1.0, 0.4, 0.75)
				CharacterModel.cone(deco, 0.1, rng.randf_range(0.3, 0.6), cc, pos + Vector3(0, 0.2, 0),
					Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3)), 1.5)


static func _tree(deco: Node3D, style: String, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var h := rng.randf_range(1.4, 2.4)
	match style:
		"pine":
			CharacterModel.cylinder(deco, 0.15, h, Color(0.4, 0.28, 0.2), pos + Vector3(0, h * 0.5, 0))
			for k in 3:
				var s := 1.0 - k * 0.25
				CharacterModel.cone(deco, 0.9 * s, 1.1 * s, Color(0.2, 0.42, 0.32), pos + Vector3(0, h * 0.6 + k * 0.6, 0))
				CharacterModel.cone(deco, 0.45 * s, 0.4 * s, Color(0.97, 0.98, 1.0), pos + Vector3(0, h * 0.6 + k * 0.6 + 0.4 * s, 0))
		"cactus":
			CharacterModel.sphere(deco, 0.35, Color(0.38, 0.6, 0.3), pos + Vector3(0, h * 0.5, 0), Vector3(1.0, h * 1.4, 1.0))
			CharacterModel.sphere(deco, 0.18, Color(0.38, 0.6, 0.3), pos + Vector3(0.4, h * 0.6, 0), Vector3(1.0, 2.0, 1.0))
			CharacterModel.sphere(deco, 0.1, Color(1.0, 0.55, 0.65), pos + Vector3(0, h + 0.05, 0))
		"dead":
			var wood := Color(0.18, 0.13, 0.12)
			CharacterModel.cylinder(deco, 0.14, h, wood, pos + Vector3(0, h * 0.5, 0))
			CharacterModel.cylinder(deco, 0.07, 0.9, wood, pos + Vector3(0.3, h * 0.8, 0), Vector3(0, 0, -0.8))
			CharacterModel.cylinder(deco, 0.06, 0.7, wood, pos + Vector3(-0.25, h * 0.65, 0.1), Vector3(0.2, 0, 0.9))
		"crystal":
			var cc := Color(0.7, 0.35, 1.0) if rng.randf() < 0.5 else Color(1.0, 0.35, 0.7)
			CharacterModel.cone(deco, 0.4, h * 1.4, cc, pos + Vector3(0, h * 0.7, 0), Vector3.ZERO, 1.2)
			CharacterModel.cone(deco, 0.25, h * 0.8, cc.lightened(0.2), pos + Vector3(0.4, h * 0.4, 0.1), Vector3(0, 0, -0.4), 1.2)
		_:
			var dark := style == "round_dark"
			CharacterModel.cylinder(deco, 0.18, h, Color(0.3, 0.22, 0.2) if dark else Color(0.45, 0.3, 0.2), pos + Vector3(0, h * 0.5, 0))
			var leaf := Color(0.12, 0.3, 0.3).lerp(Color(0.2, 0.4, 0.35), rng.randf()) if dark \
				else Color(0.25, 0.6, 0.3).lerp(Color(0.45, 0.75, 0.3), rng.randf())
			CharacterModel.sphere(deco, rng.randf_range(0.8, 1.1), leaf, pos + Vector3(0, h + 0.4, 0))
			CharacterModel.sphere(deco, 0.6, leaf.lightened(0.1), pos + Vector3(0.4, h + 0.9, 0.2))


static func _random_spot(rng: RandomNumberGenerator, max_r: float) -> Vector3:
	var a := rng.randf() * TAU
	var d := sqrt(rng.randf()) * max_r
	return Vector3(cos(a) * d, 0.0, sin(a) * d)
