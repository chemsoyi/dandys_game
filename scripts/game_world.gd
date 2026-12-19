extends Node3D
## One run of the game: the arena, the guardian, Blight waves, XP, upgrades, power-ups and the boss.

signal hud_changed
signal level_up(options: Array)
signal game_over(victory: bool)
signal message(text: String)
signal combo(count: int)

const PlayerScript := preload("res://scripts/player.gd")
const ArenaLayout := preload("res://scripts/arena_layout.gd")
const EnemyScript := preload("res://scripts/enemy.gd")
const WeaponScript := preload("res://scripts/weapon.gd")
const GemScript := preload("res://scripts/gem.gd")
const ChestScript := preload("res://scripts/chest.gd")
const MapEvents := preload("res://scripts/map_events.gd")
const GroundDetail := preload("res://scripts/ground_detail.gd")

const ARENA_RADIUS := 24.0
const MAX_ENEMIES := 170
const MAX_GEMS := 250
## Camera sits behind and above the guardian; the player can rotate it in 45-degree steps.
const CAM_OFFSET := Vector3(0.0, 7.2, 9.6)
const SWARM_TIMES := [40.0, 80.0, 120.0, 160.0]
const SWARM_WARNING := 2.5
const POWERUP_TIME := 10.0
const POWERUPS := ["frenzy", "magnet", "giant", "swift", "shield", "lucky"]
## Chests are a gamble: usually a power-up, but sometimes a curse.
const DEBUFFS := ["sluggish", "jammed", "fragile", "tired", "heavy", "swarmed"]
const DEBUFF_CHANCE := 0.4
const DEBUFF_TIME := 8.0

var char_data: Dictionary
var player
var weapon
var camera: Camera3D
var boss = null
var boss_spawned := false
## This run's boss schedule: [{kind, time, power, spawned}].
var boss_schedule: Array = []
var bosses_defeated := 0
var mode := "Survival"
var map_index := 0
var map_data: Dictionary
var theme_id := "garden"
var difficulty_id := "medium"
var enemy_hp_mult := 1.0
var enemy_dmg_mult := 1.0
var boss_hp_mult := 1.0
var spawn_mult := 1.0
var meteor_timer := 8.0
var meteors := 0
var finished := false
var time_alive := 0.0
var kills := 0
var level := 1
var xp := 0
var xp_next := 6
var pending_levels := 0
var awaiting_choice := false
## Blessing ids on the last level-up screen.
var last_offer: Array = []
var reroll_used := false
## How many times each blessing was picked this run.
var chosen := {}
var spawn_timer := 1.0
var shake_amt := 0.0
var hit_groups: Array[Dictionary] = []
var spare_labels: Array[Label3D] = []
var cam_focus := Vector3.ZERO
var cam_yaw := 0.0
var cam_yaw_target := 0.0
var cam_zoom := 1.0
var cam_land := Vector3.ZERO
var cam_land_on := false
var enemies_cache: Array = []
var rng := RandomNumberGenerator.new()
var boss_hp_override := 0.0
var hearts_collected := 0
var next_swarm := 0
var swarm_at := -1.0
var swarm_angle := 0.0
var swarm_size := 0
## Pillars and mushrooms: [{pos, r, h, bounce}] used for spawning and ground height.
var obstacles: Array = []
var powerup := ""
var powerup_time := 0.0
var magnet_all := false
var chests_opened := 0
var powerups_used := 0
var gem_chain := 0
var gem_chain_time := 0.0
var hitstop_ready_at := 0.0
## Crowd steering: grid cell size, the room kept between Blight, and how many may press in at once.
const CROWD_CELL := 2.0
const CROWD_GAP := 0.35
const CLOSE_RADIUS := 2.4
const CLOSE_LIMIT := 8
const HOLD_START := 2.5
const HOLD_STEP := 1.15
## Scenery this close to the camera-to-guardian line fades (a wide band, not a thin ray).
const VIEW_MARGIN := 1.6
## How wide a windmill or landmark counts when it may block the view.
const PROP_RADIUS := 3.5
var crowd_grid := {}
var close_count := 0
var pollen: GPUParticles3D
var flowers: MultiMesh
var soil: StandardMaterial3D
const BLOOM_STEP := 15
var _burst_mats := {}
var _burst_meshes := {}


const ZoneScript := preload("res://scripts/zone.gd")


func start(data: Dictionary, level_idx: int = 0, difficulty: String = "medium") -> void:
	char_data = data
	map_index = clampi(level_idx, 0, GameData.LEVELS.size() - 1)
	map_data = GameData.LEVELS[map_index]
	theme_id = String(map_data["theme"])
	difficulty_id = difficulty if GameData.DIFFICULTIES.has(difficulty) else "medium"
	var diff: Dictionary = GameData.DIFFICULTIES[difficulty_id]
	var map_scale: float = map_data["scale"]
	enemy_hp_mult = float(diff["enemy_hp"]) * map_scale
	enemy_dmg_mult = float(diff["enemy_dmg"]) * (1.0 + (map_scale - 1.0) * 0.5)
	boss_hp_mult = float(diff["boss_hp"])
	spawn_mult = float(diff["spawn"])
	for b in map_data["bosses"]:
		var entry: Dictionary = (b as Dictionary).duplicate()
		entry["spawned"] = false
		boss_schedule.append(entry)
	if mode != "Survival":
		boss_schedule = [GameData.challenger(0, 8.0 if mode == "Boss Rush" else 60.0, map_index)]
	rng.randomize()
	Scenery.add_sky_and_sun(self, theme_id)
	soil = Scenery.add_island(self, ARENA_RADIUS, rng, theme_id)
	soil.albedo_color = Scenery.ground_tint(0)
	flowers = Scenery.flower_bed(self)
	GroundDetail.add(self, theme_id, ARENA_RADIUS)
	ArenaLayout.add_landmark(self, theme_id, Scenery.theme(theme_id))
	_build_arena()

	player = PlayerScript.new()
	player.setup(data, self)
	player.max_hp *= float(diff["player_hp"])
	player.hp = player.max_hp
	player.ice = map_data["hazard"] == "ice"
	player.position = Vector3(0.0, 0.6, 0.0)
	add_child(player)
	_build_hazards()
	events = MapEvents.new()
	add_child(events)
	events.setup(self, theme_id)
	player.died.connect(_on_player_died)
	player.hp_changed.connect(func() -> void: hud_changed.emit())

	weapon = WeaponScript.new()
	weapon.setup(String(data["weapon"]), player, self)
	add_child(weapon)

	camera = Camera3D.new()
	camera.fov = 50.0
	# Depth of field: distant parts of the island blur slightly, like looking at a real diorama.
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = RenderingServer.get_current_rendering_method() == "forward_plus"
	attrs.dof_blur_far_distance = 20.0
	attrs.dof_blur_far_transition = 14.0
	attrs.dof_blur_amount = 0.06
	camera.attributes = attrs
	add_child(camera)
	camera.current = true
	camera.global_position = CAM_OFFSET
	camera.look_at(Vector3(0.0, 0.8, 0.0))
	_add_pollen()
	message.emit("%s - %s" % [map_data["name"], GameData.DIFFICULTIES[difficulty_id]["name"]])
	var opening: Array = MapEvents.opening(theme_id)
	for i in opening.size():
		var a := TAU * i / opening.size() + rng.randf_range(-0.3, 0.3)
		spawn_enemy(opening[i], Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(8.0, 11.0))


# ---------------------------------------------------------------- arena

