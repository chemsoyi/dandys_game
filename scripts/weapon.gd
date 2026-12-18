extends Node3D
## The guardian's automatic weapon. Four kinds, each levels 1-5 and evolves at level 5.

const ProjectileScript := preload("res://scripts/projectile.gd")

var volleys := 0
var kind := "orbit"
var level := 1
var player
var world
var cooldown := 0.8
var orbit_angle := 0.0
var orbiters: Array[Node3D] = []
var built_for := ""
## Set by the Frenzy power-up: much faster attacks.
var frenzy := false
## Set by the Jammed chest curse: attacks at half speed.
var jammed := false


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


## The main numbers that change at the next level, such as "Damage 15 → 20".
func upgrade_desc() -> String:
	var now := stats()
	level += 1
	var next := stats()
	level -= 1
	var lines := compare_stats(now, next)
	return next_desc() if lines.is_empty() else "\n".join(lines)


## The evolution card: what actually changes, in the same terms as a regular upgrade.
func evolve_desc() -> String:
	var now := stats()
	level += 1
	var next := stats()
	level -= 1
	# Two lines: the card title already takes two (EVOLVE! and the new name).
	return "\n".join(compare_stats(now, next, 2))


const STAT_NAMES := {"damage": "Damage", "cooldown": "Every", "count": "Count", "radius": "Size",
	"range": "Reach", "pierce": "Pierce", "life": "Lasts", "spin": "Spin"}


static func compare_stats(now: Dictionary, next: Dictionary, most: int = 3) -> Array[String]:
	var lines: Array[String] = []
	for key: String in STAT_NAMES:
		if lines.size() >= most or not now.has(key) or not next.has(key) or is_equal_approx(float(now[key]), float(next[key])):
			continue
		var unit := " s" if key in ["cooldown", "life"] else ""
		lines.append("%s %s%s → %s%s" % [STAT_NAMES[key], _num(now[key]), unit, _num(next[key]), unit])
	return lines


static func _num(v: Variant) -> String:
	var f := float(v)
	return str(int(f)) if is_equal_approx(f, roundf(f)) else "%.1f" % f


func next_desc() -> String:
	match kind:
		"orbit":
			return "One more thorn, wider orbit, harder hits."
		"bolt":
			return "Fires faster and hits harder."
		"pulse":
			return "Bigger, stronger, more frequent quakes."
		"cloud":
			return "Bigger, deadlier, more frequent clouds."
		"tornado":
			return "More tornadoes that hit harder."
		"needles":
			return "More needles, more damage, faster bursts."
		"chain":
			return "Zaps leap to more enemies and hit harder."
		"boomerang":
			return "More maple keys that hit harder."
		"seedbomb":
			return "More, bigger and stronger seed bombs."
		"mud":
			return "Mud bursts hit harder and come more often."
		"silk":
			return "More silk threads that hit harder and slow for longer."
		"feather":
			return "Wider fans of sharper feathers, more often."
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
			return {"cooldown": 0.55 if ev else 1.1 - 0.12 * lv, "count": 3 if ev else 1 + floori(lv / 2.0),
				"damage": 45.0 if ev else 12.0 + 6.0 * lv}
		"pulse":
			return {"cooldown": 1.1 if ev else 2.4 - 0.22 * lv, "radius": 7.5 if ev else 3.0 + 0.6 * lv,
				"damage": 80.0 if ev else 18.0 + 9.0 * lv}
		"cloud":
			return {"cooldown": 1.3 if ev else 2.3 - 0.2 * lv, "count": 3 if ev else 1, "radius": 3.2 if ev else 1.9 + 0.25 * lv,
				"damage": 45.0 if ev else 12.0 + 5.0 * lv, "life": 4.0 if ev else 3.0}
		"tornado":
			return {"cooldown": 1.5 if ev else 2.7 - 0.25 * lv, "count": 4 if ev else 1 + floori(lv / 2.0),
				"radius": 1.7 if ev else 1.1 + 0.1 * lv, "damage": 50.0 if ev else 14.0 + 6.0 * lv, "life": 4.0 if ev else 3.0}
		"needles":
			return {"cooldown": 0.6 if ev else 1.5 - 0.15 * lv, "count": 24 if ev else 8 + 2 * level,
				"damage": 30.0 if ev else 9.0 + 4.0 * lv, "pierce": 3 if ev else 1}
		"chain":
			# Slow-firing on purpose, so enemies get close enough for Buzzby's sting.
			return {"cooldown": 1.1 if ev else 2.0 - 0.12 * lv, "count": 8 if ev else 2 + level,
				"damage": 40.0 if ev else 12.0 + 5.0 * lv, "range": 6.5 if ev else 5.0}
		"boomerang":
			return {"cooldown": 0.6 if ev else 1.1 - 0.1 * lv, "count": 8 if ev else 2 + floori(lv / 2.0),
				"damage": 55.0 if ev else 18.0 + 7.0 * lv}
		"seedbomb":
			return {"cooldown": 0.9 if ev else 1.9 - 0.15 * lv, "count": 4 if ev else 1 + floori((lv - 1.0) / 2.0),
				"radius": 3.3 if ev else 2.0 + 0.22 * lv, "damage": 60.0 if ev else 20.0 + 8.0 * lv}
		"mud":
			# One enemy per burst, on a slow-ish timer: strong single hits, not crowd control.
			return {"cooldown": 1.4 if ev else 2.6 - 0.15 * lv, "radius": 1.2 if ev else 0.9,
				"damage": 40.0 if ev else 12.0 + 5.0 * lv}
		"silk":
			return {"cooldown": 0.5 if ev else 1.0 - 0.09 * lv, "count": 4 if ev else 1 + floori(lv / 2.0),
				"damage": 42.0 if ev else 12.0 + 6.0 * lv, "pierce": 3 if ev else 1, "slow": 3.0 if ev else 1.5 + 0.2 * lv}
		"feather":
			return {"cooldown": 0.7 if ev else 1.3 - 0.12 * lv, "count": 12 if ev else 3 + floori(lv / 2.0),
				"damage": 45.0 if ev else 14.0 + 6.0 * lv, "pierce": 3 if ev else 2}
		_:
			return {"cooldown": 0.45 if ev else 1.2 - 0.12 * lv, "count": 8 if ev else 1 + floori((lv - 1.0) / 2.0),
				"damage": 50.0 if ev else 15.0 + 7.0 * lv}


