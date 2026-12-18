extends Node3D
## A lingering area effect.
## Guardian-made: "cloud" (toxic, damages enemies) and "tornado" (moves, pulls and damages enemies).
## Hazards: "fire" and "lava" (burn the guardian), "quicksand" (slows the guardian).

var world
var kind := "cloud"
var radius := 2.0
var dps := 10.0
var life := 3.0
var infinite := false
var vel := Vector3.ZERO
var pull := 0.0
var tick := 0.0
var t := 0.0
var model: Node3D
var fading := false
const DECAY_TIME := 1.0


func setup(w, k: String, r: float, damage_per_second: float, lifetime: float, velocity: Vector3 = Vector3.ZERO) -> void:
	world = w
	kind = k
	radius = r
	dps = damage_per_second
	life = lifetime
	infinite = lifetime <= 0.0
	vel = velocity
	model = Node3D.new()
	add_child(model)
	match k:
		"cloud":
			# Few, large translucent puffs: overlapping transparency is expensive to draw.
			add_to_group("clouds")
			for i in 3:
				var a := TAU * i / 3.0
				var off := Vector3(cos(a), 0.0, sin(a)) * r * 0.4
				CharacterModel.sphere(model, r * 0.6, Color(0.55, 0.9, 0.3), off + Vector3(0, 0.4, 0), Vector3(1.0, 0.5, 1.0), 0.6, 0.38)
			CharacterModel.sphere(model, r * 0.55, Color(0.7, 1.0, 0.4), Vector3(0, 0.65, 0), Vector3(1.0, 0.6, 1.0), 0.8, 0.32)
		"tornado":
			pull = 7.0
			for i in 5:
				var s := 0.4 + i * 0.22
				var ring := CharacterModel.torus(model, r * s, Color(0.85, 0.95, 1.0), Vector3(0, 0.3 + i * 0.45, 0), 0.6, 0.55)
				ring.name = "Ring%d" % i
		"fire":
			# Lingering ground fire: a charred crust edge and flickering tongues, unlike the
			# flat red discs that warn of an attack about to land.
			CharacterModel.torus(model, r, Color(0.16, 0.06, 0.03), Vector3(0, 0.03, 0), 0.0, 0.9)
			CharacterModel.sphere(model, r, Color(1.0, 0.45, 0.1), Vector3(0, 0.02, 0), Vector3(1.0, 0.05, 1.0), 2.5, 0.8)
			for i in 3:
				CharacterModel.cone(model, r * 0.3, r * 0.8, Color(1.0, 0.7, 0.2), Vector3(randf_range(-0.4, 0.4) * r, r * 0.3, randf_range(-0.4, 0.4) * r), Vector3.ZERO, 3.0)
		"lava":
			CharacterModel.cylinder(model, r * 1.08, 0.08, Color(0.12, 0.08, 0.08), Vector3(0, 0.02, 0))
			CharacterModel.cylinder(model, r, 0.1, Color(1.0, 0.4, 0.08), Vector3(0, 0.04, 0), Vector3.ZERO, 2.5)
			for i in 4:
				CharacterModel.sphere(model, 0.15, Color(1.0, 0.75, 0.2), Vector3(randf_range(-0.5, 0.5) * r, 0.1, randf_range(-0.5, 0.5) * r), Vector3.ONE, 3.0)
		"quicksand":
			CharacterModel.cylinder(model, r, 0.06, Color(0.7, 0.55, 0.35), Vector3(0, 0.02, 0))
			for i in 3:
				CharacterModel.torus(model, r * (0.3 + i * 0.25), Color(0.55, 0.42, 0.25), Vector3(0, 0.06, 0), 0.0, 1.0)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _physics_process(delta: float) -> void:
	t += delta
	if not infinite:
		life -= delta
		if life <= 0.0 and not fading:
			fading = true
			var tw := create_tween()
			tw.tween_property(model, "scale", Vector3.ONE * 0.05, 0.3)
			tw.tween_callback(queue_free)
	if fading:
		return
	if vel != Vector3.ZERO:
		position += vel * delta
		var flat := Vector2(position.x, position.z)
		if flat.length() > world.ARENA_RADIUS:
			vel = -vel
	_animate(delta)
	tick -= delta
	match kind:
		"cloud", "tornado":
			_hurt_enemies(delta)
		"fire", "lava":
			_burn_player()
		"quicksand":
			_slow_player()


func _animate(delta: float) -> void:
	match kind:
		"cloud":
			model.rotate_y(delta * 0.4)
			model.scale = Vector3.ONE * (1.0 + sin(t * 2.0) * 0.05)
		"tornado":
			for i in 5:
				var ring := model.get_node_or_null("Ring%d" % i) as Node3D
				if ring:
					ring.rotate_y(delta * (6.0 + i))
					ring.position.x = sin(t * 5.0 + i) * 0.12 * i
		"fire":
			model.scale = Vector3.ONE * (1.0 + sin(t * 12.0) * 0.08) * decay_scale(life)
		"quicksand":
			model.rotate_y(delta * 0.6)


## Fire visibly dies down over its last second, so it is clear when the ground is safe again.
static func decay_scale(left: float) -> float:
	return clampf(0.35 + 0.65 * left / DECAY_TIME, 0.35, 1.0)


func _hurt_enemies(_delta: float) -> void:
	var do_tick := tick <= 0.0
	if do_tick:
		tick = 0.4
	for e in world.get_enemies():
		if not is_instance_valid(e) or e.dead or e.emerge > 0.0:
			continue
		var ep: Vector3 = e.global_position
		var off := Vector2(global_position.x - ep.x, global_position.z - ep.z)
		var reach: float = radius + e.radius
		if off.length() > reach:
			continue
		if do_tick:
			e.take_damage(dps * 0.4)
		if pull > 0.0 and not e.is_boss and off.length() > 0.3:
			e.knock = Vector3(off.x, 0.0, off.y).normalized() * pull


func _player_inside() -> bool:
	var p = world.player
	if p == null or p.is_dead:
		return false
	var pp: Vector3 = p.global_position
	# Dying fire burns only as far as it is still drawn.
	var reach := radius * (decay_scale(life) if kind == "fire" and not infinite else 1.0)
	if Vector2(pp.x - global_position.x, pp.z - global_position.z).length() > reach:
		return false
	return pp.y < global_position.y + 0.4


func _burn_player() -> void:
	if tick > 0.0 or not _player_inside():
		return
	tick = 0.5
	world.player.hurt(dps * 0.5 * world.enemy_dmg_mult, "burning " + kind)


func _slow_player() -> void:
	if _player_inside():
		world.player.slow_factor = 0.5
