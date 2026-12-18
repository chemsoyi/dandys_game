extends Node
## Each map's own tactical problem, from its first minute on, so stages play differently and not
## only look different:
##   Frosty Peaks  - blizzard gusts shove everything downwind; a pillar upwind gives shelter.
##   Sunset Dunes  - Sand Burrowers open the map (see enemy.gd), erupting from below.
##   Moonlit Grove - a wandering moonbeam: fighting inside it deals 40% more damage.
##   Ember Volcano - three vents erupt in turn; Blight caught on one takes a heavy blast.
##   Blight Core   - three Blight Pylons call in reinforcements until broken; the last drops a chest.
## Sunny Garden keeps the plain opening, so the first map stays a gentle introduction.

const CharacterModel := preload("res://scripts/character_model.gd")
const ZoneScript := preload("res://scripts/zone.gd")

const GUST_FIRST := 10.0
const GUST_EVERY := 15.0
const GUST_WARN := 1.5
const GUST_BLOW := 2.6
const GUST_PUSH := 5.5
const SHELTER_RANGE := 5.0
const MOON_RADIUS := 3.0
const MOON_BOOST := 1.4
const MOON_SPEED := 1.6
const VENT_FIRST := 8.0
const VENT_EVERY := 6.0
const VENT_WARN := 1.4
const VENT_RADIUS := 2.8
const VENTS := [Vector3(0.0, 0.0, -8.0), Vector3(-5.5, 0.0, 9.0), Vector3(5.5, 0.0, 9.0)]
const PYLONS := 3
const PYLON_DISTANCE := 14.0

var world
var theme := ""
var told := {}
# gusts
var gust_t := GUST_FIRST
var gust_dir := Vector3.RIGHT
var blowing := 0.0
var streaks: Node3D
# moonbeam
var beam: Node3D
var beam_goal := Vector3.ZERO
var moonlit := false
# vents
var vents: Array = []
var vent_t := VENT_FIRST
var vent_next := 0
# pylons
var pylons_left := 0


func setup(w, theme_id: String) -> void:
	world = w
	theme = theme_id
	match theme:
		"night":
			_build_beam()
		"volcano":
			for spot: Vector3 in VENTS:
				vents.append(_build_vent(world._push_out_of_obstacles(spot, 2.2)))


## The opening wave for a map: which Blight surrounds the guardian at the start.
static func opening(theme_id: String) -> Array:
	match theme_id:
		"desert":
			return ["burrower", "burrower", "burrower", "slime", "slime"]
		"night":
			return ["wisp", "wisp", "slime", "slime", "slime"]
		"frost":
			return ["slime", "slime", "slime", "wisp", "wisp"]
	return ["slime", "slime", "slime", "slime", "slime"]


## Whether something at `at` is shielded from a gust blowing along `dir` by a raised obstacle.
static func sheltered(at: Vector3, dir: Vector3, obstacles: Array) -> bool:
	for o: Dictionary in obstacles:
		var off: Vector3 = (o["pos"] as Vector3) - at
		off.y = 0.0
		var upwind := off.dot(-dir)
		if upwind <= 0.0 or upwind > SHELTER_RANGE + float(o["r"]):
			continue
		if (off + dir * upwind).length() < float(o["r"]) + 0.3:
			return true
	return false


func _physics_process(delta: float) -> void:
	if world == null or world.finished or world.player == null:
		return
	match theme:
		"frost":
			_gusts(delta)
		"night":
			_moonbeam(delta)
		"volcano":
			_vents(delta)
		"core":
			if pylons_left == 0 and not told.has("pylons") and world.time_alive > 1.0:
				_raise_pylons()


func _tell(key: String, text: String) -> void:
	if told.has(key):
		return
	told[key] = true
	world.message.emit(text)


# ---------------------------------------------------------------- Frosty Peaks

