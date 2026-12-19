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
	# Main menu: a warm golden-hour version of the garden.
	"menu": {
		"sky_top": Color(0.22, 0.42, 0.88), "sky_horizon": Color(1.0, 0.8, 0.66), "fog": Color(1.0, 0.86, 0.78),
		"ground_dark": Color(0.27, 0.5, 0.2), "ground_light": Color(0.47, 0.7, 0.3), "dirt": Color(0.5, 0.34, 0.22),
		"water": Color(0.25, 0.55, 0.88), "water_glow": 0.0, "ambient": 0.55, "sun": 1.4, "sun_color": Color(1.0, 0.88, 0.72),
		"decor": "flowers", "trees": "round", "tuft": Color(0.4, 0.68, 0.28),
		"pillar": Color(0.52, 0.5, 0.48), "pillar_top": Color(0.36, 0.62, 0.26),
	},
	"frost": {
		"sky_top": Color(0.45, 0.62, 0.92), "sky_horizon": Color(0.88, 0.94, 1.0), "fog": Color(0.85, 0.92, 1.0),
		"ground_dark": Color(0.38, 0.56, 0.74), "ground_light": Color(0.75, 0.84, 0.94), "dirt": Color(0.5, 0.55, 0.66),
		"water": Color(0.35, 0.6, 0.8), "water_glow": 0.0, "ambient": 0.6, "sun": 1.2, "sun_color": Color(0.95, 0.97, 1.0),
		"decor": "snow", "trees": "pine", "tuft": Color(0.6, 0.8, 0.9),
		"pillar": Color(0.4, 0.52, 0.7), "pillar_top": Color(0.95, 0.97, 1.0),
	},
	"desert": {
		"sky_top": Color(0.4, 0.45, 0.85), "sky_horizon": Color(1.0, 0.72, 0.45), "fog": Color(1.0, 0.8, 0.6),
		"ground_dark": Color(0.78, 0.6, 0.38), "ground_light": Color(0.95, 0.8, 0.55), "dirt": Color(0.65, 0.42, 0.25),
		"water": Color(0.25, 0.6, 0.7), "water_glow": 0.0, "ambient": 0.55, "sun": 1.45, "sun_color": Color(1.0, 0.85, 0.65),
		"decor": "cactus", "trees": "cactus", "tuft": Color(0.65, 0.6, 0.3),
		"pillar": Color(0.7, 0.42, 0.28), "pillar_top": Color(0.95, 0.8, 0.55),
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
	var compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	env.tonemap_exposure = 0.78 if compatibility else 0.92
	if theme_id == "frost":
		env.ambient_light_energy = 0.38
		env.tonemap_exposure *= 0.85
	# Ambient occlusion darkens creases and contact points, which gives real depth.
	env.ssao_enabled = not compatibility
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.5
	env.ssao_power = 1.6
	env.glow_enabled = not compatibility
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
	sun.light_energy = 0.84 if theme_id == "frost" else th["sun"]
	sun.light_color = th["sun_color"]
	sun.shadow_enabled = not OS.has_feature("web")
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


static func add_island(parent: Node3D, radius: float, rng: RandomNumberGenerator, theme_id: String = "garden") -> StandardMaterial3D:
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
	if theme_id != "menu":
		_add_horizon(deco, th, theme_id)
	# Windmills belong to Sunny Garden; the other maps have their own landmark (see arena_layout.gd).
	if theme_id == "garden":
		for i in 6:
			var angle := TAU * (i + 0.25) / 6
			_windmill(deco, angle, radius + 2.6, th)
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
	CharacterModel.merge_scenery(deco)
	return top_mi.material_override as StandardMaterial3D


## A continuous faceted skyline outside the camera's orbit. One mesh for both
## ridges, with a private seed so decoration never changes gameplay placement.
const PETALS := ["ff7899", "81dfff", "ffb849", "bd96ff", "ff7951", "6ce7bf"]
const FLOWER_PARTS := 9
const MAX_FLOWERS := 64


static func ground_tint(cleared: int) -> Color:
	return Color("c4abc9").lerp(Color.WHITE, clampf(cleared / 60.0, 0.0, 1.0))


## One draw call for the entire trail, with a fixed memory cost even in long runs.
static func flower_bed(parent: Node3D) -> MultiMesh:
	var node := MultiMeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := SphereMesh.new()
	mesh.radial_segments = 7
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	var bed := MultiMesh.new()
	bed.transform_format = MultiMesh.TRANSFORM_3D
	bed.use_colors = true
	bed.mesh = mesh
	bed.instance_count = MAX_FLOWERS * FLOWER_PARTS
	bed.visible_instance_count = 0
	node.multimesh = bed
	parent.add_child(node)
	return bed


static func plant(bed: MultiMesh, slot: int, pos: Vector3, level: int, size: float) -> void:
	var first := slot % MAX_FLOWERS * FLOWER_PARTS
	var petal := Color(PETALS[level])
	for i in FLOWER_PARTS:
		var a := i * TAU / 6.0
		var basis := Basis(Vector3.UP, a)
		var offset := Vector3.UP * 0.24 + basis.x * 0.14
		var scale := Vector3(0.29, 0.1, 0.16)
		var color := petal
		if i == 6:
			scale = Vector3(0.19, 0.14, 0.19)
			offset = Vector3.UP * 0.29
			color = Color("ffe282")
		elif i == 7:
			scale = Vector3(0.06, 0.26, 0.06)
			offset = Vector3.UP * 0.12
			color = Color("46995a")
		elif i == 8:
			scale = Vector3(0.54, 0.08, 0.2)
			offset = Vector3.UP * 0.08
			color = Color("74cd61")
		bed.set_instance_transform(first + i, Transform3D(basis.scaled_local(scale * size), pos + offset * size))
		bed.set_instance_color(first + i, color)
	bed.visible_instance_count = maxi(bed.visible_instance_count, first + FLOWER_PARTS)


static func home_garden(parent: Node3D, plots: Array[int]) -> void:
	var bed := flower_bed(parent)
	var slot := 0
	for i in plots.size():
		var x := (i - 2.5) * 1.36
		var pos := Vector3(x, 0.0, 2.65 + 0.25 * cos(x))
		CharacterModel.cylinder(parent, 0.51, 0.14, Color("905b45"), pos + Vector3.UP * 0.07)
		CharacterModel.cylinder(parent, 0.46, 0.05, Color("573d37"), pos + Vector3.UP * 0.15)
		for j in plots[i]:
			var shift := Vector3([0.0, -0.32, 0.32][j], 0.17, 0.16 if j else -0.12)
			plant(bed, slot, pos + shift, i, 1.55 if j == 0 else 0.95)
			slot += 1


static func _windmill(parent: Node3D, angle: float, distance: float, th: Dictionary) -> void:
	var mill := Node3D.new()
	parent.add_child(mill)
	mill.add_to_group("tall_props")
	mill.rotation.y = angle
	mill.position = Vector3.FORWARD.rotated(Vector3.UP, angle) * distance
	var trim: Color = th["pillar_top"]
	CharacterModel.cylinder(mill, 0.68, 3.8, th["pillar"], Vector3.UP * 1.9)
	CharacterModel.cone(mill, 1.05, 1.6, trim, Vector3.UP * 4.55)
	var wheel := Node3D.new()
	mill.add_child(wheel)
	wheel.position = Vector3(0, 3.25, 1.1)
	for i in 4:
		var arm := Node3D.new()
		wheel.add_child(arm)
		arm.rotation.z = i * PI / 2
		CharacterModel.box(arm, Vector3(0.1, 2.0, 0.1), trim, Vector3.UP)
		CharacterModel.box(arm, Vector3(0.48, 1.35, 0.08), Color("fff1cd"), Vector3(0.23, 1.3, 0))
	CharacterModel.sphere(wheel, 0.28, Color("ffae40"), Vector3.ZERO)
	wheel.create_tween().set_loops().tween_property(wheel, "rotation:z", TAU, 12.0).as_relative()


static func _add_horizon(parent: Node3D, th: Dictionary, id: String) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = id.hash()
	var sharp := id in ["frost", "volcano", "core"]
	var peaks := 24 if sharp else 12
	var segments := peaks * 6
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mist: Color = th["fog"]
	var rock: Color = th["pillar"]
	var crest: Color = th["pillar_top"]
	for layer in 2:
		var distance := 48.0 + layer * 22.0
		var previous: Array[Vector3] = []
		var first: Array[Vector3] = []
		var phase := random.randf() * TAU
		var haze := 0.20 + layer * 0.32
		for i in range(segments + 1):
			var angle := TAU * i / segments
			var direction := Vector3(cos(angle), 0, sin(angle))
			var wave := 0.5 + 0.5 * cos(peaks * angle + phase)
			var height := -2.2 + layer * 1.5 + sin(angle * 5 + phase) * 1.6
			height += wave * (6.0 if sharp else 3.5) + random.randf_range(-0.45, 0.45)
			var column: Array[Vector3] = [
				direction * distance - Vector3.UP * 5.0,
				direction * (distance + 3.5) + Vector3.UP * (height * 0.68 - 0.8),
				direction * (distance + 5.0) + Vector3.UP * height,
			]
			if i == 0:
				first = column
			elif i == segments:
				column = first
			if i > 0:
				for band in 2:
					var color := (rock if band == 0 else crest).lerp(mist, haze)
					if id == "garden":
						color = Color(0.16, 0.48, 0.41).lerp(crest, band * 0.65).lerp(mist, haze)
					color = color.darkened(0.09 + 0.07 * sin(angle * 9 + phase))
					surface.set_color(color)
					for point in [previous[band], column[band], previous[band + 1],
							previous[band + 1], column[band], column[band + 1]]:
						surface.add_vertex(point)
			previous = column
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ridge := MeshInstance3D.new()
	ridge.mesh = surface.commit()
	ridge.material_override = mat
	ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ridge)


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