## Climbable pillars and bounce mushrooms give the arena real height.
func _build_arena() -> void:
	var th := Scenery.theme(theme_id)
	# Most maps have their own fixed arrangement; Sunny Garden scatters at random.
	var plan := ArenaLayout.plan(theme_id)
	for i in (plan.size() if not plan.is_empty() else int(map_data["pillars"])):
		var terrace := i % 2 == 0
		var r := rng.randf_range(1.1, 1.7)
		var h := rng.randf_range(1.2, 2.2)
		var spot := Vector3.INF
		if plan.is_empty():
			spot = _free_spot(3.0 if terrace else 1.8, 6.0, ARENA_RADIUS - 4.0)
		else:
			var step: Dictionary = plan[i]
			spot = step["pos"]
			r = step["r"]
			h = step["h"]
			terrace = step["terrace"]
		if spot == Vector3.INF:
			continue
		var outer := r + (1.3 if terrace else 0.0)
		var body := _static_obstacle(spot, outer, h * 0.4 if terrace else h)
		var summit: StaticBody3D = body
		var obstacle := {"pos": spot, "r": outer, "top_r": r, "h": h, "bounce": false, "body": body, "fade": 0.0}
		if terrace:
			CharacterModel.cylinder(body, outer, h * 0.4 - 0.08, th["pillar"], Vector3.UP * (h * 0.2 - 0.04))
			CharacterModel.cylinder(body, outer, 0.08, th["ground_light"], Vector3.UP * (h * 0.4 - 0.04))
			summit = AnimatableBody3D.new()
			_obstacle_shape(summit, r, h)
			body.add_child(summit)
			obstacle["lift"] = summit
			obstacle["phase"] = float(i)
			for petal in 6:
				var axis := Vector3.RIGHT.rotated(Vector3.UP, petal * TAU / 6)
				var spot_on_cap := axis * r * 0.55 + Vector3.UP * (h + 0.06)
				CharacterModel.sphere(summit, r * 0.17, Color("ffed85"), spot_on_cap, Vector3(1, 0.3, 1), 0.6)
		CharacterModel.build_pillar(summit, r, h, rng, th["pillar"], th["pillar_top"], theme_id)
		GroundDetail.footing(body, outer, h * 0.4 if terrace else h, theme_id, th["pillar_top"])
		if terrace:
			GroundDetail.footing(summit, r, h, theme_id, th["pillar_top"])
		obstacles.append(obstacle)
	for i in int(map_data["mushrooms"]):
		var spot := _free_spot(1.3, 5.0, ARENA_RADIUS - 3.0)
		if spot == Vector3.INF:
			continue
		var body := _static_obstacle(spot, 1.15, 0.9)
		body.set_meta("bounce", true)
		body.set_meta("cap", CharacterModel.build_bounce_mushroom(body))
		obstacles.append({"pos": spot, "r": 1.15, "h": 0.9, "bounce": true, "body": body, "fade": 0.0})


## Map hazards: lava pools, quicksand pits (meteors are timed, see _meteors).
func _build_hazards() -> void:
	var hazard: String = map_data["hazard"]
	var kind := ""
	var count := 0
	if hazard == "volcano":
		kind = "lava"
		count = 4
	elif hazard == "quicksand":
		kind = "quicksand"
		count = 4
	var planned := ArenaLayout.pools(theme_id)
	for i in count:
		var spot: Vector3 = planned[i] if i < planned.size() else _free_spot(2.4, 6.0, ARENA_RADIUS - 3.0)
		if spot == Vector3.INF:
			continue
		var z = ZoneScript.new()
		add_child(z)
		z.global_position = spot
		var r := rng.randf_range(1.8, 2.6)
		z.setup(self, kind, r, 16.0, 0.0)
		# Remember the area so nothing else is placed on top of it.
		obstacles_free_zones.append({"pos": spot, "r": r})


var obstacles_free_zones: Array = []


