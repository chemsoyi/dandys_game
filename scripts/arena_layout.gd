extends RefCounted
## Each map's own arrangement of raised ground and its landmark, so stages differ in how you move
## and where you are, not only in colour. Sunny Garden keeps its random scatter.
##
## A plan entry: {"pos": Vector3, "r": top radius, "h": height, "terrace": bool}.
## Terraces get a wide low landing around a moving column; plain entries are solid pillars.

const CharacterModel := preload("res://scripts/character_model.gd")

## Landmarks stand on the island's far rim (north, straight ahead of the starting camera), just
## outside the play area. The follow camera looks down steeply, so further out they'd be off screen.
const LANDMARK_DISTANCE := 30.0


static func plan(theme: String) -> Array:
	match theme:
		"frost":
			return _staircase()
		"desert":
			return _basin()
		"night":
			return _grove()
		"volcano":
			return _channels()
		"core":
			return _core_ring()
	return []


## Where the map's own hazard pools go (empty = scatter at random).
static func pools(theme: String) -> Array:
	if theme == "volcano":
		return [Vector3(-9.0, 0.0, -2.0), Vector3(9.0, 0.0, -2.0)]
	return []


## Frosty Peaks: an icy staircase climbing around the north side, each step higher than the last.
static func _staircase() -> Array:
	var steps: Array = []
	for i in 6:
		var a := deg_to_rad(200.0 + i * 28.0)
		steps.append({"pos": Vector3(cos(a), 0.0, sin(a)) * 12.5, "r": 1.6, "h": 0.9 + i * 0.42, "terrace": false})
	return steps


## Sunset Dunes: low sandstone ridges ring an open basin, with gaps to run through.
static func _basin() -> Array:
	var ridges: Array = []
	for i in 5:
		var a := TAU * (i + 0.5) / 5.0
		ridges.append({"pos": Vector3(cos(a), 0.0, sin(a)) * 16.0, "r": 2.6, "h": 0.8, "terrace": false})
	return ridges


## Moonlit Grove: one great moon stump to climb north of the start, and three stones round the edge.
static func _grove() -> Array:
	var spots: Array = [{"pos": Vector3(0.0, 0.0, -8.0), "r": 2.3, "h": 3.2, "terrace": false}]
	for i in 3:
		var a := TAU * i / 3.0 + PI / 6.0
		spots.append({"pos": Vector3(cos(a), 0.0, sin(a)) * 17.0, "r": 1.2, "h": 1.5, "terrace": false})
	return spots


## Ember Volcano: two lava pools, each ringed by three rocks, make two loops to run around.
static func _channels() -> Array:
	var rocks: Array = []
	for pool: Vector3 in pools("volcano"):
		for i in 3:
			var a := TAU * i / 3.0 + (0.0 if pool.x < 0.0 else PI / 3.0)
			rocks.append({"pos": pool + Vector3(cos(a), 0.0, sin(a)) * 5.2, "r": 1.2, "h": 1.6, "terrace": false})
	return rocks


## Blight Core: a ring of tall formations around an open centre, under the floating core.
static func _core_ring() -> Array:
	var ring: Array = []
	for i in 6:
		var a := TAU * i / 6.0
		ring.append({"pos": Vector3(cos(a), 0.0, sin(a)) * 10.0, "r": 1.4, "h": 2.0 if i % 2 == 0 else 3.0, "terrace": i % 2 == 0})
	return ring


## A big shape that tells you which way you are facing. Returns it (or null for Sunny Garden,
## whose windmills already do that job).
static func add_landmark(parent: Node3D, theme: String, th: Dictionary) -> Node3D:
	if plan(theme).is_empty():
		return null
	var mark := Node3D.new()
	mark.name = "Landmark"
	parent.add_child(mark)
	mark.position = Vector3(0.0, 0.0, -LANDMARK_DISTANCE)
	var stone: Color = th["pillar"]
	var trim: Color = th["pillar_top"]
	match theme:
		"frost":
			CharacterModel.cone(mark, 2.6, 13.0, stone.lightened(0.25), Vector3.UP * 6.5, Vector3.ZERO, 0.25)
			CharacterModel.cone(mark, 1.7, 8.5, trim, Vector3(-3.2, 4.25, 1.0), Vector3(0, 0, 0.12), 0.25)
			CharacterModel.cone(mark, 1.4, 6.5, stone.lightened(0.4), Vector3(3.0, 3.25, 0.6), Vector3(0, 0, -0.1), 0.25)
		"desert":
			CharacterModel.box(mark, Vector3(1.8, 7.5, 1.8), stone, Vector3(-3.8, 3.75, 0.0))
			CharacterModel.box(mark, Vector3(1.8, 7.5, 1.8), stone, Vector3(3.8, 3.75, 0.0))
			CharacterModel.box(mark, Vector3(9.8, 1.7, 2.0), trim, Vector3(0.0, 8.3, 0.0))
		"night":
			CharacterModel.cylinder(mark, 1.3, 8.0, Color(0.85, 0.9, 1.0), Vector3.UP * 4.0)
			CharacterModel.sphere(mark, 4.2, Color(0.35, 0.85, 1.0), Vector3.UP * 8.6, Vector3(1.0, 0.42, 1.0), 1.2)
			for i in 6:
				var a := TAU * i / 6.0
				CharacterModel.sphere(mark, 0.55, Color(0.9, 1.0, 1.0), Vector3(cos(a) * 3.2, 10.3, sin(a) * 3.2), Vector3.ONE, 2.0)
		"volcano":
			CharacterModel.cone(mark, 5.0, 9.0, stone.darkened(0.1), Vector3.UP * 4.5)
			CharacterModel.sphere(mark, 1.6, Color(1.0, 0.45, 0.1), Vector3.UP * 8.7, Vector3(1.0, 0.5, 1.0), 3.0)
		"core":
			# Floats over the open centre of the arena, below the camera, so it is on screen from everywhere.
			mark.position = Vector3(0.0, 5.5, 0.0)
			var crystal := Node3D.new()
			mark.add_child(crystal)
			CharacterModel.box(crystal, Vector3(2.2, 4.4, 2.2), Color(1.0, 0.35, 0.75), Vector3.ZERO, Vector3(PI / 4.0, 0.0, PI / 4.0), 1.6)
			CharacterModel.sphere(crystal, 1.0, Color(1.0, 0.85, 0.95), Vector3.ZERO, Vector3.ONE, 3.0)
			crystal.create_tween().set_loops().tween_property(crystal, "rotation:y", TAU, 10.0).as_relative()
	if theme != "core":
		mark.add_to_group("tall_props")
	return mark
