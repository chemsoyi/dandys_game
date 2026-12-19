extends CharacterBody3D
## A Blight creature. Chases the guardian, hurts on touch, and can be stomped from above.
## Special kinds: spitter (lobs bombs), bomber (explodes), shielder (armoured), wisp (flies),
## splitter (splits on death), burrower (travels underground, erupts under the guardian),
## pylon (stands still and calls in more Blight). Each map has its own boss.

const DAZE_TIME := 1.8
const DAZE_BONUS := 1.5
const LIGHT_OUTLINE := ["night", "volcano", "core"]
const ShotScript := preload("res://scripts/enemy_shot.gd")
const ZoneScript := preload("res://scripts/zone.gd")
const CrowdNav := preload("res://scripts/crowd_nav.gd")
var marks: Array[Node3D] = []

var kind := "slime"
var hp := 20.0
var max_hp := 20.0
var speed := 3.0
var damage := 8.0
var radius := 0.55
var center_y := 0.55
var top_height := 1.1
var xp_value := 1
var is_boss := false
var dead := false
var world
var model: Node3D
var body: Node3D
var aura: Node3D
var shape_node: CollisionShape3D
var knock := Vector3.ZERO
## Seconds left of being slowed by silk (moves at half speed).
var slow_t := 0.0
var pop := 0.0
var anim_t := 0.0
var hit_times := {}
var slam_timer := 4.0
var telegraphed := false
## A returning Rot King's second shockwave: how much wider, and how long after the first.
const ECHO_SCALE := 1.45
const ECHO_DELAY := 0.7
const STRIKE_RADIUS := 1.8
const STRIKE_DELAY := 1.0
var echo_timer := -1.0
var slams := 0
## A returning Magma Beetle charges a second time right after the first.
var follow_up := false
const CHARGE_SPEED := 17.0
const CHARGE_TIME := 0.85
var charge_len := 14.0
var blocked_t := 0.0
var summon_timer := 7.0
var shoot_timer := 1.8
## Seconds a Spore Spitter visibly winds up before each shot.
const SPIT_WINDUP := 0.55
var winding := false
var strafe := 1.0
var emerge := 0.0
var emerge_total := 0.7
var burst_color := Color(0.45, 0.3, 0.5)
var power := 1.0
## A boss is dazed after a slam or a charge: it stands still and takes extra damage.
var dazed := 0.0
## Set by the world each tick: 0 when free to attack, else the distance to wait at while circling.
var hold_r := 0.0
# bomber
var fuse := -1.0
# wisp
var hover := 1.2
# beetle charge
var charge_state := ""
var charge_timer := 4.0
var charge_dir := Vector3.ZERO
var fire_timer := 0.0
var volley_timer := 5.0
# burrower: "under" (a moving mound, cannot be hit), "rise" (warned), "up" (out and vulnerable)
const BURROW_RADIUS := 1.7
const RISE_TIME := 0.8
const UP_TIME := 3.2
var burrow_state := ""
var burrow_t := 0.0