# ---------------------------------------------------------------- main-menu backdrop

## A lively scene behind the menus: rainbow, distant hills, floating islands with waterfalls,
## drifting clouds, a garden path with flower beds, a lily pond, sunflowers, butterflies and pollen.
## Returns the root; call animate_backdrop() every frame.
static func add_menu_backdrop(parent: Node3D, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Backdrop"
	parent.add_child(root)
	_rainbow(root)
	_far_hills(root, rng)
	root.set_meta("islands", _floating_islands(root, rng))
	root.set_meta("clouds", _clouds(root, rng))
	_garden_path(root, rng)
	_lily_pond(root, Vector3(5.4, 0.0, 4.4))
	for side: float in [-1.0, 1.0]:
		_sunflower(root, Vector3(side * 7.2, 0.0, -0.8), 3.2)
		_sunflower(root, Vector3(side * 8.6, 0.0, -2.6), 2.6)
		_bush(root, Vector3(side * 8.4, 0.0, 1.2), rng)
	root.set_meta("butterflies", _butterflies(root, rng))
	_pollen(root)
	return root


static func animate_backdrop(root: Node3D, t: float, delta: float) -> void:
	if root == null:
		return
	for c: Node3D in root.get_meta("clouds", []):
		c.position.x += delta * float(c.get_meta("speed"))
		if c.position.x > 70.0:
			c.position.x = -70.0
	for isl: Node3D in root.get_meta("islands", []):
		isl.position.y = float(isl.get_meta("base_y")) + sin(t * 0.6 + float(isl.get_meta("phase"))) * 0.35
	for bf: Node3D in root.get_meta("butterflies", []):
		var ph: float = bf.get_meta("phase")
		var c: Vector3 = bf.get_meta("center")
		var prev := bf.position
		bf.position = c + Vector3(sin(t * 0.45 + ph) * 2.6, sin(t * 1.3 + ph) * 0.35, cos(t * 0.6 + ph * 1.7) * 1.4)
		var move := bf.position - prev
		if Vector2(move.x, move.z).length() > 0.0001:
			bf.rotation.y = atan2(move.x, move.z)
		var flap := sin(t * 16.0 + ph) * 0.9
		(bf.get_node("L") as Node3D).rotation.z = flap
		(bf.get_node("R") as Node3D).rotation.z = -flap


static func _soft_mat(color: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _rainbow(root: Node3D) -> void:
	var bands := [Color(1.0, 0.35, 0.35), Color(1.0, 0.65, 0.3), Color(1.0, 0.92, 0.4),
		Color(0.45, 0.9, 0.45), Color(0.4, 0.7, 1.0), Color(0.7, 0.5, 1.0)]
	var radius := 24.0
	var w := 1.1
	for i in bands.size():
		var tm := TorusMesh.new()
		tm.outer_radius = radius - w * i
		tm.inner_radius = radius - w * (i + 1)
		tm.rings = 96
		tm.ring_segments = 4
		var mi := MeshInstance3D.new()
		mi.mesh = tm
		mi.material_override = _soft_mat(bands[i], 0.32)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0, -7.0, -62.0)
		mi.rotation.x = PI / 2.0
		mi.scale = Vector3(1.0, 0.02, 1.0)
		root.add_child(mi)


static func _far_hills(root: Node3D, rng: RandomNumberGenerator) -> void:
	# Rolling green hills in two layers, with a few snowy peaks behind.
	for i in 11:
		var a := lerpf(-1.25, 1.25, i / 10.0) + rng.randf_range(-0.06, 0.06)
		var d := rng.randf_range(44.0, 52.0)
		var r := rng.randf_range(9.0, 14.0)
		var col := Color(0.35, 0.6, 0.42).lerp(Color(0.5, 0.7, 0.62), rng.randf())
		CharacterModel.sphere(root, r, col, Vector3(sin(a) * d, -3.0, -cos(a) * d), Vector3(1.4, 0.45, 1.0))
	for i in 6:
		var a := lerpf(-1.0, 1.0, i / 5.0) + rng.randf_range(-0.1, 0.1)
		var d := rng.randf_range(66.0, 74.0)
		var h := rng.randf_range(14.0, 22.0)
		var base := Vector3(sin(a) * d, -2.0, -cos(a) * d)
		CharacterModel.cone(root, h * 0.75, h, Color(0.5, 0.58, 0.75), base + Vector3(0, h * 0.5, 0))
		CharacterModel.cone(root, h * 0.26, h * 0.35, Color(0.97, 0.97, 1.0), base + Vector3(0, h * 0.83, 0))


static func _floating_islands(root: Node3D, rng: RandomNumberGenerator) -> Array:
	var list: Array = []
	for spot in [Vector3(-17.0, 6.5, -28.0), Vector3(18.0, 8.0, -33.0), Vector3(-4.0, 10.5, -48.0)]:
		var isl := Node3D.new()
		isl.position = spot
		isl.set_meta("base_y", spot.y)
		isl.set_meta("phase", rng.randf() * TAU)
		root.add_child(isl)
		var r := rng.randf_range(2.2, 3.0)
		CharacterModel.cylinder(isl, r, 0.5, Color(0.42, 0.68, 0.3), Vector3.ZERO)
		CharacterModel.cone(isl, r * 0.95, r * 1.6, Color(0.5, 0.36, 0.25), Vector3(0, -r * 0.8 - 0.25, 0), Vector3(PI, 0, 0))
		_tree(isl, "round", Vector3(-r * 0.3, 0.25, 0), rng)
		CharacterModel.sphere(isl, 0.5, Color(1.0, 0.6, 0.75), Vector3(r * 0.45, 0.4, r * 0.2), Vector3(1.0, 0.6, 1.0))
		# Waterfall spilling off the edge into the mist.
		var fall := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.7, 9.0, 0.12)
		fall.mesh = bm
		fall.material_override = _soft_mat(Color(0.75, 0.9, 1.0), 0.55)
		fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fall.position = Vector3(r * 0.6, -4.5, r * 0.75)
		isl.add_child(fall)
		list.append(isl)
	return list