func _static_obstacle(pos: Vector3, r: float, h: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	_obstacle_shape(body, r, h)
	add_child(body)
	return body


func _obstacle_shape(body: StaticBody3D, r: float, h: float) -> void:
	body.collision_layer = 8
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = h
	cs.shape = shape
	cs.position.y = h * 0.5
	body.add_child(cs)


func _move_lifts() -> void:
	for o in obstacles:
		if o.has("lift"):
			# Keep the moving column embedded in its fixed landing at both extremes.
			o["lift"].position.y = float(o["h"]) * 0.35 * sin(time_alive * 1.6 + float(o["phase"]))


func _free_spot(r: float, min_d: float, max_d: float) -> Vector3:
	for attempt in 30:
		var a := rng.randf() * TAU
		var d := rng.randf_range(min_d, max_d)
		var p := Vector3(cos(a) * d, 0.0, sin(a) * d)
		var ok := true
		for o in obstacles + obstacles_free_zones:
			var op: Vector3 = o["pos"]
			if p.distance_to(op) < r + float(o["r"]) + 3.0:
				ok = false
				break
		if ok:
			return p
	return Vector3.INF


## Height of whatever is underfoot at `pos`: a pillar top, a mushroom cap, or the ground.
func ground_height_at(pos: Vector3) -> float:
	for o in obstacles:
		var op: Vector3 = o["pos"]
		var offset := Vector2(pos.x - op.x, pos.z - op.z).length()
		if offset < float(o["r"]):
			if offset >= float(o.get("top_r", o["r"])):
				return float(o["h"]) * 0.4
			return float(o["h"]) + (o["lift"].position.y if o.has("lift") else 0.0)
	return 0.0


func _push_out_of_obstacles(p: Vector3, margin: float) -> Vector3:
	for o in obstacles:
		var op: Vector3 = o["pos"]
		var off := Vector2(p.x - op.x, p.z - op.z)
		var need := float(o["r"]) + margin
		if off.length() < need:
			if off.length() < 0.01:
				off = Vector2.RIGHT
			off = off.normalized() * need
			p = Vector3(op.x + off.x, p.y, op.z + off.y)
	return p


func _add_pollen() -> void:
	pollen = GPUParticles3D.new()
	pollen.amount = 90
	pollen.lifetime = 9.0
	pollen.preprocess = 9.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 3, 16)
	pm.direction = Vector3(1, 0.3, 0.2)
	pm.spread = 40.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.6
	pm.gravity = Vector3(0, 0.05, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pollen.process_material = pm
	var mesh := SphereMesh.new()
	mesh.radius = 0.04
	mesh.height = 0.08
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = CharacterModel.mat(Color(1.0, 0.95, 0.7), 2.0)
	pollen.draw_pass_1 = mesh
	pollen.position = Vector3(0, 2.5, 0)
	add_child(pollen)


# ---------------------------------------------------------------- loop

func _physics_process(delta: float) -> void:
	enemies_cache = get_tree().get_nodes_in_group("enemies")
	_bucket_enemies()
	if finished:
		return
	time_alive += delta
	_move_lifts()
	if mode != "Boss Rush":
		_spawning(delta)
		_swarms()
	_meteors(delta)
	for entry in boss_schedule:
		if not entry["spawned"] and time_alive >= float(entry["time"]):
			_spawn_boss(entry)
	if powerup != "":
		powerup_time -= delta
		if powerup_time <= 0.0:
			_end_powerup()
	gem_chain_time -= delta
	if gem_chain_time <= 0.0:
		gem_chain = 0
	if pending_levels > 0 and not awaiting_choice:
		_offer_level_up()
	hud_changed.emit()


## How far a charge from `from` can run before the arena edge or a pillar stops it.
func charge_reach(from: Vector3, dir: Vector3, most: float, body_radius: float) -> float:
	var d := 0.0
	while d < most:
		var at := from + dir * (d + 0.5)
		if Vector2(at.x, at.z).length() > ARENA_RADIUS - body_radius:
			break
		var blocked := false
		for o in obstacles:
			var op: Vector3 = o["pos"]
			if Vector2(at.x - op.x, at.z - op.z).length() < float(o["r"]) + body_radius * 0.6:
				blocked = true
				break
		if blocked:
			break
		d += 0.5
	return d


## Shift the camera toward a boss so it stays in view, without losing the guardian.
## A boss on the camera's side (`back` points at the camera) would drop out of the bottom
## of the screen, so it gets a stronger shift.
static func boss_framing(toward: Vector3, back := Vector3.ZERO) -> Vector3:
	var behind := clampf(toward.normalized().dot(back), 0.0, 1.0) if toward.length() > 0.01 else 0.0
	return toward.limit_length(16.0) * (0.32 + 0.1 * behind)


## Near the rim, look back toward the middle so the view shows the arena rather than the water.
static func _rim_bias(pos: Vector3) -> Vector3:
	var flat := Vector3(pos.x, 0.0, pos.z)
	var d := flat.length()
	if d < 0.01:
		return Vector3.ZERO
	return -flat / d * 4.0 * smoothstep(12.0, ARENA_RADIUS - 2.0, d)


## Pull the camera back a little while a boss is a few steps away (none without a boss).
static func boss_pullback(distance: float) -> float:
	if distance < 0.0:
		return 0.0
	# Far away: show the way to it. Very close: show more ground around the guardian.
	return 0.22 * smoothstep(5.0, 16.0, distance) + 0.14 * (1.0 - smoothstep(2.0, 6.0, distance))


static func encounter_fov(distance: float) -> float:
	return 50.0 if distance < 0.0 else 56.0 + 9.0 * smoothstep(3.0, 12.0, distance)


## Clamp the combined rim, tracking and boss offsets in camera space, including follow lag.
static func safe_focus(focus: Vector3, guardian: Vector3, back: Vector3, zoom: float) -> Vector3:
	var side := Vector3.UP.cross(back)
	var offset := focus - guardian
	var x := clampf(offset.dot(side), -4.0 * zoom, 4.0 * zoom)
	var z := clampf(offset.dot(back), -2.1 * zoom, 3.5 * zoom)
	return Vector3(guardian.x, focus.y, guardian.z) + side * x + back * z


## The landing point the camera keeps in view. The landing cross jumps between the floor,
## pillar tops and enemy heads, so the tracked point glides after it instead of snapping.
static func _glide_landing(tracked: Vector3, landing: Vector3, delta: float) -> Vector3:
	return tracked.lerp(landing, 1.0 - exp(-8.0 * delta))


func _process(delta: float) -> void:
	if player == null:
		return
	if Input.is_action_just_pressed("cam_left"):
		cam_yaw_target += PI / 4.0
	if Input.is_action_just_pressed("cam_right"):
		cam_yaw_target -= PI / 4.0
	cam_yaw = lerp_angle(cam_yaw, cam_yaw_target, minf(1.0, 8.0 * delta))
	var ppos: Vector3 = player.global_position
	var pvel: Vector3 = player.velocity
	# Follow height partly, look a little ahead of movement, and pull back when airborne.
	var target := Vector3(ppos.x, ppos.y * 0.5, ppos.z) + Vector3(pvel.x, 0.0, pvel.z) * 0.12 + _rim_bias(ppos)
	var distance := -1.0
	var behind := 0.0
	var back := Vector3.BACK.rotated(Vector3.UP, cam_yaw)
	if boss_spawned:
		var active = _alive_boss()
		if active != null:
			var toward: Vector3 = active.global_position - ppos
			toward.y = 0.0
			distance = toward.length()
			target += boss_framing(toward, back)
			behind = clampf(toward.normalized().dot(back), 0.0, 1.0) if distance > 0.01 else 0.0
	camera.fov = lerpf(camera.fov, encounter_fov(distance), 1.0 - exp(-3.0 * delta))
	cam_focus = cam_focus.lerp(target, minf(1.0, 5.0 * delta))
	# Height above the ground steps at pillar edges, so zoom eases instead of jumping.
	var zoom_goal := 1.0 + clampf((ppos.y - ground_height_at(ppos)) * 0.06, 0.0, 0.45) + boss_pullback(distance) + 0.25 * behind
	cam_zoom = lerpf(cam_zoom, zoom_goal, 1.0 - exp(-4.0 * delta))
	var zoom := cam_zoom
	if player.guide.visible:
		# The tracked landing point glides out from the guardian, so takeoff has no jolt either.
		cam_land = _glide_landing(cam_land, player.landing_ring.global_position, delta) if cam_land_on else ppos
		cam_land_on = true
		cam_focus = safe_focus(cam_focus, cam_land, back, zoom)
	else:
		cam_land_on = false
	cam_focus = safe_focus(cam_focus, ppos, back, zoom)
	shake_amt = maxf(shake_amt - delta * 1.5, 0.0)
	var jitter := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake_amt * 0.4
	camera.global_position = cam_focus + CAM_OFFSET.rotated(Vector3.UP, cam_yaw) * zoom + jitter
	camera.look_at(cam_focus + Vector3(0.0, 0.8, 0.0) + jitter * 0.5)
	pollen.global_position = Vector3(cam_focus.x, 2.5, cam_focus.z)
	_fade_occluders(delta)


## Pillars and mushrooms between the camera and the guardian turn see-through.
## Danger markers on the ground, so raised scenery covering one can fade: [centre, half size, yaw, until].
var dangers: Array = []
## Damage multiplier on the guardian's hits (the Moonlit Grove moonbeam raises it).
var damage_boost := 1.0
## This map's own events (gusts, moonbeam, vents, pylons).
var events: Node


## Whether a point on the ground is inside an active danger marker (for the landing ring).
func in_danger(at: Vector3) -> bool:
	return _covers_danger({"pos": at, "r": 0.0})


## Raised scenery that hides part of an active danger marker.
func _covers_danger(o: Dictionary) -> bool:
	var op: Vector3 = o["pos"]
	for d: Array in dangers:
		if time_alive > float(d[3]):
			continue
		var centre: Vector3 = d[0]
		# A warning that follows its owner (a boss winding up) is tested where the owner is now.
		if d.size() > 5 and is_instance_valid(d[5]):
			var owner_node: Node3D = d[5]
			centre = owner_node.global_position if owner_node.is_inside_tree() else owner_node.position
		var local := (op - centre).rotated(Vector3.UP, -float(d[2]))
		if d.size() > 4:
			if Vector2(local.x, local.z).length() < float(d[4]) + float(o["r"]):
				return true
			continue
		var half: Vector2 = d[1]
		if absf(local.x) < half.x + float(o["r"]) and absf(local.z) < half.y + float(o["r"]):
			return true
	return false


func _fade_occluders(delta: float) -> void:
	dangers = dangers.filter(func(d: Array) -> bool: return time_alive <= float(d[3]))
	var cam := Vector2(camera.global_position.x, camera.global_position.z)
	var ppos: Vector3 = player.global_position
	var pl := Vector2(ppos.x, ppos.z)
	var seg := pl - cam
	var seg_len_sq := maxf(seg.length_squared(), 0.001)
	for o in obstacles:
		var op: Vector3 = o["pos"]
		var c := Vector2(op.x, op.z)
		var t := clampf((c - cam).dot(seg) / seg_len_sq, 0.0, 1.0)
		var closest := cam + seg * t
		var blocking := t < 0.97 and c.distance_to(closest) < float(o["r"]) + VIEW_MARGIN
		# Keep the jump's landing spot in view as well as the guardian.
		if not blocking and player.guide.visible:
			var land: Vector3 = player.landing_ring.global_position
			blocking = _blocks_view(cam, Vector2(land.x, land.z), c, float(o["r"]) + 0.6)
		blocking = blocking or (float(o.get("h", 0.0)) > 0.6 and _covers_danger(o))
		var target := 0.7 if blocking else 0.0
		var fade: float = o["fade"]
		if absf(fade - target) < 0.01:
			continue
		fade = move_toward(fade, target, delta * 4.0)
		o["fade"] = fade
		for mi in (o["body"] as Node).find_children("*", "MeshInstance3D", true, false):
			(mi as GeometryInstance3D).transparency = fade
	_fade_boss(delta, cam, pl)
	_fade_props(delta, cam, pl)


## Windmills and landmarks on the rim fade when they stand between the camera and the guardian.
func _fade_props(delta: float, cam: Vector2, pl: Vector2) -> void:
	for prop in get_tree().get_nodes_in_group("tall_props"):
		var at: Vector3 = (prop as Node3D).global_position
		var target := 0.75 if _blocks_view(cam, pl, Vector2(at.x, at.z), PROP_RADIUS) else 0.0
		var fade: float = prop.get_meta("fade", 0.0)
		if absf(fade - target) < 0.01:
			continue
		fade = move_toward(fade, target, delta * 4.0)
		prop.set_meta("fade", fade)
		for mi in (prop as Node).find_children("*", "GeometryInstance3D", true, false):
			(mi as GeometryInstance3D).transparency = fade


## A big boss between the camera and the guardian turns partly see-through, keeping its outline.
func _fade_boss(delta: float, cam: Vector2, pl: Vector2) -> void:
	var b = _alive_boss() if boss_spawned else null
	if b == null or b.model == null:
		return
	var center := Vector2(b.global_position.x, b.global_position.z)
	# The pale Frost Golem fades less, so it still stands out against ice.
	var target := (0.64 if b.kind == "golem" else 0.78) if _blocks_view(cam, pl, center, b.radius + VIEW_MARGIN) else 0.0
	var fade: float = b.get_meta("fade", 0.0)
	if absf(fade - target) < 0.01:
		return
	fade = move_toward(fade, target, delta * 4.0)
	b.set_meta("fade", fade)
	for mi in (b.model as Node).find_children("*", "GeometryInstance3D", true, false):
		if not mi is Label3D:
			(mi as GeometryInstance3D).transparency = fade


## Whether a round body at `center` sits between the camera and the guardian, seen from above.
static func _blocks_view(cam: Vector2, guardian: Vector2, center: Vector2, body_radius: float) -> bool:
	var seg := guardian - cam
	var t := clampf((center - cam).dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
	return t < 0.9 and center.distance_to(cam + seg * t) < body_radius


# ---------------------------------------------------------------- spawning

var last_spawn_interval := 0.0


func _spawning(delta: float) -> void:
	spawn_timer -= delta
	if spawn_timer > 0.0:
		return
	var t := time_alive
	var interval := maxf(0.25, 0.85 - t * 0.0035) / spawn_mult
	if boss_spawned and _alive_boss() != null:
		interval *= 1.5
	if powerup == "swarmed":
		interval *= 0.5
	spawn_timer = interval
	last_spawn_interval = interval
	if enemies_cache.size() >= MAX_ENEMIES:
		return
	var count := mini(1 + int(t / 55.0), MAX_ENEMIES - enemies_cache.size())
	for i in count:
		spawn_enemy(_pick_kind(t), _spawn_point())


## Weighted pick from this map's enemy pool, among the kinds that have appeared by time `t`.
## The basic slime's share shrinks over time so the mix gets more varied.
func _pick_kind(t: float) -> String:
	var pool: Array = []
	var total := 0.0
	for entry in map_data["enemies"]:
		if t >= float(entry[1]):
			var w: float = entry[2]
			if entry[0] == "slime":
				w = maxf(w - t * 0.03, 4.0)
			pool.append([entry[0], w])
			total += w
	var roll := rng.randf() * total
	for e in pool:
		roll -= float(e[1])
		if roll <= 0.0:
			return String(e[0])
	return "slime"


func _swarms() -> void:
	if next_swarm < SWARM_TIMES.size() and swarm_at < 0.0 and time_alive >= float(SWARM_TIMES[next_swarm]) - SWARM_WARNING:
		swarm_at = SWARM_TIMES[next_swarm]
		swarm_size = 8 + next_swarm * 5
		swarm_angle = rng.randf() * TAU
		next_swarm += 1
		message.emit("A swarm is coming from the %s!" % _direction_name(swarm_angle))
		Sfx.duck(2.5)
		Sfx.play("horn", -8.0, 0.0)
		for i in 5:
			ring_effect(_swarm_point(i, 5), 2.0, Color(0.55, 0.25, 0.7), SWARM_WARNING)
	if swarm_at >= 0.0 and time_alive >= swarm_at:
		for i in swarm_size:
			var kind := _pick_kind(time_alive)
			if kind == "brute" or kind == "splitter":
				kind = "slime"
			spawn_enemy(kind, _swarm_point(i, swarm_size))
		swarm_at = -1.0


func _swarm_point(i: int, n: int) -> Vector3:
	var ppos: Vector3 = player.global_position
	var a := swarm_angle + (float(i) / maxf(n - 1, 1) - 0.5) * 1.2
	var d := 15.0 + (i % 3) * 1.2
	return Vector3(ppos.x + cos(a) * d, 0.0, ppos.z + sin(a) * d)


## Direction relative to the screen, taking the camera's rotation into account.
func _direction_name(a: float) -> String:
	var v := Vector3(cos(a), 0.0, sin(a)).rotated(Vector3.UP, -cam_yaw)
	if absf(v.x) > absf(v.z):
		return "RIGHT" if v.x > 0.0 else "LEFT"
	return "BOTTOM" if v.z > 0.0 else "TOP"


func _spawn_point() -> Vector3:
	var ppos: Vector3 = player.global_position
	for attempt in 8:
		var a := rng.randf() * TAU
		var p := ppos + Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(14.0, 18.0)
		if Vector2(p.x, p.z).length() < ARENA_RADIUS - 0.5:
			return Vector3(p.x, 0.0, p.z)
	var away := Vector2(-ppos.x, -ppos.z)
	if away.length() < 0.1:
		away = Vector2.RIGHT
	away = away.normalized().rotated(rng.randf_range(-0.8, 0.8)) * (ARENA_RADIUS - 1.0)
	return Vector3(away.x, 0.0, away.y)


## `quick` skips most of the rise-from-the-ground animation (used for splitting Gloops).
func spawn_enemy(kind: String, pos: Vector3, quick: bool = false, boss_power: float = 1.0):
	var flat := Vector2(pos.x, pos.z)
	if flat.length() > ARENA_RADIUS - 0.5:
		flat = flat.normalized() * (ARENA_RADIUS - 0.5)
	var e = EnemyScript.new()
	e.setup(kind, self, 1.0 + time_alive / 60.0, boss_power)
	if quick:
		e.emerge = 0.15
		e.emerge_total = 0.2
	e.position = _push_out_of_obstacles(Vector3(flat.x, 0.0, flat.y), e.radius + 0.3)
	add_child(e)
	if not quick:
		ring_effect(e.position, 4.0 if e.is_boss else 1.2, Color(0.5, 0.2, 0.65), 0.7)
		Sfx.play("spawn", -18.0, 0.2)
	return e


const BLESSINGS := {
	"max_hp": "Tough Roots", "speed": "Swift Breeze", "stomp": "Heavy Landing", "magnet": "Pollen Pull",
	"jump": "Spring Step", "pound": "Meteor Pound", "dash": "Quick Step", "heal": "Dewdrop",
}

const BOSS_HINTS := {
	"scorpion": "Step sideways out of the stinger line!",
	"moth": "Stay in the hollow centre of the moon ring!",
	"eye": "Slip between the arms of the rotating cross!",
	"boss": "Jump to dodge its slam!",
	"golem": "Dodge the ice boulders - and jump its slam!",
	"beetle": "Get out of the red lane before it charges!",
}


func _spawn_boss(entry: Dictionary) -> void:
	entry["spawned"] = true
	boss_spawned = true
	var kind: String = entry["kind"]
	var a := rng.randf() * TAU
	var ppos: Vector3 = player.global_position
	boss = spawn_enemy(kind, ppos + Vector3(cos(a), 0.0, sin(a)) * 12.0, false, float(entry["power"]))
	boss.max_hp *= float(entry.get("hp_scale", 1.0))
	boss.hp = boss.max_hp
	if boss_hp_override > 0.0:
		boss.max_hp = boss_hp_override
		boss.hp = boss_hp_override
	var hint: String = BOSS_HINTS[kind]
	if float(entry["power"]) >= GameData.RETURNING_POWER and GameData.RETURNING_MOVES.has(kind):
		hint = GameData.RETURNING_MOVES[kind]
	message.emit("The %s has awoken!\n%s" % [GameData.BOSS_NAMES[kind], hint])
	# A shorter, softer roar: the banner and the music change already announce the boss.
	Sfx.play("roar", -7.0, 0.0, 1.3)
	Sfx.music("boss")
	Sfx.duck(1.5)
	shake(0.6)


func _alive_boss():
	for e in enemies_cache:
		if is_instance_valid(e) and e.is_boss and not e.dead:
			return e
	return null


## The next boss that hasn't appeared yet, as {name, time}, or {} if all have.
func next_boss_info() -> Dictionary:
	for entry in boss_schedule:
		if not entry["spawned"]:
			return {"name": GameData.BOSS_NAMES[entry["kind"]], "time": float(entry["time"])}
	return {}


## Test helpers.
## Test mode: bosses arrive early, against a guardian far weaker than at the real arrival time,
## so their health shrinks by the square root of how much earlier they come.
func compress_bosses(first: float) -> void:
	for i in boss_schedule.size():
		var early := first + i * 20.0
		boss_schedule[i]["hp_scale"] = clampf(sqrt(early / float(boss_schedule[i]["time"])), 0.25, 1.0)
		boss_schedule[i]["time"] = early


func disable_bosses() -> void:
	boss_schedule.clear()


# ---------------------------------------------------------------- queries

func get_enemies() -> Array:
	return enemies_cache


## With `prefer_boss`, a boss in range wins over closer Blight, so a crowd cannot shield it.
func nearest_enemy(pos: Vector3, max_dist: float, prefer_boss := false):
	var best = null
	var best_d := max_dist
	for e in enemies_cache:
		if not is_instance_valid(e) or e.dead:
			continue
		if prefer_boss and e.is_boss and pos.distance_to(e.global_position) < max_dist:
			return e
		var d := pos.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


## Sorts the Blight into a coarse grid once per tick. Only the nearest few press in on the
## guardian; the rest wait on a ring around it, so a crowd reads as a crowd, not a heap.
func _bucket_enemies() -> void:
	crowd_grid.clear()
	close_count = 0
	var pp: Vector3 = player.global_position if player != null else Vector3.ZERO
	var queue: Array = []
	for e in enemies_cache:
		if not is_instance_valid(e) or e.dead or e.is_boss:
			continue
		var at: Vector3 = e.global_position
		var cell := Vector2i(floori(at.x / CROWD_CELL), floori(at.z / CROWD_CELL))
		if crowd_grid.has(cell):
			crowd_grid[cell].append(e)
		else:
			crowd_grid[cell] = [e]
		var d := Vector2(at.x - pp.x, at.z - pp.z).length()
		if d < CLOSE_RADIUS:
			close_count += 1
		queue.append([d, e])
	queue.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in queue.size():
		queue[i][1].hold_r = _hold_radius(i)


## Where the `rank`-th nearest Blight waits (0 = free to attack). The radius grows with the
## square root of the rank, so waiting Blight spreads evenly over a disc instead of a thin band.
static func _hold_radius(rank: int) -> float:
	return 0.0 if rank < CLOSE_LIMIT else HOLD_START + sqrt(rank - CLOSE_LIMIT + 1.0) * HOLD_STEP


## A push away from neighbours that stand too close, so a crowd spreads out instead of stacking.
func separation(e) -> Vector3:
	var at: Vector3 = e.global_position
	var cell := Vector2i(floori(at.x / CROWD_CELL), floori(at.z / CROWD_CELL))
	var push := Vector3.ZERO
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for o in crowd_grid.get(cell + Vector2i(dx, dz), []):
				if o != e:
					push += _spread(at - (o.global_position as Vector3), e.radius + o.radius + CROWD_GAP)
	return push


## How hard one neighbour at offset `off` pushes: nothing beyond `min_d`, up to 1 when touching.
static func _spread(off: Vector3, min_d: float) -> Vector3:
	off.y = 0.0
	var d := off.length()
	if d >= min_d:
		return Vector3.ZERO
	if d < 0.001:
		return Vector3.RIGHT
	return off / d * (min_d - d) / min_d


func enemies_near(pos: Vector3, max_dist: float) -> Array:
	var result: Array = []
	for e in enemies_cache:
		if is_instance_valid(e) and not e.dead and pos.distance_to(e.global_position) < max_dist:
			result.append(e)
	result.sort_custom(func(a, b) -> bool:
		return pos.distance_squared_to(a.global_position) < pos.distance_squared_to(b.global_position))
	return result


# ---------------------------------------------------------------- rewards

func _restore(pos: Vector3) -> void:
	soil.albedo_color = Scenery.ground_tint(kills)
	var at := _push_out_of_obstacles(Vector3(pos.x, 0, pos.z), 0.32)
	Scenery.plant(flowers, kills - 1, at, map_index, 0.85 + 0.15 * (kills % 3))
	if kills % BLOOM_STEP == 0 and not player.is_dead:
		player.heal(5.0)
		var center: Vector3 = player.global_position
		burst(center, Color("89ffaf"), 18, 4.0)
		Sfx.play("heart", -6.0)
		for foe in enemies_cache:
			if is_instance_valid(foe) and not foe.dead and not foe.is_boss and center.distance_to(foe.global_position) < 8:
				foe.slow_t = maxf(foe.slow_t, 2.0)


func on_enemy_killed(e) -> void:
	kills += 1
	player.power.gain(3.0)
	var pos: Vector3 = e.global_position
	_restore(pos)
	burst(pos + Vector3(0, e.center_y, 0), e.burst_color, 14 if e.kind != "brute" else 24, 5.0)
	if e.is_boss:
		bosses_defeated += 1
		# Clear the boss bar on the killing blow itself, before the banner and any results screen.
		hud_changed.emit()
		ring_effect(pos, 12.0, Color(1.0, 0.85, 0.3), 1.0)
		burst(pos + Vector3(0, 2, 0), Color(1.0, 0.85, 0.3), 40, 9.0)
		shake(0.8)
		hitstop(0.15)
		if mode == "Endless" or (mode == "Boss Rush" and bosses_defeated < 3):
			var delay := 8.0 if mode == "Boss Rush" else 45.0
			boss_schedule = [GameData.challenger(bosses_defeated, time_alive + delay, map_index)]
			if mode == "Boss Rush":
				player.heal(15.0)
				add_xp(xp_next - xp)
		var all_done := next_boss_info().is_empty()
		for other in enemies_cache:
			if is_instance_valid(other) and other != e and other.is_boss and not other.dead:
				all_done = false
		if not all_done:
			message.emit("The %s is defeated!\nMore are coming..." % GameData.BOSS_NAMES[e.kind])
			Sfx.music("battle")
			for i in 6:
				_drop(pos, 3, "xp")
			_spawn_chest(pos)
			return
		finished = true
		soil.albedo_color = Color.WHITE
		message.emit("The %s is defeated!" % GameData.BOSS_NAMES[e.kind])
		for other in enemies_cache:
			if is_instance_valid(other) and other != e:
				other.vanish()
		get_tree().create_timer(1.5).timeout.connect(func() -> void: game_over.emit(true))
		return
	_drop(pos, e.xp_value, "xp")
	events.on_kill(e)
	if e.kind == "brute" or e.kind == "shielder":
		hitstop(0.05)
		if rng.randf() < (0.225 if e.kind == "brute" else 0.075):
			_spawn_chest(pos)
	elif e.kind == "spitter" and rng.randf() < 0.0375:
		_spawn_chest(pos)
	if rng.randf() < 0.015:
		_drop(pos + Vector3(0.4, 0.0, 0.0), 0, "heart")


func _drop(pos: Vector3, value: int, kind: String) -> void:
	if kind == "xp" and get_tree().get_node_count_in_group("gems") >= MAX_GEMS:
		add_xp(value)
		return
	var g = GemScript.new()
	g.setup(self, value, kind)
	g.position = Vector3(pos.x, 0.3, pos.z)
	add_child(g)


func _spawn_chest(pos: Vector3) -> void:
	var c = ChestScript.new()
	c.setup(self)
	c.position = _push_out_of_obstacles(Vector3(pos.x, 0.0, pos.z), 0.8)
	add_child(c)
	message.emit("A treasure chest!")


func open_chest(c) -> void:
	chests_opened += 1
	var pos: Vector3 = c.global_position
	var cursed := rng.randf() < DEBUFF_CHANCE
	burst(pos + Vector3(0, 0.6, 0), Color(0.6, 0.3, 0.8) if cursed else Color(1.0, 0.85, 0.3), 24, 6.0)
	for i in 5:
		_drop(pos, 2, "xp")
	Sfx.play("chest", -2.0, 0.0)
	if cursed:
		give_powerup(DEBUFFS[rng.randi() % DEBUFFS.size()])
	else:
		give_powerup(POWERUPS[rng.randi() % POWERUPS.size()])


func is_debuff() -> bool:
	return DEBUFFS.has(powerup)


func give_powerup(kind: String) -> void:
	_end_powerup()
	powerup = kind
	powerup_time = DEBUFF_TIME if DEBUFFS.has(kind) else POWERUP_TIME
	powerups_used += 1
	match kind:
		"frenzy":
			weapon.frenzy = true
			message.emit("FRENZY!\nAttacks are 2.5x faster")
		"magnet":
			magnet_all = true
			message.emit("MAGNET!\nEvery crystal flies to you")
		"giant":
			player.set_giant(true)
			message.emit("GIANT!\nCrush everything in your way")
		"sluggish":
			player.speed_mult = 0.6
			message.emit("CURSED: SLUGGISH!\nYou move slowly")
		"jammed":
			weapon.jammed = true
			message.emit("CURSED: JAMMED!\nYour weapon attacks at half speed")
		"fragile":
			player.fragile = true
			message.emit("CURSED: FRAGILE!\nYou take 50% more damage")
		"tired":
			player.tired = true
			message.emit("CURSED: TIRED!\nYou can't dash")
		"heavy":
			player.jump_mult = 0.55
			message.emit("CURSED: HEAVY!\nYou can barely jump")
		"swarmed":
			message.emit("CURSED: SWARMED!\nThe Blight arrives twice as fast")
		"swift":
			player.speed_mult = 1.6
			message.emit("SWIFT!\nYou run 60% faster")
		"shield":
			player.set_shield(true)
			message.emit("SHIELD!\nNothing can hurt you")
		"lucky":
			message.emit("LUCKY!\nCrystals give double XP")
	if DEBUFFS.has(kind):
		Sfx.play("hurt", -2.0, 0.0, 0.7)
		ring_effect(player.global_position, 4.0, Color(0.6, 0.3, 0.8), 0.5)
		return
	Sfx.play("powerup", -2.0, 0.0)
	ring_effect(player.global_position, 4.0, Color(1.0, 0.85, 0.3), 0.5)


func _end_powerup() -> void:
	if powerup == "":
		return
	weapon.frenzy = false
	weapon.jammed = false
	player.speed_mult = 1.0
	player.fragile = false
	player.tired = false
	player.jump_mult = 1.0
	if player.shielded:
		player.set_shield(false)
	magnet_all = false
	if player.giant:
		player.set_giant(false)
	powerup = ""


func collect(g) -> void:
	if g.kind == "heart":
		hearts_collected += 1
		var before: float = player.hp
		player.heal(25.0)
		var gained := int(round(player.hp - before))
		message.emit("+%d HP" % gained if gained > 0 else "Already at full health")
		Sfx.play("heart", -3.0, 0.0)
	else:
		# Picking up crystals in quick succession plays a rising scale.
		gem_chain += 1
		gem_chain_time = 0.6
		Sfx.play("gem", -15.0, 0.0, 1.0 + minf(gem_chain, 14) * 0.045)
		# Buzzby's Nectar Sense: bonus XP, with the fractions carried over between crystals.
		xp_carry += float(g.value) * player.xp_bonus * (2.0 if powerup == "lucky" else 1.0)
		var whole := floori(xp_carry)
		xp_carry -= whole
		add_xp(whole)


var xp_carry := 0.0


func add_xp(v: int) -> void:
	xp += v
	while xp >= xp_next:
		xp -= xp_next
		level += 1
		xp_next = int(6 + level * 5 + pow(level, 1.7))
		pending_levels += 1
	if pending_levels > 0 and not awaiting_choice:
		_offer_level_up()


## Keep each wind-up, impact and follow-up uninterrupted. Earned levels stay queued.
func _boss_attacking() -> bool:
	if not boss_spawned:
		return false
	for e in enemies_cache:
		if not is_instance_valid(e) or not e.is_boss or e.dead:
			continue
		if e.telegraphed or e.charge_state != "" or e.follow_up or e.echo_timer >= 0.0 or e.dazed > 0.0:
			return true
	return false


func _offer_level_up() -> void:
	if pending_levels <= 0 or finished or awaiting_choice or _boss_attacking():
		return
	awaiting_choice = true
	Sfx.play("levelup", -2.0, 0.0)
	level_up.emit(_make_options())


## A pair activates once, in either order. Ranks still improve the base blessing.
const PAIRS := [
	["stomp", "max_hp", "Root Mend", "Every 3rd combo stomp heals 5 HP."],
	["jump", "pound", "Cold Snap", "Pounds slow nearby Blight for 2s."],
	["speed", "dash", "Slipstream", "Dash pulls pickups within 9m."],
]


static func pair_hint(id: String, picks: Dictionary) -> String:
	for pair: Array in PAIRS:
		if id != pair[0] and id != pair[1]:
			continue
		var other: String = pair[1] if id == pair[0] else pair[0]
		if picks.has(other):
			return "" if picks.has(id) else "%s: %s" % [pair[2], pair[3]]
		return "Pairs with " + BLESSINGS[other]
	return ""


func _reroll() -> void:
	if not awaiting_choice or finished or reroll_used:
		return
	reroll_used = true
	level_up.emit(_make_options(true))


func _make_options(reroll := false) -> Array:
	var pool: Array = []
	var weapon_opt := {}
	if weapon.level < GameData.MAX_WEAPON_LEVEL:
		var evolved_name: String = GameData.WEAPONS[weapon.kind]["evolved"]
		if weapon.level == GameData.MAX_WEAPON_LEVEL - 1:
			weapon_opt = {"id": "weapon", "title": "EVOLVE!\n%s" % evolved_name, "desc": weapon.evolve_desc()}
		else:
			weapon_opt = {"id": "weapon", "title": "%s Lv %d" % [weapon.display_name(), weapon.level + 1], "desc": weapon.upgrade_desc()}
	pool.append({"id": "max_hp", "title": BLESSINGS["max_hp"], "desc": "+25 max HP and heal 25."})
	pool.append({"id": "speed", "title": BLESSINGS["speed"], "desc": "+10% move speed."})
	pool.append({"id": "stomp", "title": BLESSINGS["stomp"], "desc": "+50% stomp damage."})
	pool.append({"id": "magnet", "title": BLESSINGS["magnet"], "desc": "+60% pickup range."})
	pool.append({"id": "jump", "title": BLESSINGS["jump"], "desc": "+12% jump height."})
	pool.append({"id": "pound", "title": BLESSINGS["pound"], "desc": "+35% ground-pound size and damage."})
	pool.append({"id": "dash", "title": BLESSINGS["dash"], "desc": "Dash recharges 25% faster."})
	if player.hp < player.max_hp * 0.8:
		pool.append({"id": "heal", "title": BLESSINGS["heal"], "desc": "Restore 50% HP."})
	pool.shuffle()
	if reroll:
		pool = pool.filter(func(o: Dictionary) -> bool: return not last_offer.has(o["id"]))
		if last_offer.has("weapon"):
			weapon_opt.clear()
	var result := _suited_first(_fresh_first(pool, last_offer), char_data.get("suits", [])).slice(0, 3)
	for o: Dictionary in result:
		var hint := pair_hint(o["id"], chosen)
		if hint != "":
			o["desc"] += "\n" + hint
	if not weapon_opt.is_empty():
		result[0] = weapon_opt
	last_offer = result.map(func(o: Dictionary) -> String: return String(o["id"]))
	return result


## One blessing that suits the guardian goes second (after the weapon), if one is available.
static func _suited_first(pool: Array, suits: Array) -> Array:
	var fit := pool.filter(func(o: Dictionary) -> bool: return suits.has(o["id"]))
	if fit.is_empty():
		return pool
	var rest := pool.filter(func(o: Dictionary) -> bool: return o != fit[0])
	return [rest[0], fit[0]] + rest.slice(1) if not rest.is_empty() else [fit[0]]


## Blessings that were not on the last level-up screen come first, so offers repeat less.
static func _fresh_first(pool: Array, last: Array) -> Array:
	var fresh := pool.filter(func(o: Dictionary) -> bool: return not last.has(o["id"]))
	return fresh + pool.filter(func(o: Dictionary) -> bool: return last.has(o["id"]))


func apply_upgrade(id: String) -> void:
	match id:
		"weapon":
			weapon.level_up()
			if weapon.is_evolved():
				message.emit("Evolved into %s!" % weapon.display_name())
				ring_effect(player.global_position, 5.0, Color(1.0, 0.85, 0.3), 0.6)
		"max_hp":
			player.max_hp += 25.0
			player.heal(25.0)
		"speed":
			player.speed *= 1.1
		"stomp":
			player.stomp_damage *= 1.5
		"magnet":
			player.magnet_range *= 1.6
		"jump":
			player.jump_velocity *= 1.06
		"pound":
			player.pound_power *= 1.35
		"dash":
			player.dash_cooldown_max *= 0.75
		"heal":
			player.heal(player.max_hp * 0.5)
	if BLESSINGS.has(id):
		var hint := pair_hint(id, chosen)
		chosen[id] = int(chosen.get(id, 0)) + 1
		if hint.contains(":"):
			message.emit(hint)
	awaiting_choice = false
	pending_levels -= 1
	hud_changed.emit()
	if pending_levels > 0:
		call_deferred("_offer_level_up")


## One line for the results screen: weapon and blessings, most picked first.
static func build_summary(weapon_name: String, weapon_level: int, picks: Dictionary) -> String:
	var ids := picks.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return picks[a] > picks[b] or (picks[a] == picks[b] and a < b))
	var parts := ["%s Lv %d" % [weapon_name, weapon_level]]
	for id: String in ids:
		parts.append(BLESSINGS[id] + ("" if picks[id] == 1 else " x%d" % picks[id]))
	return "   ·   ".join(parts)


func _on_player_died() -> void:
	finished = true
	game_over.emit(false)


# ---------------------------------------------------------------- moves & combos

func on_stomp(pos: Vector3, count: int) -> void:
	player.power.gain(5.0)
	shake(minf(0.08 + 0.02 * count, 0.16))
	impact_burst(pos, 1.6, 0.18)
	burst(pos, Color(1.0, 0.95, 0.6), 6, 3.0)
	if count >= 2:
		combo.emit(count)
		Sfx.play("combo", -6.0, 0.0, 1.0 + minf(count, 10) * 0.08)
	# Rewards on milestones rather than every stomp, so long chains feel great without snowballing.
	if count >= 3 and count % 3 == 0:
		if chosen.has("stomp") and chosen.has("max_hp"):
			player.heal(5.0)
			burst(pos, Color("4dff94"), 8, 2.0)
		hitstop(0.04)
		_drop(pos, 2, "xp")
	if count >= 5 and count % 5 == 0:
		pound_shockwave(pos, 2.5, float(player.stomp_damage) * 0.5, false)


func combo_ended(count: int) -> void:
	if count >= 3:
		var bonus := mini(count, 15)
		add_xp(bonus)
		message.emit("Combo x%d!  +%d XP" % [count, bonus])


func on_bounce_pad(pad: Node, super_bounce: bool) -> void:
	var cap = pad.get_meta("cap", null)
	if cap is Node3D:
		var tw := (cap as Node3D).create_tween()
		tw.tween_property(cap, "scale", Vector3(1.25, 0.55, 1.25), 0.06)
		tw.tween_property(cap, "scale", Vector3(0.9, 1.2, 0.9), 0.1)
		tw.tween_property(cap, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_ELASTIC)
	var p: Vector3 = (pad as Node3D).global_position
	ring_effect(p + Vector3(0, 0.9, 0), 2.0, Color(1.0, 0.6, 0.7), 0.3)
	if super_bounce:
		message.emit("SUPER BOUNCE!")
		shake(0.2)


func pound_shockwave(pos: Vector3, radius: float, dmg: float, big: bool = true) -> void:
	impact_burst(pos, radius, 0.26)
	if big:
		burst(pos + Vector3.UP * 0.15, Color("ffce42"), 12, 9.0)
		burst(pos, Color(0.75, 0.65, 0.45), 20, 6.0)
		shake(0.3 + radius * 0.03)
		hitstop(0.07)
		Sfx.play("slam", -3.0, 0.05)
	for e in enemies_cache:
		if not is_instance_valid(e) or e.dead:
			continue
		var ep: Vector3 = e.global_position
		var off := Vector2(ep.x - pos.x, ep.z - pos.z)
		var reach: float = radius + e.radius
		if off.length() < reach and absf(pos.y - ep.y) < 3.0:
			if big and chosen.has("jump") and chosen.has("pound") and not e.is_boss:
				e.slow_t = maxf(e.slow_t, 2.0)
				burst(ep, Color("87e8ff"), 6, 3.0)
			e.take_damage(dmg * (1.0 - 0.4 * off.length() / reach), true)
			if not e.is_boss and off.length() > 0.01:
				e.knock = Vector3(off.x, 0.0, off.y).normalized() * 11.0


# ---------------------------------------------------------------- effects

## Big blast (Puffbombs, meteors): hurts the guardian and any Blight caught in it.
func explosion(pos: Vector3, radius: float, player_damage: float, enemy_damage: float, source = null) -> void:
	ring_effect(pos, radius, Color(1.0, 0.55, 0.15), 0.35)
	ring_effect(pos, radius * 0.5, Color(1.0, 0.9, 0.5), 0.25)
	burst(pos + Vector3(0, 0.4, 0), Color(1.0, 0.5, 0.15), 22, 7.0)
	shake(0.35)
	Sfx.play("boom", -2.0, 0.1)
	var pp: Vector3 = player.global_position
	if Vector2(pp.x - pos.x, pp.z - pos.z).length() < radius and pp.y - pos.y < 2.0:
		player.hurt(player_damage, "a blast", true)
	for e in enemies_cache:
		if not is_instance_valid(e) or e.dead or e == source:
			continue
		var ep: Vector3 = e.global_position
		var reach: float = radius + e.radius
		if Vector2(ep.x - pos.x, ep.z - pos.z).length() < reach:
			e.take_damage(enemy_damage, true)


## Meteor showers on volcanic maps: a warning circle near the guardian, then a fireball.
func _meteors(delta: float) -> void:
	var hazard: String = map_data["hazard"]
	if hazard != "volcano" and hazard != "meteor":
		return
	meteor_timer -= delta
	if meteor_timer > 0.0:
		return
	meteor_timer = rng.randf_range(5.0, 8.0)
	var count := 1 + int(time_alive / 90.0)
	for i in count:
		var pp: Vector3 = player.global_position
		var target := Vector3(pp.x + rng.randf_range(-4.0, 4.0), 0.0, pp.z + rng.randf_range(-4.0, 4.0))
		target.y = ground_height_at(target)
		_launch_meteor(target)


func _launch_meteor(target: Vector3) -> void:
	meteors += 1
	var marker := Node3D.new()
	add_child(marker)
	marker.global_position = target
	warn_area(marker, 2.3, 1.3)
	var rock := Node3D.new()
	add_child(rock)
	CharacterModel.sphere(rock, 0.6, Color(1.0, 0.45, 0.1), Vector3.ZERO, Vector3.ONE, 3.0)
	CharacterModel.sphere(rock, 0.45, Color(0.25, 0.15, 0.1), Vector3(0.2, 0.25, 0.1))
	rock.global_position = target + Vector3(6.0, 22.0, -4.0)
	var tw := rock.create_tween()
	tw.tween_interval(0.9)
	tw.tween_property(rock, "global_position", target, 0.4).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		explosion(target, 2.3, 22.0 * enemy_dmg_mult, 60.0)
		marker.queue_free()
		rock.queue_free())