func setup(k: String, w, difficulty: float, boss_power: float = 1.0) -> void:
	kind = k
	world = w
	power = boss_power
	anim_t = randf() * 10.0
	strafe = 1.0 if randf() < 0.5 else -1.0
	is_boss = GameData.BOSS_NAMES.has(k)
	match k:
		"slime":
			_stats(16.0, 2.6, 8.0, 0.55, 1, Color(0.5, 0.35, 0.55))
		"runner":
			_stats(9.0, 5.2, 7.0, 0.4, 1, Color(0.95, 0.35, 0.2))
		"spitter":
			_stats(24.0, 2.4, 6.0, 0.6, 3, Color(0.45, 0.8, 0.25))
		"brute":
			_stats(75.0, 1.9, 16.0, 0.8, 5, Color(0.55, 0.25, 0.6))
		"bomber":
			_stats(12.0, 4.2, 6.0, 0.45, 2, Color(1.0, 0.5, 0.15))
		"shielder":
			_stats(40.0, 1.8, 10.0, 0.65, 4, Color(0.5, 0.35, 0.2))
		"wisp":
			_stats(11.0, 3.4, 7.0, 0.4, 2, Color(0.5, 0.9, 0.95))
		"splitter":
			_stats(45.0, 2.0, 10.0, 0.85, 3, Color(0.5, 0.75, 0.3))
		"burrower":
			_stats(30.0, 4.4, 9.0, 0.55, 3, Color(0.85, 0.65, 0.35))
		"pylon":
			_stats(150.0, 0.0, 6.0, 0.9, 12, Color(0.75, 0.3, 0.9))
			summon_timer = 4.0
		"scorpion":
			_stats(3000.0, 2.7, 23.0, 1.7, 0, Color("ef973f"))
		"moth":
			_stats(3200.0, 2.2, 22.0, 1.65, 0, Color("96ffed"))
		"eye":
			_stats(3900.0, 2.1, 27.0, 1.9, 0, Color("ff4981"))
		"boss":
			_stats(3500.0, 2.3, 25.0, 1.9, 0, Color(0.9, 0.2, 0.3))
		"golem":
			_stats(3300.0, 1.8, 26.0, 1.9, 0, Color(0.6, 0.9, 1.0))
		"beetle":
			_stats(3000.0, 2.6, 24.0, 1.8, 0, Color(1.0, 0.5, 0.15))
	if is_boss:
		max_hp *= power * world.boss_hp_mult
		speed *= 1.0 + (power - 1.0) * 0.3
	else:
		max_hp *= difficulty * world.enemy_hp_mult
		speed *= minf(1.0 + (difficulty - 1.0) * 0.25, 1.6)
		damage *= 1.0 + (difficulty - 1.0) * 0.3
	damage *= world.enemy_dmg_mult
	hp = max_hp
	if kind == "wisp":
		center_y = hover
	else:
		center_y = radius * 0.5 if is_boss else radius
	top_height = center_y + radius
	add_to_group("enemies")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 2
	# Wisps float through pillars; everything else walks around them.
	collision_mask = 2 if kind == "wisp" else (2 | 8)
	shape_node = CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius
	shape_node.shape = sh
	shape_node.position.y = center_y
	add_child(shape_node)
	model = CharacterModel.build_enemy(k, radius)
	body = model.get_node("Body")
	aura = model.get_node_or_null("Aura")
	var theme := String(w.map_data.get("theme", ""))
	_outline(model, outline_for(theme), outline_for(theme, radius))
	add_child(model)
	emerge_total = 1.6 if is_boss else 0.7
	emerge = emerge_total
	model.scale = Vector3.ONE * 0.05
	if kind == "burrower":
		_set_burrowed(true)


## An outline shell that lifts the Blight off the ground: light on dark maps, dark ink on pale ones.
## The shell grows in the mesh's own units. Separate parts are unit shapes scaled up by the
## enemy's size, so a baked body (sized in world units) passes that size as `scale` to
## keep the same width.
static func outline_for(theme: String, scale: float = 1.0) -> StandardMaterial3D:
	var key := "outline_%s_%.2f" % [theme, scale]
	if not CharacterModel._mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_FRONT
		m.grow = true
		m.grow_amount = 0.045 * scale
		m.albedo_color = Color(0.93, 0.85, 1.0) if theme in LIGHT_OUTLINE else Color(0.1, 0.06, 0.14)
		CharacterModel._mat_cache[key] = m
	return CharacterModel._mat_cache[key]


## Baked details (eyes, spikes) get no shell: as small separate parts their shell was too thin to see.
func _outline(node: Node, m: Material, baked: Material) -> void:
	for c in node.get_children():
		if c.name == "Aura" or c.name == "MergedDetails":
			continue
		if c is MeshInstance3D:
			(c as MeshInstance3D).material_overlay = baked if c.name == "MergedParts" else m
		_outline(c, m, baked)


