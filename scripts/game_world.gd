extends Node3D
## One run of the game: the island, the guardian, Blight waves, XP, upgrades and the boss.

signal hud_changed
signal level_up(options: Array)
signal game_over(victory: bool)
signal message(text: String)

const PlayerScript := preload("res://scripts/player.gd")
const EnemyScript := preload("res://scripts/enemy.gd")
const WeaponScript := preload("res://scripts/weapon.gd")
const GemScript := preload("res://scripts/gem.gd")

const ARENA_RADIUS := 24.0
const MAX_ENEMIES := 170
const MAX_GEMS := 250
const CAM_OFFSET := Vector3(0.0, 9.5, 8.5)

var char_data: Dictionary
var player
var weapon
var camera: Camera3D
var boss = null
var boss_time := 180.0
var boss_spawned := false
var finished := false
var time_alive := 0.0
var kills := 0
var level := 1
var xp := 0
var xp_next := 6
var pending_levels := 0
var awaiting_choice := false
var spawn_timer := 1.0
var shake_amt := 0.0
var cam_focus := Vector3.ZERO
var enemies_cache: Array = []
var rng := RandomNumberGenerator.new()
var boss_hp_override := 0.0
var hearts_collected := 0


func start(data: Dictionary) -> void:
	char_data = data
	rng.randomize()
	Scenery.add_sky_and_sun(self)
	Scenery.add_island(self, ARENA_RADIUS, rng)

	player = PlayerScript.new()
	player.setup(data, self)
	player.position = Vector3(0.0, 0.6, 0.0)
	add_child(player)
	player.died.connect(_on_player_died)
	player.hp_changed.connect(func() -> void: hud_changed.emit())

	weapon = WeaponScript.new()
	weapon.setup(String(data["weapon"]), player, self)
	add_child(weapon)

	camera = Camera3D.new()
	camera.fov = 55.0
	add_child(camera)
	camera.current = true
	camera.global_position = CAM_OFFSET
	camera.look_at(Vector3(0.0, 0.8, 0.0))
	message.emit("Protect the garden!")


func _physics_process(delta: float) -> void:
	enemies_cache = get_tree().get_nodes_in_group("enemies")
	if finished:
		return
	time_alive += delta
	_spawning(delta)
	if not boss_spawned and time_alive >= boss_time:
		_spawn_boss()
	hud_changed.emit()


func _process(delta: float) -> void:
	if player == null:
		return
	var target: Vector3 = player.global_position
	target.y = 0.0
	cam_focus = cam_focus.lerp(target, minf(1.0, 6.0 * delta))
	shake_amt = maxf(shake_amt - delta * 1.5, 0.0)
	var off := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * shake_amt * 0.5
	camera.global_position = cam_focus + CAM_OFFSET + off
	camera.look_at(cam_focus + Vector3(0.0, 0.8, 0.0) + off * 0.5)


# ---------------------------------------------------------------- spawning

func _spawning(delta: float) -> void:
	spawn_timer -= delta
	if spawn_timer > 0.0:
		return
	var t := time_alive
	var interval := maxf(0.15, 1.1 - t * 0.006)
	if boss_spawned:
		interval *= 1.5
	spawn_timer = interval
	if enemies_cache.size() >= MAX_ENEMIES:
		return
	var count := 1 + int(t / 35.0)
	for i in count:
		var kind := "slime"
		var roll := rng.randf()
		if t > 50.0 and roll < 0.15:
			kind = "brute"
		elif t > 20.0 and roll < 0.45:
			kind = "runner"
		spawn_enemy(kind, _spawn_point())


