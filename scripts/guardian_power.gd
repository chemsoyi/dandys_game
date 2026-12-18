extends RefCounted
## A guardian's charged ability. Spend only when it can affect a live target.
const MOVES := {
	"wriggle": ["Earthsplit", "A quake hits nearby enemies harder up close."],
	"munch": ["Silk Snare", "Slow a wide circle of enemies for 5s."],
	"thistle": ["Briar Rush", "Blast enemies back and refresh Dash."],
	"glim": ["Comet Strike", "Strike the boss or nearest target and its neighbours."],
	"cobble": ["Stoneguard", "Repel enemies and block hits for 3s."],
	"lilypip": ["Lily Feast", "Drain nearby enemies for up to 30 HP."],
	"puffcap": ["Spore Bloom", "Slow nearby enemies and heal 20 HP."],
	"zephyr": ["Cyclone", "Gather enemies into a whirlwind ahead."],
	"prickle": ["Thornburst", "Pierce armour and deal extra damage to tough foes."],
	"buzzby": ["Hive Surge", "Recharge flight and zap up to 10 enemies."],
	"sprig": ["Leaf Storm", "Slice a long lane through the nearest threat."],
	"gourdon": ["Harvest Moon", "Blast an area around the largest nearby threat."],
	"plume": ["Skyhunter", "Refill flight and dive on a boss or nearby foe."],
}

var charge := 0.0
var uses := 0
var perfects := 0
var dodge_available := false


func gain(points: float) -> void:
	charge = clampf(charge + points, 0.0, 100.0)


func perfect() -> bool:
	if not dodge_available:
		return false
	dodge_available = false
	perfects += 1
	gain(25.0)
	return true


func activate(p) -> bool:
	if charge < 100.0 or p.is_dead or p.world.finished:
		return false
	var w = p.world
	var origin: Vector3 = p.global_position
	var id: String = p.data["id"]
	var targets: Array = w.enemies_near(origin, 18.0).filter(func(e) -> bool: return e.emerge <= 0.0)
	if targets.is_empty():
		return false
	var aim = targets[0]
	for e in targets:
		if e.is_boss or (id == "gourdon" and e.max_hp > aim.max_hp):
			aim = e
		if e.is_boss:
			break
	var direction: Vector3 = (aim.global_position - origin).slide(Vector3.UP).normalized()
	var center := origin
	var radius := 8.0
	if id in ["glim", "gourdon", "plume"]:
		center = aim.global_position
		radius = 7.0 if id == "gourdon" else 4.0
	elif id == "zephyr":
		center += direction * 4.0
	elif id in ["munch", "buzzby", "sprig"]:
		radius = 18.0 if id != "munch" else 12.0
	var hits: Array = []
	for e in targets:
		var offset: Vector3 = (e.global_position - center).slide(Vector3.UP)
		if offset.length() > radius + e.radius:
			continue
		if id == "sprig" and (offset.dot(direction) < 0 or offset.cross(direction).length() > 2.2 + e.radius):
			continue
		hits.append(e)
		if id == "buzzby" and hits.size() == 10:
			break
	if hits.is_empty():
		return false
	charge = 0.0
	uses += 1
	match id:
		"cobble": p.invuln = maxf(p.invuln, 3.0)
		"thistle": p.dash_cd = 0.0
		"puffcap": p.heal(20.0)
		"lilypip": p.heal(minf(30.0, hits.size() * 5.0))
		"buzzby", "plume": p.fly_meter = p.fly_max
	var tint: Color = p.data["color"].lightened(0.3)
	w.burst(center, tint, 24, 7.0)
	w.impact_burst(center, minf(radius, 7.0), 0.35)
	Sfx.play("powerup", -4.0)
	w.show_damage(origin + Vector3.UP * 1.8, 0, true, MOVES[id][0])
	var base: float = 44.0 + 9.0 * w.weapon.level
	for e in hits:
		if e.dead or w.finished:
			continue
		var off: Vector3 = (e.global_position - center).slide(Vector3.UP)
		var damage := base
		match id:
			"wriggle": damage *= 2.0 - clampf(off.length() / radius, 0.0, 1.0)
			"glim": damage *= 2.1 if e == aim else 0.8
			"plume": damage *= 2.6 if e == aim else 0.4
			"gourdon", "sprig": damage *= 1.35
			"prickle": damage *= 1.8 if e.max_hp >= 80 else 1.0
			"munch", "puffcap":
				e.slow_t = maxf(e.slow_t, 5.0 if id == "munch" else 2.5)
				damage *= 0.7
		e.take_damage(damage, true)
		if not e.is_boss and not e.dead:
			match id:
				"zephyr": e.knock = -off.limit_length(5.0) * 6.0
				"thistle", "cobble": e.knock = off.normalized() * 22.0
		if id in ["buzzby", "sprig", "plume"]:
			w.burst(e.center(), tint, 5, 3.0)
	return true