func _stats(h: float, s: float, d: float, r: float, xp: int, col: Color) -> void:
	max_hp = h
	speed = s
	damage = d
	radius = r
	xp_value = xp
	burst_color = col


func center() -> Vector3:
	return global_position + Vector3(0.0, minf(center_y, 1.6), 0.0)


## Later phases change attack patterns without shortening the dodge warnings.
func phase() -> int:
	if hp <= max_hp * 0.35:
		return 3
	return 2 if hp <= max_hp * 0.7 else 1


func _physics_process(delta: float) -> void:
	if dead:
		return
	anim_t += delta
	if aura:
		aura.rotate_y(delta * 1.2)
		var pulse := 1.0 + sin(anim_t * 4.0) * 0.08
		aura.scale = Vector3(pulse, 1.0, pulse)
	if emerge > 0.0:
		emerge -= delta
		var k := clampf(1.0 - emerge / emerge_total, 0.0, 1.0)
		var s := k * k * (3.0 - 2.0 * k)
		model.scale = Vector3.ONE * maxf(s, 0.05)
		model.position.y = -0.4 * (1.0 - s)
		return
	var p = world.player
	var to: Vector3 = p.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var dir := Vector3.ZERO
	if dist > 0.01:
		dir = to / dist
	var move := dir
	var spd := speed
	if is_boss and phase() == 3:
		spd *= 1.18
	if slow_t > 0.0:
		slow_t -= delta
		spd *= 0.5
	match kind:
		"boss", "golem", "scorpion", "moth", "eye":
			if telegraphed:
				spd = 0.0
			elif kind == "moth" and dist < 8.0:
				move = dir.cross(Vector3.UP) * (1.0 if slams % 2 == 0 else -1.0)
		"spitter":
			if dist < 6.0:
				move = -dir
			elif dist < 9.5:
				move = dir.cross(Vector3.UP) * strafe * 0.6
		"wisp":
			move = (dir + dir.cross(Vector3.UP) * sin(anim_t * 2.0) * 0.6).normalized()
		"bomber":
			if fuse >= 0.0:
				spd = 0.0
		"burrower":
			spd *= {"under": 1.0, "rise": 0.0}.get(burrow_state, 0.35)
		"beetle":
			if charge_state == "aim":
				spd = 0.0
			elif charge_state == "charge":
				move = charge_dir
				spd = CHARGE_SPEED
	if not is_boss and kind != "wisp" and emerge <= 0.0:
		if kind != "spitter":
			move = CrowdNav.detour(global_position, p.global_position, move, world.obstacles, radius, strafe)
		move = _crowd_steer(move, dir, dist)
	if dazed > 0.0:
		dazed -= delta
		spd = 0.0
		model.rotation.z = sin(anim_t * 14.0) * 0.1 * minf(dazed, 1.0)
	velocity = move * spd + knock
	velocity.y = 0.0
	knock = knock.lerp(Vector3.ZERO, minf(1.0, 8.0 * delta))
	var before := global_position
	move_and_slide()
	global_position.y = 0.0
	if charge_state == "charge":
		_check_charge_blocked(delta, (global_position - before).length(), spd)
	if charge_state == "charge":
		model.rotation.y = atan2(charge_dir.x, charge_dir.z)
	elif dir != Vector3.ZERO:
		model.rotation.y = atan2(dir.x, dir.z)

	if kind == "wisp":
		_wisp_hover(delta, p)

	# Touching the guardian hurts it, unless the guardian is above us (stomping) or a giant.
	var player_y: float = p.global_position.y
	var above := player_y >= global_position.y + top_height - 0.25
	var below := kind == "wisp" and player_y + 1.3 < center_y - radius
	if dist < radius + 0.4 and not above and not below and not p.giant and can_touch(burrow_state):
		var dmg := damage * (1.6 if charge_state == "charge" else 1.0)
		p.hurt(dmg, _name() + ("'s charge" if charge_state == "charge" else ""), charge_state == "charge")
		if p.thorns and can_hit("thorns", 0.5):
			take_damage(12.0 + p.stomp_damage * 0.3)

	var squish := sin(anim_t * (10.0 if kind == "runner" else 6.0)) * 0.08
	pop = maxf(pop - delta * 5.0, 0.0)
	var grow := pop * 0.3
	if fuse >= 0.0:
		grow += absf(sin(anim_t * 25.0)) * 0.25
	body.scale = Vector3(1.0 - squish + grow, 1.0 + squish + grow, 1.0 - squish + grow)

	match kind:
		"spitter":
			_spitter_logic(delta, dist, p)
		"bomber":
			_bomber_logic(delta, dist)
		"burrower":
			_burrower_logic(delta, dist)
		"pylon":
			_summon_logic(delta, "slime" if world.time_alive < 60.0 else "runner", 2, 7.0)
		"boss":
			_slam_logic(delta, dist, 7.0, 4.5)
			_summon_logic(delta, "runner" if phase() >= 2 else "slime", 4, 8.0)
		"golem":
			_slam_logic(delta, dist, 6.0, 5.0)
			_golem_volley(delta, p)
		"scorpion", "moth", "eye":
			_pattern_logic(delta, dir)
			if kind == "eye" and phase() >= 2:
				_summon_logic(delta, "wisp" if phase() == 2 else "runner", 2, 10.0)
		"beetle":
			_beetle_charge(delta, p)
			_summon_logic(delta, "bomber" if phase() >= 2 else "runner", 3, 9.0)