## A red lane on the ground showing where a charge will go.
## A charge lane: red fill, a bright edge with a dark inner line on each side, so it reads on
## sand as well as lava, and chevrons that point the way the boss will run.
func warn_lane(from: Vector3, dir: Vector3, length: float, width: float, duration: float) -> void:
	var lane := Node3D.new()
	add_child(lane)
	lane.global_position = Vector3(from.x, 0.06, from.z) + dir * length * 0.5
	lane.rotation.y = atan2(dir.x, dir.z)
	dangers.append([lane.global_position, Vector2(width * 0.5, length * 0.5), lane.rotation.y, time_alive + duration + 0.9])
	var fill := _flat_mat(Color(1.0, 0.15, 0.1, 0.3))
	# Borders and arrows draw over other ground effects, so overlapping warnings stay readable.
	var bright := CharacterModel.overlay_mat(Color(1.0, 0.96, 0.62), 1.0)
	bright.render_priority = 12
	var dark := CharacterModel.overlay_mat(Color(0.28, 0.02, 0.02), 1.0)
	dark.render_priority = 11
	_lane_part(lane, Vector3(width, 0.04, length), Vector3.ZERO, 0.0, fill)
	for side: float in [-1.0, 1.0]:
		_lane_part(lane, Vector3(0.18, 0.06, length), Vector3(side * width * 0.5, 0.01, 0.0), 0.0, bright)
		_lane_part(lane, Vector3(0.1, 0.06, length), Vector3(side * (width * 0.5 - 0.24), 0.01, 0.0), 0.0, dark)
	for tip: Vector3 in _lane_chevrons(length, width):
		for side: float in [-1.0, 1.0]:
			var arm := Vector3(side * width * 0.2, 0.0, -width * 0.2)
			_lane_part(lane, Vector3(0.16, 0.07, arm.length()), tip + arm * 0.5 + Vector3(0, 0.02, 0),
				atan2(arm.x, arm.z), bright)
	# A countdown: bright bars run along both borders and reach the end as the charge starts.
	var timer := CharacterModel.overlay_mat(Color(1.0, 0.35, 0.1), 1.0)
	timer.render_priority = 13
	var tw := lane.create_tween().set_parallel(true)
	for side: float in [-1.0, 1.0]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.3, 0.08, length)
		bar.mesh = bm
		bar.material_override = timer
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lane.add_child(bar)
		bar.position = Vector3(side * width * 0.5, 0.02, -length * 0.5)
		bar.scale = Vector3(1.0, 1.0, 0.0)
		tw.tween_property(bar, "scale:z", 1.0, duration)
		tw.tween_property(bar, "position:z", 0.0, duration)
	tw.tween_property(fill, "albedo_color:a", 0.6, duration)
	tw.chain().tween_callback(lane.queue_free)