static func _clouds(root: Node3D, rng: RandomNumberGenerator) -> Array:
	var list: Array = []
	for i in 9:
		var c := Node3D.new()
		c.position = Vector3(rng.randf_range(-65.0, 65.0), rng.randf_range(5.0, 11.0), rng.randf_range(-62.0, -34.0))
		c.set_meta("speed", rng.randf_range(0.4, 1.0))
		root.add_child(c)
		var puffs := rng.randi_range(4, 6)
		for k in puffs:
			var pr := rng.randf_range(1.4, 2.6)
			CharacterModel.sphere(c, pr, Color(1.0, 0.98, 0.97), Vector3((k - puffs * 0.5) * 1.7, rng.randf_range(-0.3, 0.8), rng.randf_range(-0.6, 0.6)),
				Vector3(1.0, 0.7, 0.8), 0.25)
		list.append(c)
	return list


static func _garden_path(root: Node3D, rng: RandomNumberGenerator) -> void:
	# Stepping stones winding from the lineup towards the camera, with flower beds alongside.
	var petals := [Color(1.0, 0.55, 0.7), Color(1.0, 0.85, 0.3), Color(0.65, 0.55, 1.0), Color(1, 1, 1), Color(1.0, 0.5, 0.35)]
	# Kept short: anything much closer to the camera looms over the menu buttons.
	for i in 5:
		var z := 2.6 + i * 0.95
		var x := sin(i * 0.8) * 0.9
		CharacterModel.cylinder(root, rng.randf_range(0.42, 0.55), 0.08, Color(0.72, 0.7, 0.66), Vector3(x, 0.03, z),
			Vector3(0, rng.randf() * TAU, 0))
		for side: float in [-1.0, 1.0]:
			for k in 2:
				var fp := Vector3(x + side * rng.randf_range(1.1, 2.4), 0.0, z + rng.randf_range(-0.4, 0.4))
				CharacterModel.cylinder(root, 0.03, 0.34, Color(0.3, 0.6, 0.28), fp + Vector3(0, 0.17, 0))
				CharacterModel.sphere(root, 0.15, petals[rng.randi() % petals.size()], fp + Vector3(0, 0.37, 0), Vector3(1.0, 0.5, 1.0), 0.2)
				CharacterModel.sphere(root, 0.05, Color(1.0, 0.9, 0.4), fp + Vector3(0, 0.42, 0))


