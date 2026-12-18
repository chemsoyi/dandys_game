extends Node3D
## A spore bomb lobbed by a Spore Spitter. Flies in a real arc and marks its landing spot in red.

const G := 18.0

var world
var vel := Vector3.ZERO
var target := Vector3.ZERO
var damage := 10.0
var life := 4.0
var model: Node3D
var warn: MeshInstance3D
var warn_mat: StandardMaterial3D


var blast_radius := 1.4
var color := Color(0.65, 0.95, 0.2)


func launch(w, from: Vector3, to: Vector3, flight_time: float, dmg: float, radius: float = 1.4,
		col: Color = Color(0.65, 0.95, 0.2)) -> void:
	world = w
	target = to
	damage = dmg
	blast_radius = radius
	color = col
	global_position = from
	# Solve the ballistic arc so it lands on `to` after `flight_time` seconds.
	vel = (to - from) / flight_time
	vel.y = (to.y - from.y) / flight_time + 0.5 * G * flight_time
	model = Node3D.new()
	add_child(model)
	var size := 0.24 * blast_radius / 1.4
	CharacterModel.sphere(model, size, color, Vector3.ZERO, Vector3.ONE, 2.0)
	CharacterModel.sphere(model, size * 0.5, color.darkened(0.4), Vector3(size * 0.5, size * 0.5, 0.0))

	warn = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = blast_radius - 0.1
	cm.bottom_radius = blast_radius - 0.1
	cm.height = 0.04
	cm.radial_segments = 32
	warn.mesh = cm
	warn_mat = CharacterModel.mat(Color(1.0, 0.15, 0.1), 0.0, 0.1)
	warn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	warn.material_override = warn_mat
	warn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(warn)
	warn.global_position = target + Vector3(0, 0.05, 0)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		_cleanup()
		return
	vel.y -= G * delta
	global_position += vel * delta
	model.rotate_x(delta * 8.0)
	warn_mat.albedo_color.a = minf(warn_mat.albedo_color.a + delta * 0.5, 0.6)
	if vel.y < 0.0 and global_position.y <= target.y + 0.1:
		_explode()


func _explode() -> void:
	world.ring_effect(target, blast_radius + 0.2, color, 0.35)
	world.burst(target, color, 12, 3.5)
	Sfx.play("splat", -5.0, 0.1)
	var p = world.player
	if p != null and not p.is_dead:
		var d: Vector3 = p.global_position - target
		if Vector2(d.x, d.z).length() < blast_radius and absf(d.y) < 1.6:
			p.hurt(damage, "a thrown spore", true)
	_cleanup()


func _cleanup() -> void:
	if is_instance_valid(warn):
		warn.queue_free()
	queue_free()
