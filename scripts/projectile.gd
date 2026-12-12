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
	if style == "disc":
		CharacterModel.cylinder(model, size, 0.08, color, Vector3.ZERO)
		CharacterModel.sphere(model, size * 0.3, Color(1.0, 0.65, 0.85), Vector3(0, 0.06, 0), Vector3.ONE, 0.5)
		spin = 14.0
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
			pierce -= 1
			if pierce <= 0:
				queue_free()
				return
