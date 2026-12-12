class_name Scenery
extends RefCounted
## Sky, sunlight, and the floating garden island shared by the menu and the game.


static func add_sky_and_sun(parent: Node) -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.33, 0.58, 0.95)
	sky_mat.sky_horizon_color = Color(0.78, 0.9, 1.0)
	sky_mat.ground_horizon_color = Color(0.78, 0.9, 1.0)
	sky_mat.ground_bottom_color = Color(0.25, 0.5, 0.75)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env_node.environment = env
	parent.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	parent.add_child(sun)


static func add_island(parent: Node3D, radius: float, rng: RandomNumberGenerator) -> void:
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

	var grass := CylinderMesh.new()
	grass.top_radius = top_r
	grass.bottom_radius = top_r
	grass.height = 0.3
	grass.radial_segments = 64
	var grass_mi := MeshInstance3D.new()
	grass_mi.mesh = grass
	grass_mi.material_override = CharacterModel.mat(Color(0.47, 0.76, 0.36))
	grass_mi.position.y = -0.15
	ground.add_child(grass_mi)

	var dirt := CylinderMesh.new()
	dirt.top_radius = top_r - 0.1
	dirt.bottom_radius = top_r * 0.55
	dirt.height = 4.0
	dirt.radial_segments = 48
	var dirt_mi := MeshInstance3D.new()
	dirt_mi.mesh = dirt
	dirt_mi.material_override = CharacterModel.mat(Color(0.5, 0.34, 0.22))
	dirt_mi.position.y = -2.3
	ground.add_child(dirt_mi)

	var water := PlaneMesh.new()
	water.size = Vector2(400, 400)
	var water_mi := MeshInstance3D.new()
	water_mi.mesh = water
	water_mi.material_override = CharacterModel.mat(Color(0.28, 0.58, 0.88), 0.0, 0.92)
	water_mi.position.y = -2.0
	parent.add_child(water_mi)

	var deco := Node3D.new()
	deco.name = "Decor"
	parent.add_child(deco)
	var petals := [Color(1.0, 0.55, 0.7), Color(1.0, 0.85, 0.3), Color(0.65, 0.55, 1.0), Color(1, 1, 1), Color(1.0, 0.5, 0.35)]
	var flower_count := int(radius * radius * 0.14)
	for i in flower_count:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * (radius - 1.0)
		var pos := Vector3(cos(a) * d, 0.0, sin(a) * d)
		var col: Color = petals[rng.randi() % petals.size()]
		CharacterModel.cylinder(deco, 0.03, 0.3, Color(0.3, 0.6, 0.28), pos + Vector3(0, 0.15, 0))
		CharacterModel.sphere(deco, 0.13, col, pos + Vector3(0, 0.33, 0), Vector3(1.0, 0.5, 1.0), 0.15)
		CharacterModel.sphere(deco, 0.05, Color(1.0, 0.9, 0.4), pos + Vector3(0, 0.38, 0))

	var tree_count := int(radius * 1.2)
	for i in tree_count:
		var a := TAU * i / float(tree_count) + rng.randf_range(-0.08, 0.08)
		var d := radius + rng.randf_range(1.2, 2.4)
		var pos := Vector3(cos(a) * d, 0.0, sin(a) * d)
		if i % 3 == 0:
			CharacterModel.sphere(deco, rng.randf_range(0.5, 0.9), Color(0.62, 0.62, 0.66), pos + Vector3(0, 0.2, 0), Vector3(1.3, 0.7, 1.0))
			continue
		var h := rng.randf_range(1.4, 2.4)
		CharacterModel.cylinder(deco, 0.18, h, Color(0.45, 0.3, 0.2), pos + Vector3(0, h * 0.5, 0))
		var leaf := Color(0.25, 0.6, 0.3).lerp(Color(0.45, 0.75, 0.3), rng.randf())
		CharacterModel.sphere(deco, rng.randf_range(0.8, 1.1), leaf, pos + Vector3(0, h + 0.4, 0))
		CharacterModel.sphere(deco, 0.6, leaf.lightened(0.1), pos + Vector3(0.4, h + 0.9, 0.2))