static func _lily_pond(root: Node3D, pos: Vector3) -> void:
	CharacterModel.cylinder(root, 1.9, 0.06, Color(0.55, 0.52, 0.48), pos + Vector3(0, 0.02, 0))
	CharacterModel.cylinder(root, 1.7, 0.08, Color(0.3, 0.62, 0.9), pos + Vector3(0, 0.04, 0))
	for lp in [Vector3(-0.6, 0, 0.3), Vector3(0.5, 0, -0.4), Vector3(0.2, 0, 0.8)]:
		CharacterModel.cylinder(root, 0.32, 0.03, Color(0.3, 0.65, 0.3), pos + lp + Vector3(0, 0.1, 0))
	CharacterModel.sphere(root, 0.12, Color(1.0, 0.65, 0.85), pos + Vector3(-0.6, 0.18, 0.3), Vector3(1.0, 0.6, 1.0), 0.3)
	for k in 5:
		var a := TAU * k / 5.0 + 0.4
		CharacterModel.sphere(root, rng_free_size(k), Color(0.6, 0.6, 0.6), pos + Vector3(cos(a) * 1.95, 0.1, sin(a) * 1.95), Vector3(1.3, 0.6, 1.0))


static func rng_free_size(k: int) -> float:
	return 0.22 + 0.06 * float(k % 3)