func _physics_process(delta: float) -> void:
	if player == null or player.is_dead:
		return
	var s := stats()
	# Jammed: every weapon's timers (and the orbit's spin) run at half speed.
	if jammed:
		delta *= 0.5
	match kind:
		"orbit":
			_orbit(delta, s)
		"bolt":
			_bolt(delta, s)
		"pulse":
			_pulse(delta, s)
		"cloud":
			_cloud(delta, s)
		"tornado":
			_tornado(delta, s)
		"needles":
			_needles(delta, s)
		"chain":
			_chain(delta, s)
		"boomerang":
			_boomerang(delta, s)
		"seedbomb":
			_seedbomb(delta, s)
		"mud":
			_mud(delta, s)
		"silk":
			_silk(delta, s)
		"feather":
			_feather(delta, s)
		_:
			_disc(delta, s)


## Pollen zap: hits the nearest enemy, then leaps to the next closest one, and so on.
func _chain(delta: float, s: Dictionary) -> void:
	cooldown -= delta
	if cooldown > 0.0:
		return
	var first = _target(12.0)
	if first == null:
		cooldown = 0.15
		return
	cooldown = float(s["cooldown"]) * (0.4 if frenzy else 1.0)
	var ev := is_evolved()
	var col := Color(1.0, 0.95, 0.45) if ev else Color(1.0, 0.85, 0.25)
	var hit := {}
	var from: Vector3 = player.global_position + Vector3(0.0, 0.9, 0.0)
	var cur = first
	var dmg: float = s["damage"]
	for i in int(s["count"]):
		hit[cur.get_instance_id()] = true
		var to: Vector3 = cur.center()
		_zap_line(from, to, col)
		cur.take_damage(dmg)
		from = to
		# Find the closest enemy not zapped yet.
		var best = null
		var best_d: float = s["range"]
		for e in world.get_enemies():
			if e.dead or hit.has(e.get_instance_id()):
				continue
			var d: float = e.center().distance_to(from)
			if d < best_d:
				best_d = d
				best = e
		if best == null:
			break
		cur = best
	Sfx.play("zap", -12.0, 0.15, 1.3)