## Spread out from neighbours. Blight that is not among the nearest few waits at its hold
## distance and circles there until its turn, instead of piling on.
func _crowd_steer(move: Vector3, dir: Vector3, dist: float) -> Vector3:
	if hold_r > 0.0 and kind != "spitter" and dist < hold_r + 1.5:
		move = dir.cross(Vector3.UP) * strafe * 0.6 - dir * clampf((hold_r - dist) * 0.6, -0.4, 1.0)
	return (move + world.separation(self) * 1.6).limit_length(1.0)


# ---------------------------------------------------------------- special behaviour

## Wisps rise to reach a guardian standing on a pillar.
func _wisp_hover(delta: float, p) -> void:
	var py: float = p.global_position.y
	var target_h := maxf(1.1, py + 0.7) + sin(anim_t * 3.0) * 0.2
	hover = lerpf(hover, target_h, minf(1.0, 2.0 * delta))
	center_y = hover
	top_height = center_y + radius
	shape_node.position.y = center_y
	body.position.y = center_y


func _spitter_logic(delta: float, dist: float, p) -> void:
	shoot_timer -= delta
	if dist > 15.0:
		shoot_timer = maxf(shoot_timer, SPIT_WINDUP + 0.1)
		return
	if shoot_timer <= SPIT_WINDUP and not winding:
		# A visible wind-up: the spitter swells and a "!" pops up before every shot.
		winding = true
		var cue = world.show_damage(global_position + Vector3(0.0, radius * 2.6, 0.0), 0.0, false, "!")
		if cue != null:
			cue.modulate = Color(0.8, 1.0, 0.3)
		Sfx.play("spit", -12.0, 0.05, 0.6)
	if winding:
		pop = maxf(pop, 1.0 - shoot_timer / SPIT_WINDUP)
	if shoot_timer > 0.0:
		return
	winding = false
	shoot_timer = randf_range(2.6, 3.4)
	var target: Vector3 = p.global_position + Vector3(p.velocity.x, 0.0, p.velocity.z) * 0.6
	target.y = world.ground_height_at(target)
	var shot := ShotScript.new()
	world.add_child(shot)
	shot.launch(world, global_position + Vector3(0.0, radius * 1.2, 0.0), target, 1.15, damage * 1.5)
	pop = 1.0
	Sfx.play("spit", -6.0, 0.1)


