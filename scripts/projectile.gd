extends Node3D
## A spark or lily-pad disc fired by a weapon. Optionally homes in on enemies.

var world
var vel := Vector3.ZERO
var speed := 12.0
var damage := 10.0
var life := 1.5
var pierce := 1
var homing := false
var target = null
var hit_radius := 0.4
var spin := 0.0
var hit := {}
var model: Node3D
## Set to the guardian for maple keys: fly out, then return to it.
var boomerang = null
var age := 0.0
var returning := false
## Silk threads: seconds the enemy they hit is slowed for.
var slow := 0.0


func launch(w, from: Vector3, dir: Vector3, spd: float, dmg: float, lifetime: float, pierce_count: int,
		is_homing: bool, tgt, color: Color, size: float, style: String) -> void:
	world = w
	speed = spd
	damage = dmg
	life = lifetime
	pierce = pierce_count
	homing = is_homing
	target = tgt
	vel = dir.normalized() * speed
	hit_radius = size + 0.15
	global_position = from
	model = Node3D.new()
	add_child(model)
	if style == "needle":
		CharacterModel.cone(model, size * 0.5, size * 4.0, color, Vector3.ZERO, Vector3(PI / 2.0, 0, 0), 0.6)
		model.rotation.y = atan2(dir.x, dir.z)
	elif style == "disc":
		CharacterModel.cylinder(model, size, 0.08, color, Vector3.ZERO)
		CharacterModel.sphere(model, size * 0.3, Color(1.0, 0.65, 0.85), Vector3(0, 0.06, 0), Vector3.ONE, 0.5)
		spin = 14.0
	elif style == "leaf":
		# A maple key: a seed with two wings, spinning like a helicopter.
		CharacterModel.sphere(model, size * 0.3, color.darkened(0.3), Vector3.ZERO, Vector3(1.0, 0.7, 1.0))
		for side: float in [-1.0, 1.0]:
			CharacterModel.sphere(model, size * 0.5, color, Vector3(side * size * 0.55, 0, 0), Vector3(1.2, 0.12, 0.45), 0.4)
		spin = 18.0
	elif style == "silk":
		# A sticky glob of silk trailing a thin thread.
		CharacterModel.sphere(model, size, color, Vector3.ZERO, Vector3.ONE, 0.6)
		CharacterModel.cylinder(model, size * 0.15, size * 6.0, color, Vector3(0, 0, -size * 3.0), Vector3(PI / 2.0, 0, 0), 0.4)
		model.rotation.y = atan2(dir.x, dir.z)
	elif style == "feather":
		# A pointed feather: a flat vane along a quill.
		CharacterModel.sphere(model, size, color, Vector3.ZERO, Vector3(0.6, 0.12, 2.6), 0.2)
		CharacterModel.cylinder(model, size * 0.08, size * 5.0, Color(0.95, 0.9, 0.8), Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
		model.rotation.y = atan2(dir.x, dir.z)
	else:
		CharacterModel.sphere(model, size, color, Vector3.ZERO, Vector3.ONE, 3.0)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	if homing:
		if target == null or not is_instance_valid(target) or target.dead:
			target = world.nearest_enemy(global_position, 14.0)
		if target != null:
			var desired: Vector3 = (target.center() - global_position).normalized() * speed
			vel = vel.lerp(desired, minf(1.0, 7.0 * delta))
	if boomerang != null:
		age += delta
		if not is_instance_valid(boomerang):
			queue_free()
			return
		var home: Vector3 = boomerang.global_position + Vector3(0.0, 0.8, 0.0)
		if not returning and age > 0.55:
			returning = true
			hit.clear()
		if returning:
			vel = vel.lerp((home - global_position).normalized() * speed * 1.2, minf(1.0, 8.0 * delta))
			if global_position.distance_to(home) < 0.8:
				queue_free()
				return
		else:
			vel *= 1.0 - 1.2 * delta
	global_position += vel * delta
	model.rotate_y(spin * delta)
	for e in world.get_enemies():
		if e.dead:
			continue
		var id: int = e.get_instance_id()
		if hit.has(id):
			continue
		var ec: Vector3 = e.center()
		var reach: float = hit_radius + e.radius
		if global_position.distance_to(ec) < reach:
			hit[id] = true
			e.take_damage(damage)
			if slow > 0.0 and is_instance_valid(e) and not e.dead:
				e.slow_t = maxf(e.slow_t, slow)
			pierce -= 1
			if pierce <= 0:
				queue_free()
				return