## A short-lived glowing bolt between two points.
func _zap_line(a: Vector3, b: Vector3, col: Color) -> void:
	var len := a.distance_to(b)
	if len < 0.05:
		return
	var n := Node3D.new()
	world.add_child(n)
	n.global_position = a
	var dir := (b - a) / len
	n.look_at(b, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
	CharacterModel.cylinder(n, 0.05, len, col, Vector3(0, 0, -len * 0.5), Vector3(PI / 2.0, 0, 0), 3.0)
	CharacterModel.sphere(n, 0.18, col, Vector3(0, 0, -len), Vector3.ONE, 2.5)
	get_tree().create_timer(0.12, false).timeout.connect(n.queue_free)


## Maple keys: spinning seeds that fly out and come back, hitting enemies both ways.
func _boomerang(delta: float, s: Dictionary) -> void:
	if not _ready_to_fire(delta, s):
		return
	var n: int = s["count"]
	var ev := is_evolved()
	var base: Vector3 = player.facing
	var target = _target(10.0)
	if target != null:
		var off: Vector3 = target.global_position - player.global_position
		off.y = 0.0
		if off.length() > 0.1:
			base = off.normalized()
	for i in n:
		var dir := base.rotated(Vector3.UP, TAU * float(i) / float(n)) if ev \
			else base.rotated(Vector3.UP, (float(i) - (n - 1) * 0.5) * 0.45)
		var p := ProjectileScript.new()
		world.add_child(p)
		p.launch(world, player.global_position + Vector3(0.0, 0.8, 0.0), dir, 13.0, float(s["damage"]),
			1.8, 999, false, null, Color(0.95, 0.4, 0.15) if ev else Color(0.9, 0.55, 0.2), 0.75 if ev else 0.65, "leaf")
		p.boomerang = player
	Sfx.play("whoosh", -11.0, 0.1, 1.2)


## Seed bombs: lobbed onto groups of enemies, exploding on landing.
func _seedbomb(delta: float, s: Dictionary) -> void:
	cooldown -= delta
	if cooldown > 0.0:
		return
	var targets: Array = world.enemies_near(player.global_position, 13.0)
	if targets.is_empty():
		cooldown = 0.2
		return
	cooldown = float(s["cooldown"]) * (0.4 if frenzy else 1.0)
	var ev := is_evolved()
	for i in int(s["count"]):
		var t = targets[mini(i * 2, targets.size() - 1)]
		var to: Vector3 = t.global_position
		to.y = maxf(to.y, 0.0)
		if i > 0:
			to += Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5))
		_lob_bomb(player.global_position + Vector3(0.0, 1.2, 0.0), to, float(s["radius"]), float(s["damage"]), ev)
	Sfx.play("whoosh", -12.0, 0.1, 0.6)


func _lob_bomb(from: Vector3, to: Vector3, radius: float, dmg: float, ev: bool) -> void:
	var bomb := Node3D.new()
	world.add_child(bomb)
	bomb.global_position = from
	var size := 1.4 if ev else 1.0
	CharacterModel.sphere(bomb, 0.22 * size, Color(0.95, 0.55, 0.15), Vector3.ZERO, Vector3(1.15, 0.9, 1.15), 0.3)
	CharacterModel.cylinder(bomb, 0.04 * size, 0.14 * size, Color(0.35, 0.55, 0.2), Vector3(0, 0.22 * size, 0))
	var w = world
	var height := 3.0 + from.distance_to(to) * 0.25
	var fly := func(t: float) -> void:
		bomb.global_position = from.lerp(to, t) + Vector3(0.0, sin(t * PI) * height, 0.0)
		bomb.rotation.x = t * 8.0
	var blast := func() -> void:
		w.ring_effect(to, radius, Color(1.0, 0.6, 0.2), 0.3)
		w.burst(to + Vector3(0, 0.4, 0), Color(0.95, 0.6, 0.2), 10, 5.0)
		Sfx.play("boom", -12.0, 0.15, 1.3)
		for e in w.get_enemies():
			if not is_instance_valid(e) or e.dead:
				continue
			var ep: Vector3 = e.global_position
			if Vector2(ep.x - to.x, ep.z - to.z).length() < radius + e.radius and absf(ep.y - to.y) < 3.0:
				e.take_damage(dmg)
		bomb.queue_free()
	var tw := bomb.create_tween()
	tw.tween_method(fly, 0.0, 1.0, 0.65)
	tw.tween_callback(blast)


const ZoneScript := preload("res://scripts/zone.gd")