## Whether touching hurts in this burrow state: a Burrower only does once fully out, so the
## warned eruption is its one attack while rising ("" = not a Burrower).
static func can_touch(state: String) -> bool:
	return state == "" or state == "up"


## Tunnels to the guardian as a mound, then erupts out of a warned circle and stays out,
## open to hits and stomps, before digging back in.
func _burrower_logic(delta: float, dist: float) -> void:
	if world.finished:
		queue_free()
		return
	burrow_t -= delta
	match burrow_state:
		"under":
			body.position.y = -0.6
			if dist < 0.8 or burrow_t <= 0.0:
				burrow_state = "rise"
				burrow_t = RISE_TIME
				world.warn_area(self, BURROW_RADIUS, RISE_TIME)
				Sfx.play("warn", -8.0, 0.1, 1.6)
		"rise":
			if burrow_t <= 0.0:
				_erupt()
		"up":
			if burrow_t <= 0.0:
				_set_burrowed(true)


func _erupt() -> void:
	burrow_state = "up"
	burrow_t = UP_TIME
	_set_burrowed(false)
	world.burst(global_position, Color(0.9, 0.75, 0.45), 16, 5.0)
	world.ring_effect(global_position, BURROW_RADIUS, burst_color, 0.35)
	Sfx.play("splat", -4.0, 0.1, 0.8)
	var p = world.player
	var off: Vector3 = p.global_position - global_position
	if Vector2(off.x, off.z).length() < BURROW_RADIUS and p.is_on_floor():
		p.hurt(damage * 1.5, "a Sand Burrower's ambush", true)


## Underground the Burrower is only a moving mound: no hits, no collisions, no targeting.
func _set_burrowed(under: bool) -> void:
	var mound := model.get_node_or_null("Mound") as Node3D
	if mound:
		mound.visible = under
	body.visible = not under
	body.position.y = 0.0
	collision_layer = 0 if under else 2
	if under:
		burrow_state = "under"
		burrow_t = 5.0
		remove_from_group("enemies")
	elif not is_in_group("enemies"):
		add_to_group("enemies")


## Runs up, lights its fuse (warning circle) and explodes - hurting the guardian and other Blight.
func _bomber_logic(delta: float, dist: float) -> void:
	if fuse < 0.0:
		if dist < 2.2:
			fuse = 0.9
			world.warn_area(self, 2.5, 0.9)
			Sfx.play("warn", -6.0, 0.1, 1.4)
		return
	fuse -= delta
	if fuse <= 0.0:
		world.explosion(global_position, 2.5, damage * 3.0, 45.0, self)
		dead = true
		remove_from_group("enemies")
		world.on_enemy_killed(self)
		queue_free()


func _slam_logic(delta: float, dist: float, slam_radius: float, interval: float) -> void:
	slam_timer -= delta
	if slam_timer <= 1.25 and not telegraphed:
		telegraphed = true
		world.warn_area(self, slam_radius, slam_timer)
		Sfx.play("warn", -4.0, 0.0)
	if echo_timer >= 0.0:
		echo_timer -= delta
		if echo_timer < 0.0:
			_slam_hit(dist, slam_radius * ECHO_SCALE)
	if slam_timer <= 0.0:
		slam_timer = interval / (1.0 + (power - 1.0) * 0.5)
		telegraphed = false
		if kind == "boss" and (power >= GameData.RETURNING_POWER or phase() == 3):
			# A returning Rot King alternates: a wider, delayed shockwave, then a scatter of small strikes.
			slams += 1
			if slams % 2 == 1:
				echo_timer = ECHO_DELAY
				world.warn_area(self, slam_radius * ECHO_SCALE, ECHO_DELAY)
			else:
				_scatter_strikes()
		_slam_hit(dist, slam_radius)
		_daze(DAZE_TIME)


