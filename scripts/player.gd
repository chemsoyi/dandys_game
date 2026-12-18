extends CharacterBody3D

const HeroAnim := preload("res://scripts/hero_anim.gd")
## The guardian: camera-relative movement, jump, stomp combos, ground pound and dash.

signal died
signal hp_changed

const GRAVITY := 26.0
const COYOTE_TIME := 0.1
const JUMP_BUFFER_TIME := 0.12
const DASH_TIME := 0.18
const DASH_SPEED := 22.0
const POUND_SPEED := 30.0
const BOUNCE_PAD_VELOCITY := 21.0
const GUIDE_DOTS := 12
const FOOT_SAFE := Color(1.0, 0.85, 0.2)
const FOOT_DANGER := Color(1.0, 0.12, 0.15)

var data: Dictionary
var world
var max_hp := 100.0
var hp := 100.0
var speed := 7.0
## Chest curses: "sluggish" slows movement, "fragile" makes hits hurt 50% more.
var speed_mult := 1.0
var fragile := false
## More chest effects: "shield" blocks all damage, "tired" stops dashing,
## "heavy" makes every jump lower.
var shielded := false
var tired := false
var jump_mult := 1.0
var shield_bubble: Node3D
var jump_velocity := 10.5
var stomp_damage := 25.0
var magnet_range := 3.0
var dash_cooldown_max := 1.1
var pound_power := 1.0
var invuln := 0.0
var blink := 0.0
var is_dead := false
var facing := Vector3(0, 0, 1)
var model: Node3D
var body: Node3D
var hover := false
var anim_t := 0.0
var gait_t := 0.0
var walk_blend := 0.0

var air_time := 0.0
var coyote := 0.0
var jump_buffer := 0.0
var combo := 0
var pounding := false
var pound_start_y := 0.0
var dashing := 0.0
var dash_dir := Vector3.ZERO
var dash_cd := 0.0
var dash_hits := {}
const Power := preload("res://scripts/guardian_power.gd")
var power := Power.new()
var was_on_floor := true
var squash := 0.0
var giant := false

# Guardian skills.
## Seconds of flight on a full meter (set per guardian by "fly_time", default 10).
var fly_max := 10.0
var skill := ""
var flying := false
var fly_meter := fly_max
var air_jumps := 0
var regen := 0.0
var thorns := false
var xp_bonus := 1.0
var dash_reach := 0.6
var revive_ready := false
var revives := 0
var can_fly := false
var fly_tap := false
var fly_hold_t := 0.0
var ai_hold := 0.0
const FLY_TAP_TIME := 0.2
## Automatic special move: "sting" (Buzzby) or "eat" (Lilypip). Ready at the start, then on cooldown.
var special := ""
var special_cd := 0.0
var special_cd_max := 20.0
var specials_used := 0
## Sting animation: hold Buzzby facing its target, and lift it during the strike.
var sting_lock := 0.0
var sting_lift := 0.0
## Extra forward tilt of the body during Plume's peck (added on top of the running lean).
var peck_tilt := 0.0
var lean_x := 0.0
var sting_ring: Node3D
## Enemies must come this close (in metres) before Buzzby can sting them.
const STING_RANGE := 2.5
## Plume's peck: a short reach and a quick recharge. Regular enemies are defeated outright;
## bosses can be pecked too, but only take PECK_BOSS_DAMAGE.
const PECK_RANGE := 1.5
const PECK_BOSS_DAMAGE := 70.0
## Gobble reaches the nearest enemy anywhere on the island.
const EAT_RANGE := 1000.0
# Map effects (set each frame by the world / zones).
var ice := false
var slow_factor := 1.0
## Set each tick by map events (a Frosty Peaks blizzard gust pushes the guardian along).
var wind := Vector3.ZERO
var flights := 0
var air_jumps_used := 0

# Used by the automated test mode.
var use_ai := false
var ai_input := Vector2.ZERO
var ai_jump := false
var ai_dash := false
var god_mode := false
var damage_taken := 0.0
var last_hit := ""
var stomps := 0
var pounds := 0
var dashes := 0
var bounces := 0
var max_combo := 0

var marker_ring: MeshInstance3D
var marker_mat: StandardMaterial3D
var marker_arrow: MeshInstance3D
var guide: Node3D
var guide_dots: Array[MeshInstance3D] = []
var landing_ring: Node3D
var landing_mat: StandardMaterial3D