## Mud burst: the ground erupts under the nearest enemy, hitting only that one enemy.
## Hits from below, so it cracks Barkback armour.
func _mud(delta: float, s: Dictionary) -> void:
	cooldown -= delta
	if cooldown > 0.0:
		return
	var t = _target(12.0)
	if t == null:
		cooldown = 0.2
		return
	cooldown = float(s["cooldown"]) * (0.4 if frenzy else 1.0)
	var ev := is_evolved()
	var r: float = s["radius"]
	var col := Color(0.55, 0.36, 0.2) if ev else Color(0.48, 0.33, 0.2)
	var tp: Vector3 = t.global_position
	var at := Vector3(tp.x, maxf(tp.y, 0.0), tp.z)
	world.ring_effect(at, r, col, 0.3)
	world.burst(at + Vector3(0, 0.3, 0), col, 8, 6.0)
	_mud_spikes(at, r, col)
	t.take_damage(float(s["damage"]), true)
	Sfx.play("boom", -13.0, 0.15, 0.7)


## A ring of earthy spikes that shoot up and sink back down.
func _mud_spikes(at: Vector3, r: float, col: Color) -> void:
	var n := Node3D.new()
	world.add_child(n)
	n.global_position = at
	for k in 7:
		var a := TAU * k / 7.0 + randf() * 0.4
		var p := Vector3.ZERO if k == 0 else Vector3(cos(a), 0.0, sin(a)) * r * 0.7
		CharacterModel.cone(n, 0.22, 0.9 if k == 0 else 0.6, col.darkened(0.1 * (k % 2)), p + Vector3(0, 0.3, 0))
	n.scale = Vector3(1.0, 0.05, 1.0)
	var tw := n.create_tween()
	tw.tween_property(n, "scale", Vector3.ONE, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.25)
	tw.tween_property(n, "scale", Vector3(1.0, 0.05, 1.0), 0.2)
	tw.tween_callback(n.queue_free)


## Silk shot: sticky threads at the nearest enemies that slow them down.
func _silk(delta: float, s: Dictionary) -> void:
	cooldown -= delta
	if cooldown > 0.0:
		return
	var targets: Array = world.enemies_near(player.global_position, 13.0)
	if targets.is_empty():
		cooldown = 0.15
		return
	cooldown = float(s["cooldown"]) * (0.4 if frenzy else 1.0)
	var ev := is_evolved()
	var from: Vector3 = player.global_position + Vector3(0.0, 0.7, 0.0)
	var n: int = s["count"]
	for i in n:
		var t = targets[i % targets.size()]
		var dir: Vector3 = (t.center() - from).normalized().rotated(Vector3.UP, (float(i) - (n - 1) * 0.5) * 0.15)
		var p := ProjectileScript.new()
		world.add_child(p)
		p.launch(world, from, dir, 15.0, float(s["damage"]), 1.2, int(s["pierce"]), false, null,
			Color(1.0, 1.0, 0.95) if ev else Color(0.95, 0.95, 0.88), 0.2 if ev else 0.16, "silk")
		p.slow = float(s["slow"])
	Sfx.play("whoosh", -14.0, 0.1, 1.5)


## Feather fan: a spread of sharp feathers towards the nearest enemy (all round once evolved).
func _feather(delta: float, s: Dictionary) -> void:
	cooldown -= delta
	if cooldown > 0.0:
		return
	var t = _target(13.0)
	if t == null:
		cooldown = 0.15
		return
	cooldown = float(s["cooldown"]) * (0.4 if frenzy else 1.0)
	var ev := is_evolved()
	var base: Vector3 = t.global_position - player.global_position
	base.y = 0.0
	base = base.normalized() if base.length() > 0.1 else player.facing
	var n: int = s["count"]
	for i in n:
		var dir := base.rotated(Vector3.UP, TAU * float(i) / float(n)) if ev 			else base.rotated(Vector3.UP, (float(i) - (n - 1) * 0.5) * 0.22)
		var p := ProjectileScript.new()
		world.add_child(p)
		p.launch(world, player.global_position + Vector3(0.0, 0.9, 0.0), dir, 16.0, float(s["damage"]),
			0.9, int(s["pierce"]), false, null, Color(0.95, 0.45, 0.25) if ev else Color(0.6, 0.42, 0.3),
			0.22 if ev else 0.18, "feather")
	Sfx.play("whoosh", -12.0, 0.1, 1.6)


func _ready_to_fire(delta: float, s: Dictionary) -> bool:
	cooldown -= delta
	if cooldown > 0.0:
		return false
	cooldown = float(s["cooldown"]) * (0.4 if frenzy else 1.0)
	return true


