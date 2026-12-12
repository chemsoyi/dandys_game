extends CharacterBody3D
## The guardian the player controls: move, jump, and stomp the Blight.

signal died
signal hp_changed

const GRAVITY := 26.0

var data: Dictionary
var world
var max_hp := 100.0
var hp := 100.0
var speed := 7.0
var jump_velocity := 10.5
var stomp_damage := 25.0
var magnet_range := 3.0
var invuln := 0.0
var is_dead := false
var facing := Vector3(0, 0, 1)
var model: Node3D
var body: Node3D
var hover := false
var anim_t := 0.0

# Used by the automated test mode.
var use_ai := false
var ai_input := Vector2.ZERO
var ai_jump := false
var god_mode := false
var damage_taken := 0.0
var stomps := 0


func setup(d: Dictionary, w) -> void:
	data = d
	world = w
	max_hp = d["max_hp"]
	hp = max_hp
	speed = d["speed"]
	jump_velocity = d["jump"]
	stomp_damage = d["stomp"]
	hover = d["id"] == "glim"
	collision_layer = 1
	collision_mask = 4 | 2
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


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	var input := ai_input if use_ai else Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := Vector3(input.x, 0.0, input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	var want_jump := ai_jump if use_ai else Input.is_action_just_pressed("jump")
	ai_jump = false
	if want_jump and is_on_floor():
		velocity.y = jump_velocity
	var was_falling := velocity.y < -0.5
	move_and_slide()
	if was_falling:
		_check_stomp()

	var flat := Vector2(global_position.x, global_position.z)
	var limit: float = world.ARENA_RADIUS
	if flat.length() > limit:
		flat = flat.normalized() * limit
		global_position.x = flat.x
		global_position.z = flat.y
	if global_position.y < -6.0:
		global_position = Vector3(0, 1, 0)

	var moving := dir.length() > 0.1
	if moving:
		facing = dir.normalized()
		model.rotation.y = lerp_angle(model.rotation.y, atan2(dir.x, dir.z), minf(1.0, 14.0 * delta))

	invuln = maxf(invuln - delta, 0.0)
	model.visible = invuln <= 0.0 or int(invuln * 20.0) % 2 == 0
	_animate(delta, moving)


func _animate(delta: float, moving: bool) -> void:
	anim_t += delta * (11.0 if moving else 3.0)
	var hop := absf(sin(anim_t)) * (0.12 if moving and is_on_floor() else 0.03)
	var base := (0.25 + sin(anim_t * 0.4) * 0.08) if hover else 0.0
	body.position.y = base + hop
	if hover:
		var flap := sin(anim_t * 6.0) * 0.5
		var wl := body.get_node_or_null("WingL") as Node3D
		var wr := body.get_node_or_null("WingR") as Node3D
		if wl:
			wl.rotation.z = flap
		if wr:
			wr.rotation.z = -flap


func _check_stomp() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var col = c.get_collider()
		if col != null and col.is_in_group("enemies") and c.get_normal().y > 0.55:
			col.take_damage(stomp_damage, true)
			stomps += 1
			velocity.y = jump_velocity * 0.9
			invuln = maxf(invuln, 0.15)
			world.on_stomp(global_position)
			return


func hurt(amount: float) -> void:
	if is_dead or invuln > 0.0:
		return
	damage_taken += amount
	invuln = 0.7
	world.shake(0.25)
	if god_mode:
		return
	hp = maxf(hp - amount, 0.0)
	hp_changed.emit()
	if hp <= 0.0:
		is_dead = true
		died.emit()


func heal(amount: float) -> void:
	hp = minf(hp + amount, max_hp)
	hp_changed.emit()