func setup(d: Dictionary, w) -> void:
	data = d
	world = w
	max_hp = d["max_hp"]
	hp = max_hp
	speed = d["speed"]
	jump_velocity = d["jump"]
	stomp_damage = d["stomp"]
	hover = d["id"] == "glim"
	skill = String(d.get("skill", ""))
	regen = 1.5 if skill == "regen" else 0.0
	thorns = skill == "thorns"
	if skill == "nectar":
		magnet_range *= 2.5
		xp_bonus = 1.25
	if skill == "quickstep":
		dash_cooldown_max *= 0.5
		dash_reach = 1.5
	revive_ready = skill == "revive"
	var abilities: Array = d.get("abilities", [])
	can_fly = skill == "fly" or abilities.has("fly")
	fly_max = float(d.get("fly_time", 10.0))
	fly_meter = fly_max
	if abilities.has("sting"):
		special = "sting"
		special_cd_max = 15.0
	elif abilities.has("peck"):
		special = "peck"
		special_cd_max = 3.0
	elif abilities.has("eat"):
		special = "eat"
		special_cd_max = 10.0
	collision_layer = 1
	collision_mask = 4 | 2 | 8
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.2
	cs.shape = cap
	cs.position.y = 0.6
	add_child(cs)
	model = CharacterModel.build_hero(String(d["id"]))
	body = model.get_node("Body")
	add_child(model)
	_build_marker()
	_build_jump_guide()
	if special == "sting":
		_build_sting_ring(STING_RANGE, Color(1.0, 0.8, 0.15))
	elif special == "peck":
		_build_sting_ring(PECK_RANGE, Color(1.0, 0.35, 0.25))


# ---------------------------------------------------------------- main loop

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	var input := ai_input if use_ai else Input.get_vector("move_left", "move_right", "move_up", "move_down")
	# Movement is relative to the camera, which the player can rotate.
	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, world.cam_yaw)
	if dir.length() > 1.0:
		dir = dir.normalized()

	var on_floor := is_on_floor()
	if on_floor:
		coyote = COYOTE_TIME
		air_time = 0.0
		air_jumps = 1 if skill == "double_jump" else 0
		fly_meter = minf(fly_max, fly_meter + delta * fly_max / 4.0)
		flying = false
	else:
		coyote -= delta
		air_time += delta
	var jump_pressed := ai_jump if use_ai else Input.is_action_just_pressed("jump")
	var dash_pressed := ai_dash if use_ai else Input.is_action_just_pressed("dash")
	if use_ai and ai_jump:
		# The test bot sometimes holds the button (to fly) and sometimes just taps it.
		ai_hold = randf_range(0.4, 3.0) if randf() < 0.6 else 0.05
	ai_hold = maxf(ai_hold - delta, 0.0)
	var jump_held := ai_hold > 0.0 if use_ai else Input.is_action_pressed("jump")
	ai_jump = false
	ai_dash = false
	jump_buffer = JUMP_BUFFER_TIME if jump_pressed else jump_buffer - delta
	dash_cd -= delta
	power.gain(2.5 * delta)
	if Input.is_action_just_pressed("ultimate") or (use_ai and power.charge >= 100.0 and world.boss_spawned):
		power.activate(self)

	if dash_pressed and dash_cd <= 0.0 and not pounding and not tired:
		_start_dash(dir)

	if dashing > 0.0:
		dashing -= delta
		velocity.x = dash_dir.x * DASH_SPEED
		velocity.z = dash_dir.z * DASH_SPEED
		velocity.y = maxf(velocity.y - GRAVITY * 0.3 * delta, -3.0)
		_dash_hits()
		if randi() % 2 == 0:
			world.afterimage(global_position, data["color"])
	elif pounding:
		velocity = Vector3(0.0, -POUND_SPEED, 0.0)
	else:
		var move_speed := speed * speed_mult * slow_factor * (1.15 if flying else 1.0)
		var target := Vector2(dir.x, dir.z) * move_speed + Vector2(wind.x, wind.z)
		if ice and on_floor:
			# Ice: you keep sliding and turn slowly.
			var cur := Vector2(velocity.x, velocity.z).lerp(target, minf(1.0, 2.5 * delta))
			velocity.x = cur.x
			velocity.z = cur.y
		else:
			velocity.x = target.x
			velocity.z = target.y
		# Flight is held: Glim and Buzzby fly only while Jump stays held in mid-air.
		if can_fly and not on_floor:
			if flying and not jump_held:
				flying = false
				if fly_tap and fly_hold_t < FLY_TAP_TIME:
					_start_pound()  # a quick tap in mid-air is still a ground pound
			elif not flying and jump_held and not jump_pressed and velocity.y <= 0.0 \
					and air_time > 0.12 and fly_meter > 0.3:
				# Kept holding Jump from take-off: start flying at the top of the jump.
				_start_flight(false)
		if pounding:
			pass
		elif flying:
			fly_hold_t += delta
			_fly(delta)
		elif not on_floor:
			velocity.y -= GRAVITY * delta
		if jump_buffer > 0.0 and coyote > 0.0:
			_jump(jump_velocity)
			jump_buffer = 0.0
		elif jump_pressed and not on_floor and air_time > 0.12:
			_air_action()

	var was_falling := velocity.y < -0.5
	move_and_slide()
	var handled := false
	if was_falling:
		handled = _check_landing()
	if is_on_floor() and not handled:
		if pounding:
			_pound_impact()
		elif not was_on_floor:
			_land()
	was_on_floor = is_on_floor()

	var flat := Vector2(global_position.x, global_position.z)
	var limit: float = world.ARENA_RADIUS
	if flat.length() > limit:
		flat = flat.normalized() * limit
		global_position.x = flat.x
		global_position.z = flat.y
	if global_position.y < -6.0:
		global_position = Vector3(0, 1, 0)

	var moving := dir.length() > 0.1
	sting_lock = maxf(sting_lock - delta, 0.0)
	if moving and dashing <= 0.0:
		facing = dir.normalized()
		if sting_lock <= 0.0:  # keep facing the target while stinging
			model.rotation.y = lerp_angle(model.rotation.y, atan2(dir.x, dir.z), minf(1.0, 14.0 * delta))
	if giant:
		_giant_crush()
	if regen > 0.0 and hp < max_hp:
		hp = minf(hp + regen * delta, max_hp)
	if special != "":
		_special(delta)
	slow_factor = 1.0

	invuln = maxf(invuln - delta, 0.0)
	blink = maxf(blink - delta, 0.0)
	model.visible = blink <= 0.0 or int(blink * 20.0) % 2 == 0
	_animate(delta, moving)
	_update_aids(delta)