static func _sunflower(root: Node3D, pos: Vector3, h: float) -> void:
	CharacterModel.cylinder(root, 0.07, h, Color(0.3, 0.58, 0.25), pos + Vector3(0, h * 0.5, 0))
	for side: float in [-1.0, 1.0]:
		CharacterModel.sphere(root, 0.3, Color(0.32, 0.62, 0.28), pos + Vector3(side * 0.3, h * 0.45, 0), Vector3(1.2, 0.15, 0.6))
	var head := pos + Vector3(0, h, 0.1)
	for i in 14:
		var piv := Node3D.new()
		piv.position = head
		piv.rotation = Vector3(0.25, 0, TAU * i / 14.0)
		root.add_child(piv)
		CharacterModel.sphere(piv, 0.22, Color(1.0, 0.8, 0.15), Vector3(0, 0.42, 0), Vector3(0.45, 1.0, 0.15))
	var disc := CharacterModel.cylinder(root, 0.3, 0.14, Color(0.45, 0.28, 0.12), head + Vector3(0, 0, 0.06), Vector3(PI / 2.0 - 0.25, 0, 0))
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _bush(root: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
	for k in 4:
		var off := Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(0.3, 0.6), rng.randf_range(-0.4, 0.4))
		CharacterModel.sphere(root, rng.randf_range(0.5, 0.75), Color(0.28, 0.55, 0.28).lerp(Color(0.4, 0.68, 0.3), rng.randf()), pos + off)
	for k in 4:
		CharacterModel.sphere(root, 0.09, Color(1.0, 0.5, 0.6), pos + Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(0.6, 1.1), rng.randf_range(0.2, 0.6)), Vector3.ONE, 0.3)