## Small warned impacts around the guardian, which it escapes by stepping between them.
func _scatter_strikes() -> void:
	var p = world.player
	for i in 4:
		var at: Vector3 = p.global_position + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 4.0 + randf() * 0.6) * randf_range(1.0, 3.5)
		if i == 0:
			at = p.global_position
		at.y = 0.0
		var spot := Node3D.new()
		world.add_child(spot)
		spot.global_position = at
		world.warn_area(spot, STRIKE_RADIUS, STRIKE_DELAY)
		get_tree().create_timer(STRIKE_DELAY, false).timeout.connect(_strike.bind(spot))


func _strike(spot: Node3D) -> void:
	if not is_instance_valid(spot):
		return
	world.ring_effect(spot.global_position, STRIKE_RADIUS, burst_color, 0.35)
	world.burst(spot.global_position, burst_color, 10, 5.0)
	var p = world.player
	var off: Vector3 = p.global_position - spot.global_position
	if not dead and Vector2(off.x, off.z).length() < STRIKE_RADIUS and p.is_on_floor():
		p.hurt(damage * 0.6, _name() + "'s falling strike", true)
	spot.queue_free()


func _slam_hit(dist: float, slam_radius: float) -> void:
	world.ring_effect(global_position, slam_radius, burst_color, 0.5)
	world.burst(global_position, Color(0.6, 0.45, 0.3) if kind == "boss" else Color(0.8, 0.95, 1.0), 24, 7.0)
	world.shake(0.45)
	Sfx.play("slam", 0.0, 0.03)
	var p = world.player
	if dist < slam_radius and p.is_on_floor():
		p.hurt(damage, _name() + "'s slam", true)


func _name() -> String:
	return String(GameData.BOSS_NAMES[kind]).capitalize() if is_boss else String(GameData.ENEMY_NAMES.get(kind, kind))


func _summon_logic(delta: float, minion: String, count: int, interval: float) -> void:
	summon_timer -= delta
	if summon_timer <= 0.0:
		summon_timer = interval
		for i in count:
			var a := TAU * i / float(count)
			world.spawn_enemy(minion, global_position + Vector3(cos(a), 0.0, sin(a)) * 3.0)


## The Frost Golem hurls a volley of ice boulders at and around the guardian.
func _golem_volley(delta: float, p) -> void:
	volley_timer -= delta
	if volley_timer > 0.0:
		return
	volley_timer = 6.0 / (1.0 + (power - 1.0) * 0.5)
	var center_t: Vector3 = p.global_position
	var volley := 3 if phase() == 1 else 5
	for i in volley:
		var off := Vector3.ZERO if i == 0 else Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0))
		if volley == 5 and i > 0:
			var angle := PI / 4 if phase() == 3 else 0.0
			off = Vector3.RIGHT.rotated(Vector3.UP, angle + i * PI / 2) * 4.2
		var target := center_t + off
		target.y = world.ground_height_at(target)
		var shot := ShotScript.new()
		shot.source = "an ice boulder"
		world.add_child(shot)
		shot.launch(world, global_position + Vector3(0.0, radius * 2.2, 0.0), target, 1.3 + i * 0.15,
			damage * 0.8, 1.9, Color(0.6, 0.9, 1.0))
	pop = 1.0
	Sfx.play("roar", -8.0, 0.1, 1.5)