## Tips of the chevrons along a lane, every 3 m, all pointing forward (+Z).
static func _lane_chevrons(length: float, width: float) -> Array[Vector3]:
	var tips: Array[Vector3] = []
	var z := -length * 0.5 + width * 0.2 + 1.0
	while z < length * 0.5 - 0.5:
		tips.append(Vector3(0.0, 0.0, z))
		z += 3.0
	return tips


func _lane_part(parent: Node3D, size: Vector3, pos: Vector3, yaw: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = pos
	mi.rotation.y = yaw


func _flat_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## A split-second freeze on big hits, which makes impacts feel heavy.
func hitstop(duration: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now < hitstop_ready_at:
		return
	hitstop_ready_at = now + duration + 0.25
	Engine.time_scale = 0.05
	get_tree().create_timer(duration, true, false, true).timeout.connect(Callable(Engine, "set_time_scale").bind(1.0))


func shake(amount: float) -> void:
	shake_amt = maxf(shake_amt, amount)


## Little bits that fly up and fall with gravity (goo, dust, sparkles).
func burst(pos: Vector3, color: Color, amount: int, spd: float) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 0.9
	var mkey := "%.1f" % spd
	if not _burst_mats.has(mkey):
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 65.0
		pm.initial_velocity_min = spd * 0.5
		pm.initial_velocity_max = spd * 1.2
		pm.gravity = Vector3(0, -16, 0)
		pm.scale_min = 0.6
		pm.scale_max = 1.4
		_burst_mats[mkey] = pm
	p.process_material = _burst_mats[mkey]
	var ckey := color.to_html()
	if not _burst_meshes.has(ckey):
		var mesh := SphereMesh.new()
		mesh.radius = 0.09
		mesh.height = 0.18
		mesh.radial_segments = 6
		mesh.rings = 3
		mesh.material = CharacterModel.mat(color, 0.4)
		_burst_meshes[ckey] = mesh
	p.draw_pass_1 = _burst_meshes[ckey]
	p.position = pos + Vector3(0, 0.3, 0)
	add_child(p)
	p.emitting = true
	var tw := p.create_tween()
	tw.tween_interval(1.3)
	tw.tween_callback(p.queue_free)


func dust(pos: Vector3) -> void:
	burst(pos, Color(0.85, 0.8, 0.65), 10, 2.5)
	ring_effect(pos, 1.0, Color(0.9, 0.85, 0.7), 0.25)


## Effect meshes shared by every afterimage and ring; only their fading materials are new.
static var _afterimage_mesh: SphereMesh
static var _ring_mesh: TorusMesh


## A fading ghost of the guardian, left behind while dashing.
func afterimage(pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	if _afterimage_mesh == null:
		_afterimage_mesh = SphereMesh.new()
		_afterimage_mesh.radius = 0.45
		_afterimage_mesh.height = 0.9
	mi.mesh = _afterimage_mesh
	var m := CharacterModel.mat(color, 1.0, 0.45)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos + Vector3(0, 0.6, 0)
	add_child(mi)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.25)
	tw.tween_property(mi, "scale", Vector3.ONE * 0.5, 0.25)
	tw.chain().tween_callback(mi.queue_free)


func ring_effect(pos: Vector3, radius: float, color: Color, duration: float) -> void:
	var mi := MeshInstance3D.new()
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.88
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 48
		_ring_mesh.ring_segments = 6
	mi.mesh = _ring_mesh
	var m := CharacterModel.mat(color, 1.5, 0.85)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(pos.x, pos.y + 0.15, pos.z)
	mi.scale = Vector3(0.2, 1.0, 0.2)
	add_child(mi)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 1.0, radius), duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(mi.queue_free)


## The guardian's own hits: short white dashes flying out. Expanding rings mean danger instead.
func impact_burst(pos: Vector3, radius: float, duration: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = Vector3(pos.x, pos.y + 0.15, pos.z)
	var m := _flat_mat(Color(1, 1, 1, 0.95))
	var dash := BoxMesh.new()
	dash.size = Vector3(0.12, 0.05, clampf(radius * 0.3, 0.35, 1.4))
	var tw := root.create_tween().set_parallel(true)
	for dir: Vector3 in _burst_directions(10):
		var mi := MeshInstance3D.new()
		mi.mesh = dash
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		mi.position = dir * radius * 0.25
		mi.rotation.y = atan2(dir.x, dir.z)
		tw.tween_property(mi, "position", dir * radius, duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(m, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(root.queue_free)


## Evenly spaced flat directions with a gap between each, so a burst never forms a full ring.
static func _burst_directions(count: int) -> Array[Vector3]:
	var dirs: Array[Vector3] = []
	for i in count:
		dirs.append(Vector3.FORWARD.rotated(Vector3.UP, TAU * (i + 0.5) / count))
	return dirs


## A red disc on the ground that warns of an incoming attack. Follows `owner_node`.
func warn_area(owner_node: Node3D, radius: float, duration: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.04
	cm.radial_segments = 48
	mi.mesh = cm
	var m := CharacterModel.mat(Color(0.95, 0.03, 0.08), 0.0, 0.18)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.position = Vector3(0.0, 0.06, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	owner_node.add_child(mi)
	dangers.append([owner_node.global_position, Vector2(radius, radius), 0.0, time_alive + duration, radius, owner_node])
	# Keep the danger boundary visible from frame one. The inner ring
	# reaches it as the attack lands, even on bright ground.
	var edge := TorusMesh.new()
	edge.inner_radius = radius - 0.24
	# Bright radial marks distinguish hostile circles from expanding friendly effects.
	var ink := CharacterModel.overlay_mat(Color("fff3c4"))
	ink.render_priority = 11
	for i in 12:
		var tick := MeshInstance3D.new()
		var mark := BoxMesh.new()
		mark.size = Vector3(0.38, 0.04, 0.14)
		tick.mesh = mark
		tick.material_override = ink
		tick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tick.rotation.y = TAU * i / 12
		tick.position = Vector3.RIGHT.rotated(Vector3.UP, tick.rotation.y) * (radius - 0.2)
		mi.add_child(tick)
	edge.outer_radius = radius
	edge.rings = 56
	edge.ring_segments = 5
	for moving in [false, true]:
		var ring := MeshInstance3D.new()
		ring.mesh = edge
		ring.material_override = CharacterModel.overlay_mat(Color(1, 0.8, 0.35) if moving else Color(1, 0.08, 0.12), 0.95)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(ring)
		if moving:
			ring.scale = Vector3(0.1, 1, 0.1)
			ring.create_tween().tween_property(ring, "scale", Vector3.ONE, duration)
	var tw := mi.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.6, duration)
	tw.tween_callback(mi.queue_free)


func _group_hit(pos: Vector3, amount: float, big: bool) -> bool:
	for group in hit_groups:
		if group.big != big or time_alive - group.start > 0.18:
			continue
		if pos.distance_squared_to(group.origin) < 4.0:
			group.total += amount
			group.count += 1
			group.label.text = "%d (%d)" % [roundi(group.total), group.count]
			return true
	return false


## Returns the label, or null when the hit joined a nearby group.
func show_damage(pos: Vector3, amount: float, big: bool = false, text: String = "") -> Label3D:
	if text.is_empty() and _group_hit(pos, amount, big):
		return null
	var l: Label3D
	if spare_labels.is_empty():
		l = Label3D.new()
		add_child(l)
	else:
		l = spare_labels.pop_back()
		l.visible = true
	l.scale = Vector3.ONE
	var group := {"start": time_alive, "origin": pos, "total": amount, "count": 1, "big": big, "label": l}
	if text.is_empty():
		hit_groups.append(group)
	l.text = text if text != "" else str(int(round(amount)))
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 80 if text != "" else (64 if big else 44)
	l.outline_size = 12
	l.pixel_size = 0.006
	l.modulate = Color(1.0, 0.9, 0.3) if big else Color(1, 1, 1)
	l.position = pos + Vector3.UP * (0.3 if big else 0.0)
	var tw := l.create_tween()
	tw.set_parallel(true)
	if big:
		l.scale = Vector3.ONE * 1.55
		tw.tween_property(l, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", l.position.y + (1.8 if big else 1.2), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.2)
	tw.chain().tween_callback(func() -> void:
		hit_groups.erase(group)
		if spare_labels.size() < 20:
			l.visible = false
			spare_labels.append(l)
		else:
			l.queue_free())
	return l