func _spawn_point() -> Vector3:
	var ppos: Vector3 = player.global_position
	for attempt in 8:
		var a := rng.randf() * TAU
		var p := ppos + Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(14.0, 18.0)
		if Vector2(p.x, p.z).length() < ARENA_RADIUS - 0.5:
			return Vector3(p.x, 0.0, p.z)
	# Player is near the edge: spawn on the far side of the island.
	var away := Vector2(-ppos.x, -ppos.z)
	if away.length() < 0.1:
		away = Vector2.RIGHT
	away = away.normalized().rotated(rng.randf_range(-0.8, 0.8)) * (ARENA_RADIUS - 1.0)
	return Vector3(away.x, 0.0, away.y)


func spawn_enemy(kind: String, pos: Vector3):
	var flat := Vector2(pos.x, pos.z)
	if flat.length() > ARENA_RADIUS - 0.5:
		flat = flat.normalized() * (ARENA_RADIUS - 0.5)
	var e = EnemyScript.new()
	e.setup(kind, self, 1.0 + time_alive / 60.0)
	e.position = Vector3(flat.x, 0.0, flat.y)
	add_child(e)
	return e


func _spawn_boss() -> void:
	boss_spawned = true
	var a := rng.randf() * TAU
	var ppos: Vector3 = player.global_position
	boss = spawn_enemy("boss", ppos + Vector3(cos(a), 0.0, sin(a)) * 12.0)
	if boss_hp_override > 0.0:
		boss.max_hp = boss_hp_override
		boss.hp = boss_hp_override
	message.emit("The ROT KING has awoken!\nJump to dodge its slam!")
	shake(0.6)


# ---------------------------------------------------------------- queries

func get_enemies() -> Array:
	return enemies_cache


func nearest_enemy(pos: Vector3, max_dist: float):
	var best = null
	var best_d := max_dist
	for e in enemies_cache:
		if not is_instance_valid(e) or e.dead:
			continue
		var d := pos.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func enemies_near(pos: Vector3, max_dist: float) -> Array:
	var result: Array = []
	for e in enemies_cache:
		if is_instance_valid(e) and not e.dead and pos.distance_to(e.global_position) < max_dist:
			result.append(e)
	result.sort_custom(func(a, b) -> bool:
		return pos.distance_squared_to(a.global_position) < pos.distance_squared_to(b.global_position))
	return result


# ---------------------------------------------------------------- rewards

func on_enemy_killed(e) -> void:
	kills += 1
	var pos: Vector3 = e.global_position
	if e.is_boss:
		finished = true
		ring_effect(pos, 12.0, Color(1.0, 0.85, 0.3), 1.0)
		shake(0.8)
		message.emit("The Rot King is defeated!")
		for other in enemies_cache:
			if is_instance_valid(other) and other != e:
				other.vanish()
		get_tree().create_timer(1.5).timeout.connect(func() -> void: game_over.emit(true))
		return
	_drop(pos, e.xp_value, "xp")
	if rng.randf() < 0.015:
		_drop(pos + Vector3(0.4, 0.0, 0.0), 0, "heart")


func _drop(pos: Vector3, value: int, kind: String) -> void:
	if kind == "xp" and get_tree().get_node_count_in_group("gems") >= MAX_GEMS:
		add_xp(value)
		return
	var g = GemScript.new()
	g.setup(self, value, kind)
	g.position = Vector3(pos.x, 0.0, pos.z)
	add_child(g)


func collect(g) -> void:
	if g.kind == "heart":
		hearts_collected += 1
		player.heal(25.0)
		message.emit("+25 HP")
	else:
		add_xp(g.value)


func add_xp(v: int) -> void:
	xp += v
	while xp >= xp_next:
		xp -= xp_next
		level += 1
		xp_next = int(6 + level * 5 + pow(level, 1.7))
		pending_levels += 1
	if pending_levels > 0 and not awaiting_choice:
		_offer_level_up()


func _offer_level_up() -> void:
	if pending_levels <= 0 or finished or awaiting_choice:
		return
	awaiting_choice = true
	level_up.emit(_make_options())


