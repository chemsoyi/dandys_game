extends SceneTree
## Renders the 3D artwork for the store cover, using the game's own models.
## Run through marketing/make_cover.py, which adds the title and writes cover.png.
## Arguments: path of the full picture, path of a cut-out of just the characters.

const Anim := preload("res://scripts/hero_anim.gd")
const SIZE := Vector2i(1890, 1500)

# id, position, yaw, scale, animation time, flying
const CAST := [
	["lilypip", Vector3(0.0, 0.0, 4.4), 0.0, 0.95, 0.22, false],
	["thistle", Vector3(-1.75, 0.0, 3.7), 0.22, 1.1, 0.5, false],
	["gourdon", Vector3(1.8, 0.0, 3.7), -0.22, 1.1, 0.4, false],
	["puffcap", Vector3(-3.2, 0.0, 2.7), 0.35, 1.15, 0.6, false],
	["plume", Vector3(3.3, 0.0, 2.6), -0.4, 1.15, 0.3, false],
	["buzzby", Vector3(-3.0, 2.3, 2.6), 0.5, 1.0, 0.33, true],
	["glim", Vector3(3.0, 2.45, 2.4), -0.45, 1.05, 0.3, true],
]
const FOES := [
	["slime", Vector3(-4.6, 0.0, -1.6), 0.75], ["runner", Vector3(4.7, 0.0, -1.4), 0.75],
	["slime", Vector3(-2.9, 0.0, -2.2), 0.7], ["slime", Vector3(3.1, 0.0, -2.4), 0.7],
	["runner", Vector3(-6.2, 0.0, -3.0), 0.8], ["slime", Vector3(6.4, 0.0, -3.2), 0.8],
]


func _initialize() -> void:
	_render.call_deferred()


func _render() -> void:
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	Scenery.add_sky_and_sun(world, "menu")
	var land := Node3D.new()
	world.add_child(land)
	Scenery.add_island(land, 13.0, rng)
	var back := Scenery.add_menu_backdrop(land, rng)

	for c: Array in CAST:
		var h := CharacterModel.build_hero(c[0])
		h.position = c[1]
		h.rotation.y = c[2]
		h.scale = Vector3.ONE * float(c[3])
		world.add_child(h)
		var body := h.get_node("Body") as Node3D
		var g: Vector2 = Anim.animate(body, c[0], c[4], 1.0, c[5])
		body.position.y = g.x
		body.rotation.z = g.y

	var king := CharacterModel.build_enemy("boss", 1.85, false)
	king.position = Vector3(0.0, 0.35, -2.6)
	king.rotation.x = -0.24
	world.add_child(king)
	_hide_extras(king)
	for f: Array in FOES:
		var e := CharacterModel.build_enemy(f[0], f[2], false)
		e.position = f[1]
		world.add_child(e)

	_smooth(world)

	# A warm key light on the heroes and a sinister glow behind the king.
	_light(world, Vector3(0.0, 4.5, 7.5), Color(1.0, 0.93, 0.8), 2.2, 9.0)
	_light(world, Vector3(0.0, 5.0, -5.5), Color(0.8, 0.25, 1.0), 9.0, 10.0)

	var cam := Camera3D.new()
	cam.fov = 44.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.7, 11.2), Vector3(0.0, 2.95, 0.0))
	cam.current = true
	for i in 40:
		Scenery.animate_backdrop(back, 2.0 + i * 0.016, 0.016)
		await process_frame
	await RenderingServer.frame_post_draw
	var args := OS.get_cmdline_user_args()
	var err := vp.get_texture().get_image().save_png(args[0])

	# Second picture: only the characters, on a transparent background.
	land.visible = false
	vp.transparent_bg = true
	var env := (world.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.glow_enabled = false
	env.fog_enabled = false
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	err += vp.get_texture().get_image().save_png(args[1])
	quit(0 if err == OK else 1)


## The king's name tag, floor ring and spores would clutter a small picture.
func _hide_extras(n: Node) -> void:
	for c in n.get_children():
		if c.name != "Body":
			c.visible = false


## The in-game spheres are low-poly for speed; round them off for the close-up.
func _smooth(n: Node) -> void:
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh is SphereMesh:
			var m := mi.mesh as SphereMesh
			m.radial_segments = 64
			m.rings = 32


func _light(parent: Node3D, pos: Vector3, color: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	parent.add_child(l)