func _gusts(delta: float) -> void:
	var p = world.player
	p.wind = Vector3.ZERO
	gust_t -= delta
	if gust_t <= GUST_WARN and blowing <= 0.0 and streaks == null:
		var a := randf() * TAU
		gust_dir = Vector3(cos(a), 0.0, sin(a))
		_build_streaks()
		Sfx.play("whoosh", -6.0, 0.05, 0.6)
		_tell("gust", "Blizzard gust! Shelter behind a pillar")
	if gust_t <= 0.0 and blowing <= 0.0 and streaks != null:
		blowing = GUST_BLOW
		gust_t = GUST_EVERY
	if streaks != null:
		streaks.global_position = Vector3(p.global_position.x, 0.08, p.global_position.z)
		for s: Node3D in streaks.get_children():
			if blowing > 0.0:
				s.position += gust_dir * 9.0 * delta
				if s.position.length() > 9.0:
					s.position -= gust_dir * 16.0
			# Blinking streaks warn of the gust; steady, moving ones mean it is blowing.
			s.visible = blowing > 0.0 or fmod(world.time_alive * 6.0, 1.0) < 0.7
	if blowing <= 0.0:
		return
	blowing -= delta
	if not sheltered(p.global_position, gust_dir, world.obstacles):
		p.wind = gust_dir * GUST_PUSH
	for e in world.get_enemies():
		if is_instance_valid(e) and not e.is_boss and e.kind != "pylon" \
				and not sheltered(e.global_position, gust_dir, world.obstacles):
			e.knock += gust_dir * 22.0 * delta
	if blowing <= 0.0:
		streaks.queue_free()
		streaks = null


## Wind streaks over the ground around the guardian, pointing where the gust will blow.
func _build_streaks() -> void:
	streaks = Node3D.new()
	world.add_child(streaks)
	var light := CharacterModel.overlay_mat(Color(0.9, 0.97, 1.0), 0.8)
	light.render_priority = 8
	var bar := BoxMesh.new()
	bar.size = Vector3(0.12, 0.03, 1.6)
	var head := BoxMesh.new()
	head.size = Vector3(0.12, 0.03, 0.55)
	for i in 16:
		var s := Node3D.new()
		streaks.add_child(s)
		s.position = Vector3(randf_range(-8.0, 8.0), 0.0, randf_range(-8.0, 8.0))
		s.rotation.y = atan2(gust_dir.x, gust_dir.z)
		for part in 3:
			var mi := MeshInstance3D.new()
			mi.mesh = bar if part == 0 else head
			mi.material_override = light
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if part > 0:
				var side := -1.0 if part == 1 else 1.0
				mi.rotation.y = side * 0.6
				mi.position = Vector3(side * 0.14, 0.0, 0.62)
			s.add_child(mi)


# ---------------------------------------------------------------- Moonlit Grove

## A shaft of moonlight: a vertical beam, so it never reads as a danger marker on the ground.
func _build_beam() -> void:
	beam = Node3D.new()
	world.add_child(beam)
	CharacterModel.cylinder(beam, MOON_RADIUS, 9.0, Color(0.75, 0.88, 1.0), Vector3.UP * 4.5, Vector3.ZERO, 0.6)
	CharacterModel.cylinder(beam, MOON_RADIUS, 0.04, Color(0.7, 0.85, 1.0), Vector3.UP * 0.05, Vector3.ZERO, 0.3)
	for mi: MeshInstance3D in beam.find_children("*", "MeshInstance3D", true, false):
		var m := (mi.material_override if mi.material_override else mi.get_active_material(0)) as StandardMaterial3D
		if m:
			m = m.duplicate()
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = 0.13 if mi.position.y > 1.0 else 0.22
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tag := Label3D.new()
	tag.text = "MOONBEAM\n+40% DAMAGE"
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.fixed_size = true
	tag.pixel_size = 0.0011
	tag.font_size = 34
	tag.outline_size = 12
	tag.outline_modulate = Color(0.04, 0.06, 0.15)
	tag.modulate = Color(0.85, 0.95, 1.0)
	tag.position = Vector3.UP * 3.2
	beam.add_child(tag)
	beam.position = Vector3(6.0, 0.0, 3.0)
	beam_goal = beam.position
	beam.visible = false


