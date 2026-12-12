extends CharacterBody3D
## A Blight creature. Chases the guardian, hurts on touch, and can be stomped from above.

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
var knock := Vector3.ZERO
var pop := 0.0
var anim_t := 0.0
var hit_times := {}
var slam_timer := 4.0
var telegraphed := false
var summon_timer := 7.0


func setup(k: String, w, difficulty: float) -> void:
	kind = k
	world = w
	anim_t = randf() * 10.0
	match k:
		"slime":
			max_hp = 16.0 * difficulty
			speed = 2.6
			damage = 8.0
			radius = 0.55
			xp_value = 1
		"runner":
			max_hp = 9.0 * difficulty
			speed = 5.2
			damage = 7.0
			radius = 0.4
			xp_value = 1
		"brute":
			max_hp = 75.0 * difficulty
			speed = 1.9
			damage = 16.0
			radius = 0.8
			xp_value = 5
		"boss":
			max_hp = 3500.0
			speed = 2.3
			damage = 25.0
			radius = 1.8
			xp_value = 0
			is_boss = true
	if not is_boss:
		speed *= minf(1.0 + (difficulty - 1.0) * 0.25, 1.6)
		damage *= 1.0 + (difficulty - 1.0) * 0.3
	hp = max_hp
	center_y = radius * 0.5 if is_boss else radius
	top_height = center_y + radius
	add_to_group("enemies")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 2
	collision_mask = 2
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius
	cs.shape = sh
	cs.position.y = center_y
	add_child(cs)
	model = CharacterModel.build_enemy(k, radius)
	body = model.get_node("Body")
	add_child(model)


func center() -> Vector3:
	return global_position + Vector3(0.0, minf(center_y, 1.2), 0.0)


func _physics_process(delta: float) -> void:
	if dead:
		return
	var p = world.player
	var to: Vector3 = p.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var dir := Vector3.ZERO
	if dist > 0.01:
		dir = to / dist
	velocity = dir * speed + knock
	velocity.y = 0.0
	knock = knock.lerp(Vector3.ZERO, minf(1.0, 8.0 * delta))
	move_and_slide()
	global_position.y = 0.0
	if dir != Vector3.ZERO:
		model.rotation.y = atan2(dir.x, dir.z)

	# Touching the guardian hurts it, unless the guardian is above us (stomping).
	var player_y: float = p.global_position.y
	if dist < radius + 0.4 and player_y < global_position.y + top_height - 0.25:
		p.hurt(damage)

	anim_t += delta
	var squish := sin(anim_t * (10.0 if kind == "runner" else 6.0)) * 0.08
	pop = maxf(pop - delta * 5.0, 0.0)
	var grow := pop * 0.3
	body.scale = Vector3(1.0 - squish + grow, 1.0 + squish + grow, 1.0 - squish + grow)

	if is_boss:
		_boss_logic(delta, dist)


func _boss_logic(delta: float, dist: float) -> void:
	slam_timer -= delta
	if slam_timer <= 0.9 and not telegraphed:
		telegraphed = true
		world.warn_area(self, 7.0, 0.9)
	if slam_timer <= 0.0:
		slam_timer = 4.5
		telegraphed = false
		world.ring_effect(global_position, 7.0, Color(0.85, 0.2, 0.3), 0.5)
		world.shake(0.45)
		var p = world.player
		if dist < 7.0 and p.is_on_floor():
			p.hurt(damage)
	summon_timer -= delta
	if summon_timer <= 0.0:
		summon_timer = 8.0
		for i in 4:
			var a := TAU * i / 4.0
			world.spawn_enemy("slime", global_position + Vector3(cos(a), 0.0, sin(a)) * 3.0)


func take_damage(amount: float, stomp: bool = false) -> void:
	if dead:
		return
	hp -= amount
	pop = 1.0
	world.show_damage(global_position + Vector3(0.0, top_height + 0.3, 0.0), amount, stomp)
	if not is_boss:
		var away: Vector3 = global_position - world.player.global_position
		away.y = 0.0
		if away.length() > 0.01:
			knock = away.normalized() * (2.5 if kind == "brute" else 7.0)
	if hp <= 0.0:
		_die()


func _die() -> void:
	dead = true
	remove_from_group("enemies")
	world.on_enemy_killed(self)
	queue_free()


## Removes the enemy with a puff but no rewards (used when the boss falls).
func vanish() -> void:
	if dead:
		return
	dead = true
	remove_from_group("enemies")
	world.ring_effect(global_position, 1.2, Color(0.8, 0.7, 1.0), 0.3)
	queue_free()


## Per-source hit cooldown so orbiting weapons don't hit every frame.
func can_hit(key: String, cooldown: float) -> bool:
	var now: float = world.time_alive
	if hit_times.get(key, -999.0) + cooldown > now:
		return false
	hit_times[key] = now
	return true
