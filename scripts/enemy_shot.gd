extends Node3D
## A spore bomb lobbed by a Spore Spitter (or a Frost Golem's ice boulder). Flies in a real arc.
## Thrown things have their own marker vocabulary, so they never look like a boss slam:
## a dashed ring in the shot's colour where it lands, a reticle that closes in on that ring as
## it falls, a dark shadow under the shot while it flies, an ink outline and a short trail.

const G := 18.0
const DASHES := 10
const TRAIL_GAP := 0.05

var world
var vel := Vector3.ZERO
var target := Vector3.ZERO
var damage := 10.0
var life := 4.0
var flight := 1.0
var flown := 0.0
var model: Node3D
var warn: Node3D
var reticle: Node3D
var shadow: MeshInstance3D
var trail_t := 0.0
var blast_radius := 1.4
var color := Color(0.65, 0.95, 0.2)
## Named in the damage message ("-12 a thrown spore").
var source := "a thrown spore"


func launch(w, from: Vector3, to: Vector3, flight_time: float, dmg: float, radius: float = 1.4,
		col: Color = Color(0.65, 0.95, 0.2)) -> void:
	world = w
	target = to
	damage = dmg
	blast_radius = radius
	color = col
	flight = flight_time
	global_position = from
	# Solve the ballistic arc so it lands on `to` after `flight_time` seconds.
	vel = (to - from) / flight_time
	vel.y = (to.y - from.y) / flight_time + 0.5 * G * flight_time
	model = Node3D.new()
	add_child(model)
	var size := 0.3 * blast_radius / 1.4
	var ink := CharacterModel.overlay_mat(Color(0.08, 0.05, 0.1), 0.95)
	ink.no_depth_test = false
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	var rim := CharacterModel.sphere(model, size * 1.25, Color.BLACK, Vector3.ZERO)
	rim.material_override = ink
	CharacterModel.sphere(model, size, color, Vector3.ZERO, Vector3.ONE, 2.0)
	CharacterModel.sphere(model, size * 0.5, color.darkened(0.4), Vector3(size * 0.5, size * 0.5, 0.0))
	_build_marker()
	# Lets the guardian's footprint turn red while it stands where this will land.
	world.dangers.append([target, Vector2(blast_radius, blast_radius), 0.0, world.time_alive + flight_time + 0.05, blast_radius])


## The landing marker: dashed ring with a dark backing, a closing reticle, and a flight shadow.
func _build_marker() -> void:
	warn = Node3D.new()
	world.add_child(warn)
	warn.global_position = target + Vector3(0, 0.06, 0)
	var dark := CharacterModel.overlay_mat(Color(0.06, 0.05, 0.08), 0.75)
	dark.render_priority = 9
	var bright := CharacterModel.overlay_mat(color.lightened(0.25), 0.95)
	bright.render_priority = 11
	var dash := BoxMesh.new()
	dash.size = Vector3(blast_radius * TAU / DASHES * 0.55, 0.04, 0.16)
	var back := BoxMesh.new()
	back.size = dash.size + Vector3(0.12, 0.0, 0.12)
	for i in DASHES:
		var a := TAU * i / DASHES
		for layer: Array in [[back, dark, -0.01], [dash, bright, 0.0]]:
			var mi := MeshInstance3D.new()
			mi.mesh = layer[0]
			mi.material_override = layer[1]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3(cos(a), 0.0, sin(a)) * blast_radius + Vector3(0, float(layer[2]), 0)
			mi.rotation.y = -a + PI * 0.5
			warn.add_child(mi)
	reticle = Node3D.new()
	warn.add_child(reticle)
	var tick := BoxMesh.new()
	tick.size = Vector3(0.5, 0.04, 0.12)
	for i in 4:
		var mi := MeshInstance3D.new()
		mi.mesh = tick
		mi.material_override = bright
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation.y = TAU * i / 4.0 + PI * 0.25
		mi.position = Vector3.RIGHT.rotated(Vector3.UP, mi.rotation.y) * blast_radius
		reticle.add_child(mi)
	reticle.scale = Vector3.ONE * 2.2
	shadow = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.35 * blast_radius / 1.4
	disc.bottom_radius = disc.top_radius
	disc.height = 0.03
	disc.radial_segments = 16
	shadow.mesh = disc
	shadow.material_override = dark
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(shadow)


## How large the closing reticle is when `left` of `total` flight time remains (1 = on the ring).
static func reticle_scale(left: float, total: float) -> float:
	return 1.0 + 1.2 * clampf(left / maxf(total, 0.01), 0.0, 1.0)


func _physics_process(delta: float) -> void:
	life -= delta
	flown += delta
	if life <= 0.0:
		_cleanup()
		return
	vel.y -= G * delta
	global_position += vel * delta
	model.rotate_x(delta * 8.0)
	reticle.scale = Vector3.ONE * reticle_scale(flight - flown, flight)
	reticle.rotate_y(delta * 2.5)
	var ground: float = world.ground_height_at(global_position)
	shadow.global_position = Vector3(global_position.x, ground + 0.05, global_position.z)
	trail_t -= delta
	if trail_t <= 0.0:
		trail_t = TRAIL_GAP
		_trail_puff()
	if vel.y < 0.0 and global_position.y <= target.y + 0.1:
		_explode()


## One small sphere shared by every trail puff; each puff sizes it with its scale.
static var _puff_mesh: SphereMesh


func _trail_puff() -> void:
	var puff := MeshInstance3D.new()
	if _puff_mesh == null:
		_puff_mesh = SphereMesh.new()
		_puff_mesh.radius = 1.0
		_puff_mesh.height = 2.0
		_puff_mesh.radial_segments = 6
		_puff_mesh.rings = 3
	puff.mesh = _puff_mesh
	var size := 0.12 * blast_radius / 1.4
	puff.scale = Vector3.ONE * size
	var m := CharacterModel.mat(color, 1.2, 0.7)
	puff.material_override = m
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(puff)
	puff.global_position = global_position
	var tw := puff.create_tween().set_parallel(true)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.3)
	tw.tween_property(puff, "scale", Vector3.ONE * size * 0.3, 0.3)
	tw.chain().tween_callback(puff.queue_free)


func _explode() -> void:
	world.ring_effect(target, blast_radius + 0.2, color, 0.35)
	world.burst(target, color, 12, 3.5)
	Sfx.play("splat", -5.0, 0.1)
	var p = world.player
	if p != null and not p.is_dead:
		var d: Vector3 = p.global_position - target
		if Vector2(d.x, d.z).length() < blast_radius and absf(d.y) < 1.6:
			p.hurt(damage, source, true)
	_cleanup()


func _cleanup() -> void:
	for n in [warn, shadow]:
		if is_instance_valid(n):
			n.queue_free()
	queue_free()