## Drops toxic clouds on the nearest groups of enemies.
func _cloud(delta: float, s: Dictionary) -> void:
	cooldown -= delta
	if cooldown > 0.0:
		return
	var targets: Array = world.enemies_near(player.global_position, 11.0)
	if targets.is_empty() or get_tree().get_node_count_in_group("clouds") >= 8:
		cooldown = 0.2
		return
	cooldown = float(s["cooldown"]) * (0.4 if frenzy else 1.0)
	var n: int = s["count"]
	for i in n:
		var t = targets[mini(i * 3, targets.size() - 1)]
		var z := ZoneScript.new()
		world.add_child(z)
		var tp: Vector3 = t.global_position
		z.global_position = Vector3(tp.x, 0.0, tp.z)
		z.setup(world, "cloud", float(s["radius"]), float(s["damage"]), float(s["life"]))
	Sfx.play("whoosh", -14.0, 0.2, 0.7)


## Sends tornadoes rolling outward that drag enemies in.
func _tornado(delta: float, s: Dictionary) -> void:
	if not _ready_to_fire(delta, s):
		return
	var n: int = s["count"]
	var base := _aim(13.0)
	for i in n:
		var dir := base.rotated(Vector3.UP, TAU * float(i) / float(n)) if n > 2 \
			else base.rotated(Vector3.UP, (float(i) - (n - 1) * 0.5) * 0.6)
		var z := ZoneScript.new()
		world.add_child(z)
		var pp: Vector3 = player.global_position
		z.global_position = Vector3(pp.x, 0.0, pp.z) + dir * 1.2
		z.setup(world, "tornado", float(s["radius"]), float(s["damage"]), float(s["life"]), dir * 4.5)
	Sfx.play("whoosh", -9.0, 0.1, 0.8)


## Fires a ring of needles in every direction.
func _needles(delta: float, s: Dictionary) -> void:
	if not _ready_to_fire(delta, s):
		return
	var n: int = s["count"]
	var offset := randf() * TAU
	for i in n:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, offset + TAU * float(i) / float(n))
		var p := ProjectileScript.new()
		world.add_child(p)
		p.launch(world, player.global_position + Vector3(0.0, 0.7, 0.0), dir, 14.0, float(s["damage"]),
			0.65, int(s["pierce"]), false, null, Color(1.0, 0.97, 0.85), 0.12, "needle")
	Sfx.play("zap", -13.0, 0.1, 0.6)


func _orbit(delta: float, s: Dictionary) -> void:
	var count: int = s["count"]
	var key := "%d/%s" % [count, is_evolved()]
	if key != built_for:
		_build_orbiters(count)
		built_for = key
	global_position = player.global_position + Vector3(0.0, 0.7, 0.0)
	orbit_angle += float(s["spin"]) * delta * (2.2 if frenzy else 1.0)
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
	cooldown = float(s["cooldown"]) * (0.4 if frenzy else 1.0)
	var from: Vector3 = player.global_position + Vector3(0.0, 1.0, 0.0)
	var n: int = s["count"]
	var ev := is_evolved()
	Sfx.play("zap", -15.0, 0.1)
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
	cooldown = float(s["cooldown"]) * (0.4 if frenzy else 1.0)
	var r: float = s["radius"]
	var dmg: float = s["damage"]
	var pos: Vector3 = player.global_position
	world.ring_effect(pos, r, Color(1.0, 0.7, 0.3) if is_evolved() else Color(0.8, 0.65, 0.45), 0.35)
	world.shake(0.12)
	Sfx.play("boom", -9.0, 0.08)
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
	cooldown = float(s["cooldown"]) * (0.4 if frenzy else 1.0)
	var n: int = s["count"]
	var ev := is_evolved()
	var base := _aim(13.0)
	Sfx.play("whoosh", -12.0, 0.1)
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


## Every other volley goes for a boss in range, so bosses lose health even inside a crowd.
func _target(reach: float):
	volleys += 1
	return world.nearest_enemy(player.global_position, reach, volleys % 2 == 0)


## Weapons thrown where the guardian faces: every other volley turns toward a boss in range.
func _aim(reach: float) -> Vector3:
	volleys += 1
	var boss = world.nearest_enemy(player.global_position, reach, true) if volleys % 2 == 0 else null
	if boss != null and boss.is_boss:
		var off: Vector3 = boss.global_position - player.global_position
		off.y = 0.0
		if off.length() > 0.1:
			return off.normalized()
	return player.facing