func _make_options() -> Array:
	var pool: Array = []
	var weapon_opt := {}
	if weapon.level < GameData.MAX_WEAPON_LEVEL:
		var evolved_name: String = GameData.WEAPONS[weapon.kind]["evolved"]
		if weapon.level == GameData.MAX_WEAPON_LEVEL - 1:
			weapon_opt = {"id": "weapon", "title": "EVOLVE!\n%s" % evolved_name, "desc": "Your weapon transforms into its ultimate form."}
		else:
			weapon_opt = {"id": "weapon", "title": "%s Lv %d" % [weapon.display_name(), weapon.level + 1], "desc": weapon.next_desc()}
	pool.append({"id": "max_hp", "title": "Tough Roots", "desc": "+25 max HP and heal 25."})
	pool.append({"id": "speed", "title": "Swift Breeze", "desc": "+10% move speed."})
	pool.append({"id": "stomp", "title": "Heavy Landing", "desc": "+50% stomp damage."})
	pool.append({"id": "magnet", "title": "Pollen Pull", "desc": "+60% pickup range."})
	pool.append({"id": "jump", "title": "Spring Step", "desc": "+12% jump height."})
	if player.hp < player.max_hp * 0.8:
		pool.append({"id": "heal", "title": "Dewdrop", "desc": "Restore 50% HP."})
	pool.shuffle()
	var result := pool.slice(0, 3)
	if not weapon_opt.is_empty():
		result[0] = weapon_opt
	return result


func apply_upgrade(id: String) -> void:
	match id:
		"weapon":
			weapon.level_up()
			if weapon.is_evolved():
				message.emit("Evolved into %s!" % weapon.display_name())
				ring_effect(player.global_position, 5.0, Color(1.0, 0.85, 0.3), 0.6)
		"max_hp":
			player.max_hp += 25.0
			player.heal(25.0)
		"speed":
			player.speed *= 1.1
		"stomp":
			player.stomp_damage *= 1.5
		"magnet":
			player.magnet_range *= 1.6
		"jump":
			player.jump_velocity *= 1.06
		"heal":
			player.heal(player.max_hp * 0.5)
	awaiting_choice = false
	pending_levels -= 1
	hud_changed.emit()
	if pending_levels > 0:
		call_deferred("_offer_level_up")


func _on_player_died() -> void:
	finished = true
	game_over.emit(false)


# ---------------------------------------------------------------- effects

func on_stomp(pos: Vector3) -> void:
	ring_effect(pos, 1.6, Color(1.0, 1.0, 0.7), 0.25)


func shake(amount: float) -> void:
	shake_amt = maxf(shake_amt, amount)


func ring_effect(pos: Vector3, radius: float, color: Color, duration: float) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.88
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 6
	mi.mesh = tm
	var m := CharacterModel.mat(color, 1.5, 0.85)
	mi.material_override = m
	mi.position = Vector3(pos.x, 0.15, pos.z)
	mi.scale = Vector3(0.2, 1.0, 0.2)
	add_child(mi)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 1.0, radius), duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(mi.queue_free)


## A red disc on the ground that warns of an incoming attack. Follows `owner_node`.
func warn_area(owner_node: Node3D, radius: float, duration: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.04
	cm.radial_segments = 48
	mi.mesh = cm
	var m := CharacterModel.mat(Color(1.0, 0.2, 0.2), 0.8, 0.0)
	mi.material_override = m
	mi.position = Vector3(0.0, 0.06, 0.0)
	owner_node.add_child(mi)
	var tw := mi.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.45, duration)
	tw.tween_callback(mi.queue_free)


func show_damage(pos: Vector3, amount: float, big: bool = false) -> void:
	var l := Label3D.new()
	l.text = str(int(round(amount)))
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 64 if big else 44
	l.outline_size = 12
	l.pixel_size = 0.006
	l.modulate = Color(1.0, 0.9, 0.3) if big else Color(1, 1, 1)
	l.position = pos + Vector3(randf_range(-0.3, 0.3), 0.0, 0.0)
	add_child(l)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 1.2, 0.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.2)
	tw.chain().tween_callback(l.queue_free)
