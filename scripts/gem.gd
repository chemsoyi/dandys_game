extends Node3D
## A pickup dropped by defeated Blight: XP crystals (blue/pink) or a healing heart.
## Pops out in an arc and bounces before settling.

const G := 20.0

var world
var value := 1
var kind := "xp"
var t := 0.0
var pulled := false
var pull_t := 0.0
var vel := Vector3.ZERO
var grounded := false
var model: Node3D


func setup(w, v: int, k: String = "xp") -> void:
	world = w
	value = v
	kind = k
	add_to_group("gems")
	vel = Vector3(randf_range(-1.2, 1.2), randf_range(4.5, 6.5), randf_range(-1.2, 1.2))
	model = Node3D.new()
	add_child(model)
	if k == "heart":
		var c := Color(1.0, 0.3, 0.42)
		CharacterModel.sphere(model, 0.16, c, Vector3(-0.1, 0.05, 0), Vector3.ONE, 1.0)
		CharacterModel.sphere(model, 0.16, c, Vector3(0.1, 0.05, 0), Vector3.ONE, 1.0)
		CharacterModel.cone(model, 0.24, 0.3, c, Vector3(0, -0.12, 0), Vector3(PI, 0, 0), 1.0)
	else:
		var big := v >= 4
		var c := Color(1.0, 0.5, 0.85) if big else Color(0.4, 0.9, 1.0)
		var s := 0.3 if big else 0.2
		CharacterModel.box(model, Vector3(s, s, s), c, Vector3.ZERO, Vector3(PI / 4.0, 0.0, PI / 4.0), 1.5)


func _physics_process(delta: float) -> void:
	t += delta
	model.rotate_y(2.5 * delta)
	model.position.y = 0.35 + sin(t * 3.0) * 0.08
	var p = world.player
	if p == null or p.is_dead:
		return
	var ppos: Vector3 = p.global_position
	if pulled:
		pull_t += delta
		global_position = global_position.move_toward(ppos + Vector3(0, 0.4, 0), (6.0 + pull_t * 25.0) * delta)
	elif not grounded:
		vel.y -= G * delta
		position += vel * delta
		var floor_y: float = world.ground_height_at(position)
		if position.y <= floor_y and vel.y < 0.0:
			position.y = floor_y
			if vel.y < -3.0:
				vel = Vector3(vel.x * 0.5, -vel.y * 0.35, vel.z * 0.5)
			else:
				grounded = true
	var d := global_position.distance_to(ppos)
	var magnet: float = p.magnet_range
	if p.dashing > 0 and world.chosen.has("speed") and world.chosen.has("dash"):
		magnet = maxf(magnet, 9.0)
	if not pulled and (d < magnet or world.magnet_all):
		pulled = true
	if d < 0.9:
		world.collect(self)
		queue_free()