# ---------------------------------------------------------------- moves

func _jump(v: float, sound: bool = true) -> void:
	velocity.y = v * jump_mult
	coyote = 0.0
	squash = 0.35
	if sound:
		Sfx.play("jump", -6.0)


func _land() -> void:
	squash = -0.35
	if combo >= 2:
		world.combo_ended(combo)
	combo = 0
	if air_time > 0.45 or velocity.y < -12.0:
		world.dust(global_position)


## Landing on something from above: an enemy (stomp), or a bounce mushroom.
func _check_landing() -> bool:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y < 0.55:
			continue
		var col = c.get_collider()
		if col == null:
			continue
		if col.is_in_group("enemies"):
			if pounding:
				col.take_damage(stomp_damage * 2.0 * pound_power, true)
				_pound_impact()
				return true
			combo += 1
			max_combo = maxi(max_combo, combo)
			var mult := minf(1.0 + 0.2 * (combo - 1), 3.0)
			col.take_damage(stomp_damage * mult * (2.0 if giant else 1.0), true)
			stomps += 1
			Sfx.play("stomp", -2.0, 0.0, 1.0 + minf(combo, 10) * 0.06)
			_jump(jump_velocity * 0.9, false)
			invuln = maxf(invuln, 0.15)
			world.on_stomp(global_position, combo)
			return true
		if col.has_meta("bounce"):
			var super_bounce := pounding
			pounding = false
			_jump(BOUNCE_PAD_VELOCITY * (1.2 if super_bounce else 1.0), false)
			bounces += 1
			Sfx.play("boing", -2.0, 0.05)
			world.on_bounce_pad(col, super_bounce)
			return true
	return false


## Pressing Jump in mid-air: Glim takes flight, Zephyr jumps again, everyone else ground-pounds.
## (While flying or after the extra jump, a further press ground-pounds.)
func _air_action() -> void:
	if flying:
		flying = false
		_start_pound()
	elif can_fly and fly_meter > 0.3:
		_start_flight(true)
	elif skill == "double_jump" and air_jumps > 0:
		air_jumps -= 1
		air_jumps_used += 1
		_jump(jump_velocity * 0.95, false)
		Sfx.play("whoosh", -6.0, 0.0, 1.3)
		world.burst(global_position, Color(0.9, 0.95, 1.0), 8, 2.5)
		world.ring_effect(global_position, 1.2, Color(0.85, 0.95, 1.0), 0.25)
	elif air_time > 0.2:
		_start_pound()


## `tap`: started by a fresh press in mid-air, so releasing quickly counts as a ground pound.
func _start_flight(tap: bool) -> void:
	flying = true
	fly_tap = tap
	fly_hold_t = 0.0
	flights += 1
	Sfx.play("dash", -6.0, 0.0, 1.5)


## Flight: hold a cruising height a few metres above whatever is below, until the meter runs out.
func _fly(delta: float) -> void:
	fly_meter -= delta
	var ground: float = world.ground_height_at(global_position)
	var target_alt := ground + 3.2
	velocity.y = clampf((target_alt - global_position.y) * 3.0, -3.0, 5.0)
	if randi() % 4 == 0:
		world.burst(global_position + Vector3(0, 0.3, 0), Color(1.0, 0.9, 0.4), 2, 1.0)
	if fly_meter <= 0.0:
		flying = false