## The Magma Beetle aims (red lane), then charges in a straight line leaving fire behind.
func _beetle_charge(delta: float, p) -> void:
	charge_timer -= delta
	match charge_state:
		"":
			if charge_timer <= 0.0:
				charge_state = "aim"
				charge_timer = 0.9
				var to: Vector3 = p.global_position - global_position
				to.y = 0.0
				charge_dir = to.normalized() if to.length() > 0.1 else Vector3.FORWARD
				# The lane shows exactly where the charge can reach before a wall or pillar.
				charge_len = maxf(world.charge_reach(global_position, charge_dir, CHARGE_SPEED * CHARGE_TIME, radius), 3.0)
				world.warn_lane(global_position, charge_dir, charge_len + radius, radius * 1.6, 0.9)
				Sfx.play("roar", -4.0, 0.0, 0.9)
		"aim":
			if charge_timer <= 0.0:
				charge_state = "charge"
				charge_timer = charge_len / CHARGE_SPEED
				blocked_t = 0.0
				# Plough through the Blight; only scenery can stop a charge.
				collision_mask = 8
				fire_timer = 0.0
				world.shake(0.3)
		"charge":
			fire_timer -= delta
			if fire_timer <= 0.0:
				fire_timer = 0.12
				var z := ZoneScript.new()
				world.add_child(z)
				z.global_position = Vector3(global_position.x, 0.0, global_position.z)
				z.setup(world, "fire", 1.1, 16.0, 2.5)
			_shove_aside()
			if charge_timer <= 0.0:
				charge_state = ""
				collision_mask = 2 | 8
				follow_up = (power >= GameData.RETURNING_POWER or phase() == 3) and not follow_up
				charge_timer = 0.35 if follow_up else 8.0 / (1.0 + (power - 1.0) * 0.5)
				if not follow_up:
					_daze(DAZE_TIME)


## Knock smaller Blight out of the charging beetle's path.
func _shove_aside() -> void:
	for e in world.enemies_cache:
		if e == self or not is_instance_valid(e) or e.is_boss:
			continue
		var off: Vector3 = e.global_position - global_position
		off.y = 0.0
		if off.length() < radius + 1.0:
			var side := charge_dir.cross(Vector3.UP) * (1.0 if off.dot(charge_dir.cross(Vector3.UP)) >= 0.0 else -1.0)
			e.knock = side * 9.0 + charge_dir * 4.0


## Something unexpected (a crowd, a moving lift) stopped the charge: crash, bounce back and recover.
func _check_charge_blocked(delta: float, moved: float, spd: float) -> void:
	blocked_t = blocked_t + delta if moved < spd * delta * 0.3 else 0.0
	if blocked_t < 0.08:
		return
	charge_state = ""
	collision_mask = 2 | 8
	follow_up = false
	charge_timer = 2.0 + 6.0 / (1.0 + (power - 1.0) * 0.5)
	knock = -charge_dir * 9.0
	world.burst(global_position, Color(0.75, 0.6, 0.45), 18, 6.0)
	world.impact_burst(global_position + charge_dir * radius, radius * 1.6, 0.3)
	world.shake(0.35)
	Sfx.play("slam", -2.0, 0.05, 0.8)
	pop = 1.0
	_daze(DAZE_TIME * 1.5)


## The opening after a big move: the boss wobbles in place and takes extra damage.
func _daze(time: float) -> void:
	if not is_boss or dead:
		return
	dazed = time
	world.impact_burst(global_position, radius, 0.25)


# ---------------------------------------------------------------- damage

## `heavy` hits (stomps, ground pounds, dashes, explosions) pierce a Barkback's armour.
func take_damage(amount: float, heavy: bool = false) -> void:
	if dead:
		return
	if kind == "shielder" and not heavy:
		amount *= 0.25
	amount *= world.damage_boost
	if dazed > 0.0:
		amount *= DAZE_BONUS
	var previous := phase() if is_boss else 1
	hp -= amount
	if is_boss and hp > 0 and phase() != previous:
		world.burst(center(), Color("ffa34a"), 18, 4.0)
		Sfx.play("roar", -8.0, 0.0, 1.0 + phase() * 0.1)
	pop = 1.0
	Sfx.play("hit", -13.0, 0.15)
	# Hits on a dazed boss show big and gold, so the opening visibly pays off.
	world.show_damage(global_position + Vector3(0.0, top_height + 0.3, 0.0), amount, heavy or dazed > 0.0)
	if not is_boss and kind != "pylon":
		var away: Vector3 = global_position - world.player.global_position
		away.y = 0.0
		if away.length() > 0.01:
			knock = away.normalized() * (2.5 if kind in ["brute", "shielder", "splitter"] else 7.0)
	if hp <= 0.0:
		_die()


