extends Node3D
## A treasure chest dropped by elite Blight. Touch it to burst it open for crystals and a power-up.

var world
var opened := false
var t := 0.0
var model: Node3D
var lid: Node3D
var glow: Node3D


func setup(w) -> void:
	world = w
	add_to_group("chests")
	model = CharacterModel.build_chest()
	add_child(model)
	lid = model.get_node("Lid")
	glow = model.get_node("Glow")
	model.scale = Vector3.ONE * 0.1
	var tw := create_tween()
	tw.tween_property(model, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _physics_process(delta: float) -> void:
	t += delta
	if opened:
		lid.rotation.x = lerpf(lid.rotation.x, -1.9, minf(1.0, 10.0 * delta))
		return
	model.rotation.y += delta * 0.8
	model.position.y = absf(sin(t * 3.0)) * 0.15
	glow.scale = Vector3(1.4, 0.8, 1.2) * (1.0 + sin(t * 5.0) * 0.1)
	var p = world.player
	if p != null and not p.is_dead and global_position.distance_to(p.global_position) < 1.5:
		_open()


func _open() -> void:
	opened = true
	glow.visible = false
	world.open_chest(self)
	var tw := create_tween()
	tw.tween_interval(0.9)
	tw.tween_property(model, "scale", Vector3.ONE * 0.01, 0.3)
	tw.tween_callback(queue_free)