## Sting / eat: when ready, use it on the closest regular enemy in range. Bosses are immune.
func _special(delta: float) -> void:
	special_cd = maxf(special_cd - delta, 0.0)
	if sting_ring:
		# The ring shows the sting range, and only while the sting is ready.
		sting_ring.visible = special_cd <= 0.0
		if sting_ring.visible:
			sting_ring.rotation.y += delta * 1.5
			var g: float = world.ground_height_at(global_position)
			sting_ring.global_position = Vector3(global_position.x, g + 0.06, global_position.z)
	if special_cd > 0.0:
		return
	var reach := STING_RANGE if special == "sting" else (PECK_RANGE if special == "peck" else EAT_RANGE)
	var best = null
	var best_d := reach
	for e in world.get_enemies():
		if not is_instance_valid(e) or e.dead or e.emerge > 0.0 or (e.is_boss and special != "peck"):
			continue
		var off: Vector3 = e.global_position - global_position
		var d := Vector2(off.x, off.z).length()
		# Sting / peck range is measured across the ground (matching the ring), within flying height.
		if special != "eat" and absf(off.y) > 4.0:
			continue
		if d < best_d:
			best_d = d
			best = e
	if best == null:
		return
	special_cd = special_cd_max
	specials_used += 1
	if special == "sting":
		_sting(best)
	elif special == "peck":
		_peck(best)
	else:
		_eat(best)


## Buzzby turns to the enemy, cocks its abdomen, then lunges and whips it down and forward
## under its body to sting - the enemy is defeated outright at the moment of the strike.
func _sting(e) -> void:
	var to: Vector3 = e.center()
	var off := to - global_position
	off.y = 0.0
	if off.length() > 0.05:
		model.rotation.y = atan2(off.x, off.z)
	sting_lock = 0.6
	var lunge := clampf(off.length() - 0.9, 0.0, 1.6)
	var abd := body.get_node_or_null("Abdomen") as Node3D
	var tw := create_tween()
	# Wind-up: tail cocked up, a little hop.
	tw.set_parallel(true)
	if abd:
		tw.tween_property(abd, "rotation:x", 0.55, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "sting_lift", 0.25, 0.12)
	# Strike: lunge and swing the stinger forward under the body.
	tw.chain()
	if abd:
		tw.tween_property(abd, "rotation:x", -2.4, 0.08).set_ease(Tween.EASE_IN)
	tw.tween_property(body, "position:z", lunge, 0.08)
	tw.tween_property(self, "sting_lift", 0.42, 0.08)
	tw.chain().tween_callback(_sting_hit.bind(e, to))
	# Hold for a beat, then settle back.
	tw.chain().tween_interval(0.12)
	tw.chain()
	if abd:
		tw.tween_property(abd, "rotation:x", 0.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(body, "position:z", 0.0, 0.28)
	tw.tween_property(self, "sting_lift", 0.0, 0.28)
	Sfx.play("whoosh", -6.0, 0.0, 1.6)


## Plume rears its head back, then jabs down hard with its beak (leaning its whole body
## into it), hits on the first jab, and follows up with a quick second peck.
func _peck(e) -> void:
	var to: Vector3 = e.center()
	var off := to - global_position
	off.y = 0.0
	if off.length() > 0.05:
		model.rotation.y = atan2(off.x, off.z)
	sting_lock = 0.75
	var lunge := clampf(off.length() - 0.7, 0.0, 0.8)
	var head := body.get_node_or_null("Head") as Node3D
	var tw := create_tween()
	# Wind-up: head pulled back, body leaning back a touch.
	tw.set_parallel(true)
	if head:
		tw.tween_property(head, "rotation:x", -0.6, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "peck_tilt", -0.12, 0.12)
	# Jab: head snaps forward and down, body tips in and lunges.
	tw.chain()
	if head:
		tw.tween_property(head, "rotation:x", 1.1, 0.07).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "peck_tilt", 0.4, 0.07)
	tw.tween_property(body, "position:z", lunge, 0.07)
	tw.chain().tween_callback(_peck_hit.bind(e, to))
	# Quick recoil and a second, smaller peck.
	tw.chain()
	if head:
		tw.tween_property(head, "rotation:x", 0.3, 0.07)
	tw.tween_property(self, "peck_tilt", 0.2, 0.07)
	tw.chain()
	if head:
		tw.tween_property(head, "rotation:x", 0.9, 0.06).set_ease(Tween.EASE_IN)
	tw.chain()
	# Settle back upright.
	if head:
		tw.tween_property(head, "rotation:x", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "peck_tilt", 0.0, 0.22)
	tw.tween_property(body, "position:z", 0.0, 0.22)
	Sfx.play("whoosh", -8.0, 0.0, 2.0)


func _peck_hit(e, to: Vector3) -> void:
	if is_instance_valid(e) and not e.dead:
		to = e.center()
		e.take_damage(PECK_BOSS_DAMAGE if e.is_boss else e.hp + 1.0, true)
	world.burst(to, Color(1.0, 0.5, 0.3), 10, 3.5)
	world.show_damage(to + Vector3(0, 1.0, 0), 0.0, false, "PECK!")
	world.shake(0.08)
	Sfx.play("hit", -4.0, 0.0, 0.8)


func _sting_hit(e, to: Vector3) -> void:
	if is_instance_valid(e) and not e.dead:
		to = e.center()
		e.take_damage(e.hp + 1.0, true)
	world.burst(to, Color(1.0, 0.85, 0.2), 14, 4.0)
	world.ring_effect(to, 1.2, Color(1.0, 0.85, 0.2), 0.25)
	world.show_damage(to + Vector3(0, 0.8, 0), 0.0, true, "STING!")
	world.shake(0.12)
	Sfx.play("zap", -4.0, 0.0, 0.7)


