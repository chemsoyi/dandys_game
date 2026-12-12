extends Node3D
## A pickup dropped by defeated Blight: XP crystals (blue/pink) or a healing heart.

var world
var value := 1
var kind := "xp"
var t := 0.0
var pulled := false
var pull_t := 0.0
var model: Node3D


func setup(w, v: int, k: String = "xp") -> void:
	world = w
	value = v
	kind = k
	add_to_group("gems")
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
	model.position.y = 0.45 + sin(t * 3.0) * 0.1
	var p = world.player
	if p == null or p.is_dead:
		return
	var ppos: Vector3 = p.global_position
	var d := global_position.distance_to(ppos)
	var magnet: float = p.magnet_range
	if not pulled and d < magnet:
		pulled = true
	if pulled:
		pull_t += delta
		global_position = global_position.move_toward(ppos, (6.0 + pull_t * 25.0) * delta)
	if d < 0.8:
		world.collect(self)
		queue_free()