func _die() -> void:
	dead = true
	remove_from_group("enemies")
	Sfx.play("pop", -8.0, 0.12)
	if kind == "splitter":
		for i in 3:
			var a := TAU * i / 3.0
			world.spawn_enemy("slime", global_position + Vector3(cos(a), 0.0, sin(a)) * 1.0, true)
	world.on_enemy_killed(self)
	queue_free()


## Caught by Lilypip's tongue: counts as a kill straight away (crystals drop, nothing splits
## off) and stops moving; the tongue then reels it in and frees it.
func catch_on_tongue() -> void:
	if dead:
		return
	dead = true
	remove_from_group("enemies")
	collision_layer = 0
	collision_mask = 0
	world.on_enemy_killed(self)


## Removes the enemy with a puff but no rewards (used when the last boss falls).
func vanish() -> void:
	if dead:
		return
	dead = true
	remove_from_group("enemies")
	world.burst(global_position, burst_color, 8, 3.0)
	queue_free()


## Per-source hit cooldown so orbiting weapons don't hit every frame.
func can_hit(key: String, cooldown: float) -> bool:
	var now: float = world.time_alive
	if hit_times.get(key, -999.0) + cooldown > now:
		return false
	hit_times[key] = now
	return true


## Store offsets on the ground at windup. Scorpion strikes along a line, the
## moth leaves an open centre, and the eye rotates its cross between attacks.
static func strike_pattern(boss_kind: String, stage: int, turn: int, forward: Vector3) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	match boss_kind:
		"scorpion":
			for i in range(-stage, 2):
				spots.append(forward * (3.1 * i))
		"moth":
			for i in 4 + stage:
				spots.append(forward.rotated(Vector3.UP, TAU * i / (4 + stage)) * 3.5)
		"eye":
			spots.append(Vector3.ZERO)
			for i in 4:
				var ray := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 2.0 + turn * PI / 4.0)
				spots.append(ray * 3.25)
				if stage == 3:
					spots.append(ray * 6.5)
	return spots


func _pattern_logic(delta: float, dir: Vector3) -> void:
	match kind:
		"scorpion":
			body.get_node("Tail").rotation.x = 0.42 if telegraphed else sin(anim_t * 3.0) * 0.1
		"moth":
			body.get_node("LeftWing").rotation.y = sin(anim_t * 6.0) * 0.55
			body.get_node("RightWing").rotation.y = -sin(anim_t * 6.0) * 0.55
		"eye":
			body.get_node("Crown").rotation.z += delta * (2.5 if telegraphed else 0.55)
	slam_timer -= delta
	if not telegraphed and slam_timer <= 1.35:
		telegraphed = true
		slam_timer = 1.35
		var target: Vector3 = world.player.global_position
		target.y = 0.0
		var forward := dir if dir != Vector3.ZERO else Vector3.FORWARD
		for offset in strike_pattern(kind, phase(), slams, forward):
			var mark := Node3D.new()
			mark.top_level = true
			add_child(mark)
			mark.global_position = target + offset
			marks.append(mark)
			world.warn_area(mark, STRIKE_RADIUS, slam_timer)
		Sfx.play("warn", -4.0, 0.0)
	elif telegraphed and slam_timer <= 0.0:
		telegraphed = false
		slams += 1
		slam_timer = 5.4 - phase() * 0.45
		for mark in marks:
			_strike(mark)
		marks.clear()
		Sfx.play("slam", -3.0, 0.03)
		world.shake(0.22)
		_daze(DAZE_TIME)