## Lilypip's gobble: it turns to the enemy, opens wide and shoots out a bendy tongue with a
## sticky tip. The tip catches the enemy and reels it back in; the mouth snaps shut, the belly
## bulges - GULP! - and Lilypip heals a little.
## Enough pieces for a smooth tongue on a long reach; only as many as needed are shown.
const TONGUE_SEGMENTS := 60
const TONGUE_PINK := Color(1.0, 0.45, 0.58)


func _eat(e) -> void:
	var target: Vector3 = e.center()
	var center_off: Vector3 = target - e.global_position
	var flat := target - global_position
	flat.y = 0.0
	if flat.length() > 0.05:
		model.rotation.y = atan2(flat.x, flat.z)
	var dist := flat.length()
	# Longer reaches take a little longer, so the tongue is visible shooting out and reeling in.
	var out_t := 0.1 + dist * 0.012
	var back_t := 0.25 + dist * 0.015
	sting_lock = out_t + back_t + 0.3  # keep facing the catch
	e.catch_on_tongue()

	var mouth_node := body.get_node_or_null("Mouth") as Node3D
	var mouth_rest := mouth_node.scale if mouth_node else Vector3.ONE
	if mouth_node:
		var open := create_tween()
		open.tween_property(mouth_node, "scale", Vector3(mouth_rest.x * 1.15, 0.16, mouth_rest.z * 1.8), 0.06)

	var tongue := Node3D.new()
	world.add_child(tongue)
	var segs: Array[MeshInstance3D] = []
	for i in TONGUE_SEGMENTS:
		var r := lerpf(0.1, 0.075, float(i) / TONGUE_SEGMENTS)
		segs.append(CharacterModel.sphere(tongue, r, TONGUE_PINK, Vector3.ZERO, Vector3.ONE, 0.15))
	var tip := CharacterModel.sphere(tongue, 0.17, TONGUE_PINK.darkened(0.08), Vector3.ZERO, Vector3(1.0, 0.85, 1.0), 0.2)

	var shoot := func(p: float) -> void:
		var m := _mouth_point()
		_place_tongue(segs, tip, m, m.lerp(target, 1.0 - pow(1.0 - p, 2.0)))
	var reel := func(p: float) -> void:
		var m := _mouth_point()
		var t := target.lerp(m, p * p)
		_place_tongue(segs, tip, m, t)
		if is_instance_valid(e):
			e.global_position = t - center_off * (1.0 - p)
			e.model.scale = Vector3.ONE * lerpf(1.0, 0.25, p)
	var gulp := func() -> void:
		if is_instance_valid(e):
			e.queue_free()
		tongue.queue_free()
		_gulp_done(mouth_node, mouth_rest)

	var tw := tongue.create_tween()
	tw.tween_method(shoot, 0.0, 1.0, out_t)
	tw.tween_callback(func() -> void:
		Sfx.play("splat", -6.0, 0.0, 1.4)
		world.burst(target, Color(1.0, 0.6, 0.7), 6, 2.0))
	tw.tween_method(reel, 0.0, 1.0, back_t)
	tw.tween_callback(gulp)
	Sfx.play("whoosh", -6.0, 0.0, 1.8)


## Where the tongue leaves the body: Lilypip's mouth, nudged forward.
func _mouth_point() -> Vector3:
	var fwd := Vector3(sin(model.rotation.y), 0.0, cos(model.rotation.y))
	var mouth_node := body.get_node_or_null("Mouth") as Node3D
	if mouth_node:
		return mouth_node.global_position + fwd * 0.05
	return global_position + Vector3(0, 0.66, 0) + fwd * 0.45


## Lays the tongue segments along a gentle arc from the mouth to the tip.
func _place_tongue(segs: Array[MeshInstance3D], tip: MeshInstance3D, m: Vector3, t: Vector3) -> void:
	var length := m.distance_to(t)
	var ctrl := (m + t) * 0.5 + Vector3.UP * (0.1 + length * 0.07)
	# One piece every ~7 cm, so neighbouring pieces overlap into a smooth tongue.
	var n := clampi(int(length / 0.07), 0, segs.size())
	for i in segs.size():
		segs[i].visible = i < n
		if i < n:
			var u := float(i + 1) / float(n + 1)
			segs[i].global_position = m.lerp(ctrl, u).lerp(ctrl.lerp(t, u), u)
	tip.global_position = t