static func _butterflies(root: Node3D, rng: RandomNumberGenerator) -> Array:
	var cols := [Color(1.0, 0.55, 0.2), Color(0.5, 0.7, 1.0), Color(1.0, 0.5, 0.8), Color(1.0, 0.9, 0.35), Color(0.7, 0.5, 1.0), Color(0.5, 0.95, 0.7)]
	var list: Array = []
	for i in cols.size():
		var bf := Node3D.new()
		bf.set_meta("phase", rng.randf() * TAU)
		bf.set_meta("center", Vector3(rng.randf_range(-7.0, 7.0), rng.randf_range(1.8, 3.2), rng.randf_range(-1.0, 5.0)))
		root.add_child(bf)
		CharacterModel.sphere(bf, 0.04, Color(0.15, 0.1, 0.1), Vector3.ZERO, Vector3(1.0, 1.0, 3.0))
		for side in ["L", "R"]:
			var w := Node3D.new()
			w.name = side
			bf.add_child(w)
			var sx := -1.0 if side == "L" else 1.0
			CharacterModel.sphere(w, 0.16, cols[i], Vector3(sx * 0.15, 0, 0.05), Vector3(1.0, 0.08, 0.8), 0.3)
			CharacterModel.sphere(w, 0.11, cols[i].lightened(0.25), Vector3(sx * 0.11, 0, -0.12), Vector3(1.0, 0.08, 0.8), 0.3)
		list.append(bf)
	return list


static func _pollen(root: Node3D) -> void:
	var p := GPUParticles3D.new()
	p.amount = 60
	p.lifetime = 8.0
	p.preprocess = 8.0
	p.position = Vector3(0, 2.0, 1.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(12.0, 2.5, 6.0)
	pm.gravity = Vector3(0, 0.03, 0)
	pm.direction = Vector3(1, 0.3, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.25
	p.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = 0.045
	sm.height = 0.09
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = CharacterModel.mat(Color(1.0, 0.95, 0.6), 2.5)
	p.draw_pass_1 = sm
	root.add_child(p)