func _moonbeam(delta: float) -> void:
	if world.time_alive < 5.0:
		return
	if not beam.visible:
		beam.visible = true
		_tell("moon", "A moonbeam! Fight inside it for +40% damage")
	var to: Vector3 = beam_goal - beam.position
	if to.length() < 0.5:
		var a := randf() * TAU
		beam_goal = Vector3(cos(a), 0.0, sin(a)) * randf_range(3.0, 14.0)
	else:
		beam.position += to.normalized() * MOON_SPEED * delta
	var pp: Vector3 = world.player.global_position
	var inside := Vector2(pp.x - beam.position.x, pp.z - beam.position.z).length() < MOON_RADIUS
	world.damage_boost = MOON_BOOST if inside else 1.0
	if inside != moonlit:
		moonlit = inside
		Sfx.play("levelup" if inside else "whoosh", -16.0, 0.0, 1.6 if inside else 0.8)


# ---------------------------------------------------------------- Ember Volcano

func _build_vent(at: Vector3) -> Node3D:
	var vent := Node3D.new()
	world.add_child(vent)
	vent.global_position = at
	CharacterModel.cylinder(vent, 1.3, 0.35, Color(0.18, 0.1, 0.08), Vector3.UP * 0.17)
	CharacterModel.cylinder(vent, 0.75, 0.38, Color(1.0, 0.4, 0.08), Vector3.UP * 0.2, Vector3.ZERO, 2.5)
	for i in 5:
		var a := TAU * i / 5.0
		CharacterModel.cone(vent, 0.35, 0.8, Color(0.25, 0.14, 0.1), Vector3(cos(a), 0.3, sin(a)) * 1.25, Vector3(0, 0, 0.3).rotated(Vector3.UP, a))
	return vent


func _vents(delta: float) -> void:
	vent_t -= delta
	if vent_t > 0.0 or vents.is_empty():
		return
	vent_t = VENT_EVERY
	var vent: Node3D = vents[vent_next % vents.size()]
	vent_next += 1
	world.warn_area(vent, VENT_RADIUS, VENT_WARN)
	Sfx.play("warn", -7.0, 0.05, 0.7)
	_tell("vent", "Vents erupt in turn - lure the Blight onto them!")
	get_tree().create_timer(VENT_WARN, false).timeout.connect(_erupt.bind(vent))


func _erupt(vent: Node3D) -> void:
	if not is_instance_valid(vent) or world.finished:
		return
	var at := vent.global_position
	world.explosion(at, VENT_RADIUS, 18.0 * world.enemy_dmg_mult, 90.0)
	var fire := ZoneScript.new()
	world.add_child(fire)
	fire.global_position = at
	fire.setup(world, "fire", 1.5, 16.0, 2.0)


# ---------------------------------------------------------------- Blight Core

func _raise_pylons() -> void:
	told["pylons"] = true
	for i in PYLONS:
		var a := PI * 0.5 + TAU * i / PYLONS
		var at: Vector3 = world._push_out_of_obstacles(Vector3(cos(a), 0.0, sin(a)) * PYLON_DISTANCE, 1.5)
		if world.spawn_enemy("pylon", at) != null:
			pylons_left += 1
	world.message.emit("Blight Pylons call in more Blight - break them!")


## Called by the world when Blight falls; the last Pylon leaves a chest behind.
func on_kill(e) -> void:
	if e.kind != "pylon":
		return
	pylons_left -= 1
	if pylons_left <= 0:
		world.message.emit("All Pylons broken!")
		world._spawn_chest(e.global_position)
	else:
		world.message.emit("Pylon broken - %d left" % pylons_left)