## Mouth snaps shut, the belly bulges, and Lilypip heals.
func _gulp_done(mouth_node: Node3D, mouth_rest: Vector3) -> void:
	if mouth_node and is_instance_valid(mouth_node):
		var close := create_tween()
		close.tween_property(mouth_node, "scale", mouth_rest, 0.08)
	var belly_node := body.get_node_or_null("Belly") as Node3D
	if belly_node:
		var rest := belly_node.scale
		var bulge := create_tween()
		bulge.tween_property(belly_node, "scale", rest * 1.3, 0.1).set_ease(Tween.EASE_OUT)
		bulge.tween_property(belly_node, "scale", rest, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	squash = -0.35
	heal(10.0)
	world.show_damage(global_position + Vector3(0, 1.8, 0), 0.0, true, "GULP!")
	Sfx.play("pop", -2.0, 0.0, 0.6)


func _start_pound() -> void:
	pounding = true
	pound_start_y = global_position.y
	jump_buffer = 0.0
	Sfx.play("dash", -6.0, 0.0, 0.7)


func _pound_impact() -> void:
	pounding = false
	pounds += 1
	var fall := maxf(pound_start_y - global_position.y, 0.0) + 1.0
	var radius := (2.2 + fall * 0.35) * pound_power
	var dmg := (stomp_damage * 1.2 + fall * 6.0) * pound_power
	world.pound_shockwave(global_position, radius, dmg)
	velocity.y = 4.0
	squash = -0.55
	if combo >= 2:
		world.combo_ended(combo)
	combo = 0


func _start_dash(dir: Vector3) -> void:
	dash_dir = dir.normalized() if dir.length() > 0.1 else facing
	power.dodge_available = invuln <= 0.0
	dashing = DASH_TIME
	dash_cd = dash_cooldown_max
	invuln = maxf(invuln, DASH_TIME + 0.12)
	dash_hits.clear()
	dashes += 1
	model.rotation.y = atan2(dash_dir.x, dash_dir.z)
	Sfx.play("dash", -4.0)


func _dash_hits() -> void:
	for e in world.get_enemies():
		if e.dead or e.emerge > 0.0:
			continue
		var id: int = e.get_instance_id()
		if dash_hits.has(id):
			continue
		var ep: Vector3 = e.global_position
		var reach: float = e.radius + dash_reach
		if Vector2(ep.x - global_position.x, ep.z - global_position.z).length() < reach:
			dash_hits[id] = true
			if dash_reach > 1.0:
				world.burst(ep + Vector3(0, 0.5, 0), Color(0.95, 0.45, 0.15), 4, 3.0)
			e.take_damage(10.0 + stomp_damage * 0.4, true)


func set_giant(on: bool) -> void:
	giant = on
	var tw := create_tween()
	tw.tween_property(model, "scale", Vector3.ONE * (1.7 if on else 1.0), 0.3).set_trans(Tween.TRANS_BACK)


## Shield power-up: a shimmering bubble that blocks every hit while it lasts.
func set_shield(on: bool) -> void:
	shielded = on
	if on and shield_bubble == null:
		shield_bubble = Node3D.new()
		add_child(shield_bubble)
		var mi := CharacterModel.sphere(shield_bubble, 1.0, Color(0.5, 0.85, 1.0), Vector3(0, 0.8, 0), Vector3(1.0, 1.1, 1.0), 0.8, 0.28)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif not on and shield_bubble != null:
		shield_bubble.queue_free()
		shield_bubble = null


func _giant_crush() -> void:
	for e in world.get_enemies():
		if e.dead or e.emerge > 0.0:
			continue
		var ep: Vector3 = e.global_position
		var reach: float = e.radius + 1.0
		if Vector2(ep.x - global_position.x, ep.z - global_position.z).length() < reach and e.can_hit("giant", 0.3):
			e.take_damage(stomp_damage * 1.2)


## `by` names the source, so the results screen can say what landed the final hit.
func hurt(amount: float, by := "", avoidable := false) -> void:
	if avoidable and dashing > 0.0 and not (is_dead or world.finished or giant or shielded) and power.perfect():
		dash_cd *= 0.5
		world.show_damage(global_position + Vector3.UP * 1.4, 0.0, true, "PERFECT!")
		Sfx.play("combo", -5.0)
	if is_dead or world.finished or invuln > 0.0 or giant or shielded:
		return
	if by != "":
		last_hit = by
	if thorns:
		amount *= 0.75
	if fragile:
		amount *= 1.5
	damage_taken += amount
	invuln = 0.7
	blink = 0.7
	world.shake(0.25)
	Sfx.play("hurt", -3.0)
	# A red number right at the guardian, so a hit can't be missed in a crowd.
	var tag = world.show_damage(global_position + Vector3(0.0, 2.3, 0.0), amount, false, "-%d %s" % [ceili(amount), short_cause(by)])
	if tag != null:
		tag.modulate = Color(1.0, 0.3, 0.3)
	if god_mode:
		return
	hp = maxf(hp - amount, 0.0)
	if hp <= 0.0 and revive_ready:
		_revive()
	hp_changed.emit()
	if hp <= 0.0:
		is_dead = true
		died.emit()


## The cause in a word or two for the number over the guardian: "Rot King's slam" -> "slam".
static func short_cause(by: String) -> String:
	return by.get_slice("'s ", 1) if by.contains("'s ") else by


## Gourdon's Second Bloom: instead of falling, come back once with half health and a blast.
func _revive() -> void:
	revive_ready = false
	revives += 1
	hp = max_hp * 0.5
	invuln = 2.5
	blink = 2.5
	world.pound_shockwave(global_position, 6.0, stomp_damage * 3.0)
	world.burst(global_position + Vector3(0, 0.6, 0), Color(0.5, 1.0, 0.4), 24, 6.0)
	world.message.emit("SECOND BLOOM!")
	Sfx.play("heart", -1.0, 0.0, 0.8)


func heal(amount: float) -> void:
	hp = minf(hp + amount, max_hp)
	hp_changed.emit()


# ---------------------------------------------------------------- animation

func _animate(delta: float, moving: bool) -> void:
	anim_t += delta * (11.0 if moving else 3.0)
	gait_t += delta
	# Walk blend: 1 while moving on the ground, easing in and out so steps don't snap.
	var target_walk := 1.0 if moving and is_on_floor() and dashing <= 0.0 else 0.0
	walk_blend = move_toward(walk_blend, target_walk, delta * 5.0)
	var g := HeroAnim.animate(body, String(data["id"]), gait_t, walk_blend, flying)
	var base := (0.25 + sin(anim_t * 0.4) * 0.08) if hover else 0.0
	body.position.y = base + g.x + sting_lift
	# Squash on landing, stretch on take-off, settling back to normal.
	squash = lerpf(squash, 0.0, minf(1.0, 10.0 * delta))
	body.scale = Vector3(1.0 - squash * 0.5, 1.0 + squash, 1.0 - squash * 0.5)
	# Lean forward when running or dashing; spin while ground-pounding.
	var lean := 0.0
	if dashing > 0.0:
		lean = 0.5
	elif moving:
		lean = 0.15
	lean_x = lerpf(lean_x, lean, minf(1.0, 10.0 * delta))
	body.rotation.x = lean_x + peck_tilt
	body.rotation.z = g.y
	if pounding:
		body.rotation.y += delta * 25.0
	else:
		body.rotation.y = lerp_angle(body.rotation.y, 0.0, minf(1.0, 12.0 * delta))


# ---------------------------------------------------------------- visibility aids

## A gold ring at the feet and a bobbing arrow overhead, drawn on top of everything.
## A dashed ring on the ground marking how close enemies must be to get stung (Buzzby)
## or pecked (Plume).
func _build_sting_ring(radius: float, col: Color) -> void:
	sting_ring = Node3D.new()
	sting_ring.top_level = true  # stays on the ground even while Buzzby flies
	add_child(sting_ring)
	var mat := CharacterModel.overlay_mat(col, 0.55)
	var dash := BoxMesh.new()
	dash.size = Vector3(0.08, 0.02, 0.32)
	var n := roundi(24.0 * radius / STING_RANGE)
	for i in n:
		var a := TAU * i / n
		var mi := MeshInstance3D.new()
		mi.mesh = dash
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(cos(a), 0.0, sin(a)) * radius
		mi.rotation.y = -a
		sting_ring.add_child(mi)


func _build_marker() -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = 0.58
	tm.outer_radius = 0.82
	tm.rings = 40
	tm.ring_segments = 6
	marker_ring = MeshInstance3D.new()
	marker_ring.mesh = tm
	marker_mat = CharacterModel.overlay_mat(FOOT_SAFE, 0.9)
	marker_ring.material_override = marker_mat
	marker_ring.scale = Vector3(1.0, 0.3, 1.0)
	marker_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker_ring.top_level = true
	add_child(marker_ring)
	# Attacks test the guardian's centre, so the ring points at it: four ticks and a dot.
	var tick := BoxMesh.new()
	tick.size = Vector3(0.3, 0.05, 0.09)
	var dot := CylinderMesh.new()
	dot.top_radius = 0.13
	dot.bottom_radius = 0.13
	dot.height = 0.05
	dot.radial_segments = 12
	for i in 5:
		var mi := MeshInstance3D.new()
		mi.mesh = dot if i == 4 else tick
		mi.material_override = marker_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i < 4:
			mi.rotation.y = TAU * i / 4.0
			mi.position = Vector3.RIGHT.rotated(Vector3.UP, mi.rotation.y) * 0.5
		marker_ring.add_child(mi)

	var cm := CylinderMesh.new()
	cm.top_radius = 0.22
	cm.bottom_radius = 0.0
	cm.height = 0.38
	cm.radial_segments = 4
	marker_arrow = MeshInstance3D.new()
	marker_arrow.mesh = cm
	marker_arrow.material_override = CharacterModel.overlay_mat(Color(1.0, 0.92, 0.35), 0.95)
	marker_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker_arrow)


