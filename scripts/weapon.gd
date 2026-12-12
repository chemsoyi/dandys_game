extends Node3D
## The guardian's automatic weapon. Four kinds, each levels 1-5 and evolves at level 5.

const ProjectileScript := preload("res://scripts/projectile.gd")

var kind := "orbit"
var level := 1
var player
var world
var cooldown := 0.8
var orbit_angle := 0.0
var orbiters: Array[Node3D] = []
var built_for := ""


func setup(k: String, p, w) -> void:
	kind = k
	player = p
	world = w


func is_evolved() -> bool:
	return level >= GameData.MAX_WEAPON_LEVEL


func display_name() -> String:
	var info: Dictionary = GameData.WEAPONS[kind]
	return String(info["evolved"]) if is_evolved() else String(info["name"])


func level_up() -> void:
	level = mini(level + 1, GameData.MAX_WEAPON_LEVEL)


func next_desc() -> String:
	match kind:
		"orbit":
			return "One more thorn, wider orbit, harder hits."
		"bolt":
			return "Fires faster and hits harder."
		"pulse":
			return "Bigger, stronger, more frequent quakes."
		_:
			return "More discs that hit harder."


func stats() -> Dictionary:
	var lv := float(level)
	var ev := is_evolved()
	match kind:
		"orbit":
			return {"count": 8 if ev else 1 + level, "radius": 3.2 if ev else 1.8 + 0.25 * lv,
				"damage": 40.0 if ev else 10.0 + 5.0 * lv, "spin": 4.5 if ev else 2.6 + 0.2 * lv}
		"bolt":
			return {"cooldown": 0.3 if ev else 1.1 - 0.12 * lv, "count": 5 if ev else 1 + floori(lv / 2.0),
				"damage": 45.0 if ev else 12.0 + 6.0 * lv}
		"pulse":
			return {"cooldown": 1.1 if ev else 2.4 - 0.22 * lv, "radius": 7.5 if ev else 3.0 + 0.6 * lv,
				"damage": 80.0 if ev else 18.0 + 9.0 * lv}
		_:
			return {"cooldown": 0.45 if ev else 1.2 - 0.12 * lv, "count": 8 if ev else 1 + floori((lv - 1.0) / 2.0),
				"damage": 50.0 if ev else 15.0 + 7.0 * lv}


func _physics_process(delta: float) -> void:
	if player == null or player.is_dead:
		return
	var s := stats()
	match kind:
		"orbit":
			_orbit(delta, s)
		"bolt":
			_bolt(delta, s)
		"pulse":
			_pulse(delta, s)
		_:
			_disc(delta, s)


func _orbit(delta: float, s: Dictionary) -> void:
	var count: int = s["count"]
	var key := "%d/%s" % [count, is_evolved()]
	if key != built_for:
		_build_orbiters(count)
		built_for = key
	global_position = player.global_position + Vector3(0.0, 0.7, 0.0)
	orbit_angle += float(s["spin"]) * delta
	var r: float = s["radius"]
	var dmg: float = s["damage"]
	var enemies: Array = world.get_enemies()
	for i in orbiters.size():
		var a := orbit_angle + TAU * float(i) / float(count)
		var o := orbiters[i]
		o.position = Vector3(cos(a), 0.0, sin(a)) * r
		o.rotation.y = -a
		var gp := o.global_position
		for e in enemies:
			if e.dead:
				continue
			var ec: Vector3 = e.global_position
			var reach: float = e.radius + 0.6
			if Vector2(gp.x - ec.x, gp.z - ec.z).length() < reach and e.can_hit("orb%d" % i, 0.4):
				e.take_damage(dmg)


func _build_orbiters(count: int) -> void:
	for o in orbiters:
		o.queue_free()
	orbiters.clear()
	var ev := is_evolved()
	var col := Color(1.0, 0.35, 0.7) if ev else Color(0.7, 0.35, 0.95)
	var size := 1.4 if ev else 1.0
	for i in count:
		var o := Node3D.new()
		add_child(o)
		CharacterModel.cone(o, 0.16 * size, 0.75 * size, col, Vector3.ZERO, Vector3(PI / 2.0, 0.0, 0.0), 0.35)
		CharacterModel.sphere(o, 0.14 * size, Color(0.4, 0.75, 0.35), Vector3.ZERO, Vector3.ONE, 0.2)
		orbiters.append(o)


func _bolt(delta: float, s: Dictionary) -> void:
	cooldown -= delta
	if cooldown > 0.0:
		return
	var targets: Array = world.enemies_near(player.global_position, 16.0)
	if targets.is_empty():
		cooldown = 0.15
		return
	cooldown = float(s["cooldown"])
	var from: Vector3 = player.global_position + Vector3(0.0, 1.0, 0.0)
	var n: int = s["count"]
	var ev := is_evolved()
	for i in n:
		var t = targets[i % targets.size()]
		var aim: Vector3 = t.center() - from
		var dir := aim.normalized().rotated(Vector3.UP, (float(i) - (n - 1) * 0.5) * 0.25)
		var p := ProjectileScript.new()
		world.add_child(p)
		p.launch(world, from, dir, 13.0, float(s["damage"]), 1.8, 2 if ev else 1, true, t,
			Color(1.0, 0.95, 0.5) if ev else Color(1.0, 0.85, 0.3), 0.22 if ev else 0.17, "orb")


func _pulse(delta: float, s: Dictionary) -> void:
	cooldown -= delta
	if cooldown > 0.0:
		return
	cooldown = float(s["cooldown"])
	var r: float = s["radius"]
	var dmg: float = s["damage"]
	var pos: Vector3 = player.global_position
	world.ring_effect(pos, r, Color(1.0, 0.7, 0.3) if is_evolved() else Color(0.8, 0.65, 0.45), 0.35)
	world.shake(0.12)
	for e in world.get_enemies():
		if e.dead:
			continue
		var off: Vector3 = e.global_position - pos
		off.y = 0.0
		var reach: float = r + e.radius
		if off.length() < reach:
			e.take_damage(dmg)


func _disc(delta: float, s: Dictionary) -> void:
	cooldown -= delta
	if cooldown > 0.0:
		return
	cooldown = float(s["cooldown"])
	var n: int = s["count"]
	var ev := is_evolved()
	var base: Vector3 = player.facing
	for i in n:
		var dir: Vector3
		if ev:
			dir = base.rotated(Vector3.UP, TAU * float(i) / float(n))
		else:
			dir = base.rotated(Vector3.UP, (float(i) - (n - 1) * 0.5) * 0.35)
		var p := ProjectileScript.new()
		world.add_child(p)
		p.launch(world, player.global_position + Vector3(0.0, 0.6, 0.0), dir, 12.0, float(s["damage"]),
			1.1, 999, false, null, Color(0.3, 0.75, 0.4), 0.6 if ev else 0.45, "disc")