## Dotted arc of the current jump plus a landing ring (gold when it will stomp an enemy).
func _build_jump_guide() -> void:
	guide = Node3D.new()
	guide.top_level = true
	add_child(guide)
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.07
	dot_mesh.height = 0.14
	dot_mesh.radial_segments = 8
	dot_mesh.rings = 4
	var dot_mat := CharacterModel.overlay_mat(Color(1, 1, 1), 0.85)
	# A dark rim drawn first keeps the white guide visible on snow and sand.
	var rim_mat := CharacterModel.overlay_mat(Color(0.08, 0.1, 0.16), 0.7)
	rim_mat.render_priority = 9
	for i in GUIDE_DOTS:
		var d := MeshInstance3D.new()
		d.mesh = dot_mesh
		d.material_override = dot_mat
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		guide.add_child(d)
		guide_dots.append(d)
		var rim := MeshInstance3D.new()
		rim.mesh = dot_mesh
		rim.material_override = rim_mat
		rim.scale = Vector3.ONE * 1.6
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.add_child(rim)
	# The landing spot is a cross, not a ring: rings and discs on the ground always mean danger.
	landing_ring = Node3D.new()
	landing_mat = CharacterModel.overlay_mat(Color(1, 1, 1), 0.85)
	guide.add_child(landing_ring)
	for arm in 2:
		for layer in 2:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.0, 0.04, 0.16) + (Vector3(0.14, 0.0, 0.12) if layer == 0 else Vector3.ZERO)
			bar.mesh = bm
			bar.material_override = rim_mat if layer == 0 else landing_mat
			bar.position.y = -0.01 if layer == 0 else 0.0
			bar.rotation.y = PI * 0.25 + arm * PI * 0.5
			bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			landing_ring.add_child(bar)
	guide.visible = false


func _update_aids(delta: float) -> void:
	var ground_y: float = world.ground_height_at(global_position)
	marker_ring.global_position = Vector3(global_position.x, ground_y + 0.04, global_position.z)
	marker_ring.rotate_y(delta * 1.5)
	var threatened: bool = world.in_danger(global_position)
	marker_mat.albedo_color = footprint_color(threatened, world.time_alive)
	marker_ring.scale = Vector3(1.0, 0.3, 1.0) * (1.15 if threatened else 1.0)
	marker_arrow.position = Vector3(0.0, 2.25 + sin(anim_t * 0.6) * 0.12, 0.0)
	marker_arrow.rotation.y += delta * 2.0

	if is_on_floor() or flying:
		guide.visible = false
		return
	var y0 := global_position.y
	var vel := Vector3(0.0, -POUND_SPEED, 0.0) if pounding else velocity
	var grav := 0.0 if pounding else GRAVITY
	var land_h := ground_y
	var t_land := maxf(0.0, _time_to_height(y0, vel.y, land_h, grav))
	var land := global_position + Vector3(vel.x, 0.0, vel.z) * t_land
	land_h = world.ground_height_at(land)
	t_land = _time_to_height(y0, vel.y, land_h, grav)
	if t_land < 0.0:
		land_h = 0.0
		t_land = maxf(0.0, _time_to_height(y0, vel.y, land_h, grav))
	land = global_position + Vector3(vel.x, 0.0, vel.z) * t_land
	var has_target := false
	var horizontal := Vector3(vel.x, 0, vel.z)
	for e in world.get_enemies():
		if e.dead:
			continue
		var ep: Vector3 = e.global_position
		var top: float = ep.y + e.top_height
		# Test the descending arc at the enemy's head, before we reach the floor.
		var hit_time := _time_to_height(y0, vel.y, top, grav)
		if hit_time < 0.0 or hit_time > t_land:
			continue
		var hit := global_position + horizontal * hit_time
		var reach: float = e.radius + 0.35
		if Vector2(hit.x - ep.x, hit.z - ep.z).length_squared() < reach * reach:
			land_h = top
			t_land = hit_time
			land = hit
			has_target = true
	guide.visible = true
	for i in GUIDE_DOTS:
		var t := t_land * float(i + 1) / float(GUIDE_DOTS + 1)
		var p := global_position + Vector3(vel.x * t, vel.y * t - 0.5 * grav * t * t, vel.z * t)
		guide_dots[i].global_position = p + Vector3(0, 0.5, 0)
	landing_ring.global_position = Vector3(land.x, land_h + 0.05, land.z)
	var gold := has_target or pounding
	landing_mat.albedo_color = Color(1.0, 0.8, 0.15, 0.95) if gold else Color(1, 1, 1, 0.85)
	# Red when the guardian would land inside an incoming attack.
	if world.in_danger(land):
		landing_mat.albedo_color = Color(1.0, 0.15, 0.2, 1.0)
	var s := 1.4 if gold else 1.0
	if pounding:
		s = 2.0
	landing_ring.scale = Vector3(s, 1.0, s)


## Gold normally; flashing red while the guardian's centre is inside a warned attack.
static func footprint_color(threatened: bool, t: float) -> Color:
	if not threatened:
		return Color(FOOT_SAFE, 0.9)
	return Color(FOOT_DANGER, 0.75 + 0.25 * absf(sin(t * 12.0)))


static func _time_to_height(y0: float, vy: float, h: float, grav: float) -> float:
	if grav <= 0.0:
		return (y0 - h) / maxf(-vy, 0.01)
	var disc := vy * vy + 2.0 * grav * (y0 - h)
	if disc < 0.0:
		return -1.0
	return (vy + sqrt(disc)) / grav
