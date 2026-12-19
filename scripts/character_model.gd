class_name CharacterModel
extends RefCounted
## Builds chunky, toy-like 3D models for the guardians and the Blight from primitive meshes.
## Every model faces +Z and has a child named "Body" that scripts animate.


static func mat(color: Color, glow: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = 0.5
	# Rim light gives every rounded shape a bright edge, so models read as 3D.
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.4
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## Shared resources: identical parts reuse one mesh and one material, which keeps
## draw-call cost down when 150+ enemies are on screen.
static var _mat_cache := {}
static var _mesh_cache := {}


static func shared_mat(color: Color, glow: float, alpha: float) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [color.to_html(), glow, alpha]
	if not _mat_cache.has(key):
		_mat_cache[key] = mat(color, glow, alpha)
		_shared_mats[_mat_cache[key]] = true
	return _mat_cache[key]


static func _cached_mesh(key: String, mesh: Mesh) -> Mesh:
	if not _mesh_cache.has(key):
		_mesh_cache[key] = mesh
	return _mesh_cache[key]


static func _add(parent: Node3D, mesh: Mesh, color: Color, pos: Vector3, scl: Vector3, rot: Vector3, glow: float, alpha: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = shared_mat(color, glow, alpha)
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	# Tiny details (eyes, petals, spikes) don't need their own shadows.
	var extent := mesh.get_aabb().size * scl.abs()
	if maxf(extent.x, maxf(extent.y, extent.z)) < 0.45 or alpha < 1.0:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func sphere(parent: Node3D, r: float, color: Color, pos: Vector3, scl: Vector3 = Vector3.ONE, glow: float = 0.0, alpha: float = 1.0) -> MeshInstance3D:
	# One unit sphere shared by everything; size comes from the node's scale.
	var m: Mesh = _mesh_cache.get("sphere")
	if m == null:
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 16
		sm.rings = 8
		m = _cached_mesh("sphere", sm)
	return _add(parent, m, color, pos, scl * r, Vector3.ZERO, glow, alpha)


static func cone(parent: Node3D, r: float, h: float, color: Color, pos: Vector3, rot: Vector3 = Vector3.ZERO, glow: float = 0.0) -> MeshInstance3D:
	var m: Mesh = _mesh_cache.get("cone")
	if m == null:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 1.0
		cm.height = 1.0
		cm.radial_segments = 10
		cm.rings = 1
		m = _cached_mesh("cone", cm)
	return _add(parent, m, color, pos, Vector3(r, h, r), rot, glow, 1.0)


static func cylinder(parent: Node3D, r: float, h: float, color: Color, pos: Vector3, rot: Vector3 = Vector3.ZERO, glow: float = 0.0) -> MeshInstance3D:
	var m: Mesh = _mesh_cache.get("cylinder")
	if m == null:
		var cm := CylinderMesh.new()
		cm.top_radius = 1.0
		cm.bottom_radius = 1.0
		cm.height = 1.0
		cm.radial_segments = 16
		cm.rings = 1
		m = _cached_mesh("cylinder", cm)
	return _add(parent, m, color, pos, Vector3(r, h, r), rot, glow, 1.0)


static func box(parent: Node3D, size: Vector3, color: Color, pos: Vector3, rot: Vector3 = Vector3.ZERO, glow: float = 0.0) -> MeshInstance3D:
	var m: Mesh = _mesh_cache.get("box")
	if m == null:
		m = _cached_mesh("box", BoxMesh.new())
	return _add(parent, m, color, pos, size, rot, glow, 1.0)


## Two big cartoon eyes (white, pupil, highlight). Angry adds slanted brows.
static func face(parent: Node3D, center: Vector3, spacing: float, size: float, angry: bool = false) -> void:
	for side: float in [-1.0, 1.0]:
		var p := center + Vector3(side * spacing, 0.0, 0.0)
		sphere(parent, size, Color(1, 1, 1), p, Vector3(1.0, 1.1, 0.6))
		sphere(parent, size * 0.6, Color(0.06, 0.05, 0.1), p + Vector3(0.0, -size * 0.05, size * 0.38), Vector3(1.0, 1.1, 0.6))
		sphere(parent, size * 0.2, Color(1, 1, 1), p + Vector3(size * 0.2, size * 0.25, size * 0.62), Vector3.ONE, 0.6)
		if angry:
			box(parent, Vector3(size * 1.7, size * 0.35, size * 0.3), Color(0.12, 0.04, 0.1),
				p + Vector3(0.0, size * 1.1, size * 0.4), Vector3(0.0, 0.0, side * 0.45))


## An empty node to hang moving parts from (legs, arms, wings...). Children are placed
## relative to `pos`, which is the joint the part swings around.
static func pivot(parent: Node3D, pname: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = pname
	n.position = pos
	parent.add_child(n)
	return n


static func _new_root() -> Array:
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	return [root, body]


# ---------------------------------------------------------------- guardians

static func build_hero(id: String) -> Node3D:
	var parts := _new_root()
	var root: Node3D = parts[0]
	var body: Node3D = parts[1]
	match id:
		"thistle":
			_thistle(body)
		"glim":
			_glim(body)
		"cobble":
			_cobble(body)
		"puffcap":
			_puffcap(body)
		"zephyr":
			_zephyr(body)
		"prickle":
			_prickle(body)
		"buzzby":
			_buzzby(body)
		"sprig":
			_sprig(body)
		"gourdon":
			_gourdon(body)
		"wriggle":
			_wriggle(body)
		"munch":
			_munch(body)
		"plume":
			_plume(body)
		_:
			_lilypip(body)
	return root


## Thistle bud: a round green head of overlapping spiny bracts, crowned with a
## shaggy purple brush of florets, on spiky leaves.
static func _thistle(b: Node3D) -> void:
	var purple := Color(0.62, 0.3, 0.85)
	var pink := Color(0.85, 0.5, 1.0)
	var green := Color(0.4, 0.62, 0.3)
	var spine := Color(0.95, 0.95, 0.8)
	# Spiny leaves at the base, with feet peeking out.
	for side: float in [-1.0, 1.0]:
		sphere(b, 0.13, green.darkened(0.2), Vector3(side * 0.18, 0.08, 0.1), Vector3(1.0, 0.6, 1.3))
	var leaves: Array = []
	for i in 5:
		var piv := Node3D.new()
		piv.position = Vector3(0, 0.06, 0)
		piv.rotation.y = TAU * i / 5.0 + 0.6
		b.add_child(piv)
		leaves.append(piv)
		sphere(piv, 0.3, green.darkened(0.1), Vector3(0.36, 0.0, 0.0), Vector3(1.0, 0.1, 0.3))
		for k in 3:
			for side: float in [-1.0, 1.0]:
				cone(piv, 0.03, 0.12, spine, Vector3(0.2 + k * 0.15, 0.02, side * 0.1), Vector3(side * 1.4, 0, 0))
	# The bud: a green globe covered in rows of pointed bracts, each ending in a spine.
	var c := Vector3(0, 0.62, 0)
	var radius := 0.42
	sphere(b, radius, green, c, Vector3(1.0, 1.05, 1.0))
	var row := 0
	for e: float in [-0.75, -0.35, 0.05, 0.45, 0.8]:
		var n := 12 if absf(e) < 0.6 else 8
		for i in n:
			var a := TAU * (i + 0.5 * (row % 2)) / n
			# Local +X maps to (cos a, 0, -sin a); keep the front clear for the face.
			if -sin(a) > 0.55 and e > -0.5 and e < 0.6:
				continue
			var piv := Node3D.new()
			piv.position = c
			piv.rotation.y = a
			b.add_child(piv)
			var nrm := Vector2(cos(e), sin(e))
			var dir := Vector2(-sin(e), cos(e)) + nrm * 0.6
			dir = dir.normalized()
			var tilt := -atan2(dir.x, dir.y)
			var p := Vector3(nrm.x * radius, nrm.y * radius * 1.05, 0.0)
			var col := green.lightened(0.08) if row % 2 == 0 else green.darkened(0.05)
			cone(piv, 0.085, 0.22, col, p + Vector3(dir.x, dir.y, 0) * 0.06, Vector3(0, 0, tilt))
			cone(piv, 0.016, 0.14, spine, p + Vector3(dir.x, dir.y, 0) * 0.22, Vector3(0, 0, tilt))
		row += 1
	# Shaggy purple brush of florets bursting from the top.
	var top := c + Vector3(0, radius * 0.95, 0)
	sphere(b, 0.34, purple.darkened(0.1), top, Vector3(1.0, 0.45, 1.0))
	var m := 44
	for i in m:
		var tilt := sqrt(float(i) / m) * 1.0
		var a := i * 2.39996
		var piv := Node3D.new()
		piv.position = top
		piv.rotation.y = a
		b.add_child(piv)
		var len := 0.6 - tilt * 0.18
		var d := Vector3(sin(tilt), cos(tilt), 0)
		var col := pink if i % 3 == 0 else purple
		cylinder(piv, 0.035, len, col, d * len * 0.5, Vector3(0, 0, -tilt))
		sphere(piv, 0.05, pink.lightened(0.15), d * len, Vector3.ONE, 0.3)
	# Leafy arms with spines (they flutter in the breeze).
	for side: float in [-1.0, 1.0]:
		var arm := pivot(b, "ArmL" if side < 0.0 else "ArmR", Vector3(side * 0.38, 0.57, 0.05))
		sphere(arm, 0.15, green, Vector3(side * 0.12, -0.02, 0.0), Vector3(0.6, 0.35, 1.1))
		cone(arm, 0.02, 0.12, spine, Vector3(side * 0.22, 0.03, 0.1), Vector3(0, 0, -side * 1.2))
	b.set_meta("leaves", leaves)
	face(b, c + Vector3(0, 0.05, radius - 0.02), 0.15, 0.11)
	sphere(b, 0.05, Color(0.2, 0.25, 0.1), c + Vector3(0, -0.13, radius + 0.01), Vector3(1.6, 0.6, 0.5))
	sphere(b, 0.055, Color(1.0, 0.6, 0.78), c + Vector3(-0.26, -0.07, radius - 0.08))
	sphere(b, 0.055, Color(1.0, 0.6, 0.78), c + Vector3(0.26, -0.07, radius - 0.08))


static func _glim(b: Node3D) -> void:
	var navy := Color(0.22, 0.27, 0.5)
	var glow := Color(1.0, 0.86, 0.3)
	b.position.y = 0.25
	sphere(b, 0.3, glow, Vector3(0, 0.75, -0.32), Vector3(1.0, 1.0, 1.25), 2.5)
	sphere(b, 0.24, navy, Vector3(0, 0.85, 0))
	sphere(b, 0.36, navy.lightened(0.18), Vector3(0, 1.15, 0.12))
	for side: float in [-1.0, 1.0]:
		var wing := sphere(b, 0.34, Color(0.75, 0.95, 1.0), Vector3(side * 0.32, 1.22, -0.2), Vector3(0.18, 0.55, 1.0), 0.3, 0.45)
		wing.name = "WingL" if side < 0.0 else "WingR"
		cylinder(b, 0.022, 0.4, navy, Vector3(side * 0.13, 1.6, 0.15), Vector3(0.0, 0.0, -side * 0.35))
		sphere(b, 0.06, glow, Vector3(side * 0.2, 1.79, 0.15), Vector3.ONE, 2.0)
		cylinder(b, 0.03, 0.3, navy, Vector3(side * 0.1, 0.55, 0.05))
	face(b, Vector3(0, 1.18, 0.44), 0.14, 0.11)
	sphere(b, 0.05, Color(0.1, 0.05, 0.2), Vector3(0, 1.0, 0.46), Vector3(1.6, 0.6, 0.5))


## A smooth, round river pebble with a soft blanket of moss draped over its top.
static func _cobble(b: Node3D) -> void:
	var stone := Color(0.62, 0.63, 0.66)
	var moss := Color(0.38, 0.66, 0.26)
	# Little pebble feet and hands, on joints so they can swing.
	for side: float in [-1.0, 1.0]:
		var leg := pivot(b, "LegL" if side < 0.0 else "LegR", Vector3(side * 0.3, 0.32, 0.06))
		sphere(leg, 0.16, stone.darkened(0.18), Vector3(0, -0.24, 0.06), Vector3(1.2, 0.6, 1.3))
		var arm := pivot(b, "ArmL" if side < 0.0 else "ArmR", Vector3(side * 0.7, 0.6, 0.06))
		sphere(arm, 0.15, stone.darkened(0.08), Vector3(side * 0.1, -0.18, 0.02), Vector3(1.0, 0.8, 1.0))
	# The pebble itself: wide, low and smooth.
	var c := Vector3(0, 0.55, 0)
	sphere(b, 0.62, stone, c, Vector3(1.25, 0.8, 1.05))
	# Speckles and a pale band, like a real river stone.
	for s in [Vector3(0.45, 0.42, 0.45), Vector3(-0.5, 0.35, 0.42), Vector3(0.62, 0.62, 0.2),
			Vector3(-0.66, 0.55, 0.05), Vector3(0.3, 0.2, 0.52), Vector3(-0.2, 0.18, 0.56)]:
		sphere(b, 0.045, stone.darkened(0.3), s, Vector3(1.0, 0.7, 0.5))
	sphere(b, 0.63, stone.lightened(0.18), c + Vector3(0, -0.12, 0), Vector3(1.24, 0.06, 1.04))
	# Moss: a thick cushion on top, with clumps spilling down the sides and back.
	sphere(b, 0.56, moss, Vector3(0, 0.94, -0.04), Vector3(1.12, 0.36, 0.98))
	sphere(b, 0.38, moss.lightened(0.1), Vector3(-0.12, 1.04, -0.05), Vector3(1.1, 0.4, 1.0))
	for i in 9:
		var a := TAU * i / 9.0 + 0.2
		if sin(a) > 0.6:
			continue  # keep the front clear for the face
		var r := 0.16 + 0.04 * float(i % 3)
		var col := moss.darkened(0.1) if i % 2 == 0 else moss.lightened(0.05)
		sphere(b, r, col, Vector3(cos(a) * 0.62, 0.8 - 0.06 * float(i % 2), sin(a) * 0.5), Vector3(1.0, 0.65, 1.0))
	# A few tufts, a clover sprout and a tiny flower growing out of the moss.
	for t in [Vector3(0.3, 1.12, 0.1), Vector3(-0.35, 1.1, -0.2), Vector3(0.05, 1.15, -0.3)]:
		sphere(b, 0.08, moss.lightened(0.2), t, Vector3(1.0, 0.8, 1.0))
	cylinder(b, 0.02, 0.26, Color(0.3, 0.55, 0.22), Vector3(-0.2, 1.24, 0.05))
	for side: float in [-1.0, 1.0]:
		sphere(b, 0.08, Color(0.42, 0.75, 0.3), Vector3(-0.2 + side * 0.08, 1.38, 0.05), Vector3(1.0, 0.3, 0.8))
	cylinder(b, 0.015, 0.18, Color(0.3, 0.55, 0.22), Vector3(0.28, 1.2, -0.08))
	sphere(b, 0.07, Color(1.0, 0.95, 0.98), Vector3(0.28, 1.3, -0.08), Vector3(1.0, 0.5, 1.0), 0.2)
	sphere(b, 0.03, Color(1.0, 0.85, 0.3), Vector3(0.28, 1.33, -0.08))
	face(b, Vector3(0, 0.68, 0.58), 0.2, 0.12)
	sphere(b, 0.05, Color(0.2, 0.18, 0.2), Vector3(0, 0.5, 0.64), Vector3(2.0, 0.5, 0.5))
	sphere(b, 0.06, Color(0.95, 0.6, 0.65), Vector3(-0.33, 0.55, 0.55))
	sphere(b, 0.06, Color(0.95, 0.6, 0.65), Vector3(0.33, 0.55, 0.55))


static func _lilypip(b: Node3D) -> void:
	var green := Color(0.36, 0.8, 0.42)
	var belly := Color(0.88, 0.96, 0.7)
	for side: float in [-1.0, 1.0]:
		sphere(b, 0.2, green.darkened(0.1), Vector3(side * 0.38, 0.2, -0.12), Vector3(0.9, 0.6, 1.4))
		sphere(b, 0.1, green.darkened(0.1), Vector3(side * 0.22, 0.07, 0.32), Vector3(1.3, 0.5, 1.3))
		sphere(b, 0.2, green, Vector3(side * 0.23, 0.9, 0.1))
		sphere(b, 0.06, Color(1.0, 0.55, 0.65), Vector3(side * 0.34, 0.6, 0.36))
	sphere(b, 0.5, green, Vector3(0, 0.5, 0), Vector3(1.12, 0.82, 1.0))
	# Named so the gulp animation can bulge the belly and open the mouth.
	sphere(b, 0.38, belly, Vector3(0, 0.42, 0.2), Vector3(1.0, 0.8, 0.6)).name = "Belly"
	face(b, Vector3(0, 0.93, 0.25), 0.23, 0.13)
	sphere(b, 0.07, Color(0.3, 0.1, 0.15), Vector3(0, 0.66, 0.47), Vector3(3.0, 0.5, 0.4)).name = "Mouth"
	cylinder(b, 0.24, 0.04, Color(0.2, 0.55, 0.3), Vector3(0, 1.02, -0.08), Vector3(0.25, 0.0, 0.0))
	sphere(b, 0.08, Color(1.0, 0.6, 0.8), Vector3(0.05, 1.08, -0.08), Vector3.ONE, 0.3)


# ---------------------------------------------------------------- the Blight

static func torus(parent: Node3D, radius: float, color: Color, pos: Vector3, glow: float = 1.0, alpha: float = 0.8) -> MeshInstance3D:
	var m: Mesh = _mesh_cache.get("torus")
	if m == null:
		var tm := TorusMesh.new()
		tm.inner_radius = 0.82
		tm.outer_radius = 1.0
		tm.rings = 40
		tm.ring_segments = 6
		m = _cached_mesh("torus", tm)
	return _add(parent, m, color, pos, Vector3(radius, radius * 0.6, radius), Vector3.ZERO, glow, alpha)


## Bright, unlit material drawn on top of everything (player marker, jump guide).
static func overlay_mat(color: Color, alpha: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = 10
	return m


## merge bakes the loose parts of a regular enemy together (see _merge_parts); the
## cover render turns it off so it can smooth each part.
static func build_enemy(kind: String, r: float, merge: bool = true) -> Node3D:
	var parts := _new_root()
	var root: Node3D = parts[0]
	var b: Node3D = parts[1]
	match kind:
		"slime":
			_blightling(b, r)
		"runner":
			_thorn_beetle(b, r)
		"spitter":
			_spore_spitter(b, r)
		"brute":
			_bramble_ogre(b, r)
			torus(root, r * 1.5, Color(0.55, 1.0, 0.25), Vector3(0, 0.05, 0), 1.6, 0.75).name = "Aura"
		"bomber":
			_puffbomb(b, r)
		"shielder":
			_barkback(b, r)
		"wisp":
			_gloomwisp(b, r)
		"splitter":
			_gloop(b, r)
		"burrower":
			_sand_burrower(b, r)
			_burrow_mound(root, r)
		"pylon":
			_blight_pylon(b, r)
			torus(root, r * 1.6, Color(0.8, 0.35, 1.0), Vector3(0, 0.05, 0), 1.8, 0.7).name = "Aura"
		"boss":
			_rot_king(b, r)
			torus(root, r * 1.8, Color(1.0, 0.2, 0.3), Vector3(0, 0.06, 0), 2.0, 0.8).name = "Aura"
			_add_spores(root, r)
			_boss_tag(root, r, "boss", Color(1.0, 0.45, 0.45))
		"golem":
			_frost_golem(b, r)
			torus(root, r * 1.8, Color(0.4, 0.85, 1.0), Vector3(0, 0.06, 0), 2.0, 0.8).name = "Aura"
			_boss_tag(root, r, "golem", Color(0.6, 0.9, 1.0))
		"scorpion", "moth", "eye":
			var tint: Color = {"scorpion": Color("ffb849"), "moth": Color("82ffd5"), "eye": Color("ff4981")}[kind]
			match kind:
				"scorpion":
					_dune_scorpion(b, r)
				"moth":
					_luna_moth(b, r)
				"eye":
					_blight_eye(b, r)
			torus(root, r * 1.8, tint, Vector3(0, 0.06, 0), 2.0, 0.8).name = "Aura"
			_boss_tag(root, r, kind, tint)
		"beetle":
			_magma_beetle(b, r)
			torus(root, r * 1.8, Color(1.0, 0.55, 0.1), Vector3(0, 0.06, 0), 2.0, 0.8).name = "Aura"
			_boss_tag(root, r, "beetle", Color(1.0, 0.65, 0.3))
	# Bosses stay as separate parts: there is only one at a time, and it fades when it
	# blocks the view, which one self-overlapping merged mesh cannot draw in order.
	if merge and root.get_node_or_null("Tag") == null:
		_merge_parts(b, "%s|%.3f" % [kind, r])
	return root


## Merged enemy bodies, keyed by kind and size: Array of [mesh, casts_shadow].
static var _merged_cache := {}
static var _vertex_color_mat: StandardMaterial3D
## Materials made by shared_mat: the only ones a merge can rebuild exactly (colour and glow).
static var _shared_mats := {}
## Scenery is merged per square of this many metres, so off-screen squares are still skipped.
const SCENERY_CELL := 16.0


## Bakes a body's loose parts into at most two meshes (shadow casters and the rest).
## Each part used to cost its own draw call, its outline and its shadow, so a crowd of
## 80 enemies sent thousands of draw calls and stalled weaker GPUs and browsers.
## Named parts stay separate because scripts animate them, and see-through parts stay
## separate so Godot can still sort them back to front. An empty key skips the cache, for
## one-off scenery.
## Bakes the static scenery under `node` (grass tufts, stones, trees) into a few meshes:
## a map has 700+ such parts, far too many draw calls for tablets and phones.
static func merge_scenery(node: Node3D) -> void:
	var parts: Array[MeshInstance3D] = []
	var xforms: Array[Transform3D] = []
	_collect_parts(node, Transform3D.IDENTITY, parts, xforms)
	var cells := {}  # Vector2i -> part indexes
	for i in parts.size():
		var at := xforms[i].origin
		var cell := Vector2i(floori(at.x / SCENERY_CELL), floori(at.z / SCENERY_CELL))
		if not cells.has(cell):
			cells[cell] = []
		(cells[cell] as Array).append(i)
	var source_arrays := {}
	for cell: Vector2i in cells:
		var picked: Array[MeshInstance3D] = []
		var picked_xforms: Array[Transform3D] = []
		for i: int in cells[cell]:
			picked.append(parts[i])
			picked_xforms.append(xforms[i])
		_replace_parts(node, picked, _bake(picked, picked_xforms, source_arrays), "_%d_%d" % [cell.x, cell.y])
	_drop_empty_groups(node)


static func _merge_parts(body: Node3D, key: String) -> void:
	var parts: Array[MeshInstance3D] = []
	var xforms: Array[Transform3D] = []
	_collect_parts(body, Transform3D.IDENTITY, parts, xforms)
	if parts.size() < 2:
		return
	if not _merged_cache.has(key):
		_merged_cache[key] = _bake(parts, xforms, {})
	_replace_parts(body, parts, _merged_cache[key])
	_drop_empty_groups(body)


## Swaps the loose parts for the baked meshes (an Array of [mesh, casts_shadow]). The suffix
## keeps names unique, since Godot would rename a clash to an unnamed-looking "@" name.
static func _replace_parts(body: Node3D, parts: Array[MeshInstance3D], baked: Array, suffix: String = "") -> void:
	for mi in parts:
		mi.get_parent().remove_child(mi)
		mi.free()
	for entry: Array in baked:
		var merged := MeshInstance3D.new()
		merged.name = ("MergedParts" if entry[1] else "MergedDetails") + suffix
		merged.mesh = entry[0]
		if not entry[1]:
			merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(merged)


## Unnamed leaf meshes under the body, through unnamed plain groups, with their transform
## relative to the body. Nodes in a scene group (fading windmills, landmarks) are skipped.
static func _collect_parts(node: Node3D, xform: Transform3D, parts: Array[MeshInstance3D], xforms: Array[Transform3D]) -> void:
	for c in node.get_children():
		if not String(c.name).begins_with("@") or not c.get_groups().is_empty():
			continue
		if c is MeshInstance3D and c.get_child_count() == 0 and (c as MeshInstance3D).mesh != null \
				and (c as MeshInstance3D).mesh.get_surface_count() == 1 and _mergeable((c as MeshInstance3D).material_override) \
				and _has_normals((c as MeshInstance3D).mesh):
			parts.append(c)
			xforms.append(xform * (c as Node3D).transform)
		elif c.get_class() == "Node3D":
			_collect_parts(c, xform * (c as Node3D).transform, parts, xforms)


## Primitive shapes always have normals; a hand-built mesh (the horizon) may not.
static func _has_normals(mesh: Mesh) -> bool:
	return mesh is PrimitiveMesh or (mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_NORMAL != 0)


## Opaque and made by shared_mat: see-through parts must stay sortable, and a custom
## material has settings (shading, textures) a vertex-coloured merge would lose.
static func _mergeable(m: Material) -> bool:
	return _shared_mats.has(m) and (m as StandardMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED


static func _drop_empty_groups(node: Node) -> void:
	for c in node.get_children():
		if c.get_class() == "Node3D" and String(c.name).begins_with("@") and c.get_groups().is_empty():
			_drop_empty_groups(c)
			if c.get_child_count() == 0:
				node.remove_child(c)
				c.free()


## Plain parts share one vertex-coloured surface; glowing parts get one surface per
## material, since their emission lives in the material.
## source_arrays caches each shared source mesh's data, so it is read only once.
static func _bake(parts: Array[MeshInstance3D], xforms: Array[Transform3D], source_arrays: Dictionary) -> Array:
	var groups := {}  # [casts_shadow, material or null] -> Array of part indexes
	for i in parts.size():
		var m := parts[i].material_override as StandardMaterial3D
		var plain := not m.emission_enabled
		var gkey := [parts[i].cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, null if plain else m]
		if not groups.has(gkey):
			groups[gkey] = []
		(groups[gkey] as Array).append(i)
	var result := []
	for shadow: bool in [true, false]:
		var mesh := ArrayMesh.new()
		for gkey: Array in groups:
			if gkey[0] != shadow:
				continue
			var arrays := _join(parts, xforms, groups[gkey], gkey[1] == null, source_arrays)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var surface_mat: Material = _vertex_colors() if gkey[1] == null else gkey[1]
			mesh.surface_set_material(mesh.get_surface_count() - 1, surface_mat)
		if mesh.get_surface_count() > 0:
			result.append([mesh, shadow])
	return result


static func _join(parts: Array[MeshInstance3D], xforms: Array[Transform3D], picks: Array, colored: bool, source_arrays: Dictionary) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i: int in picks:
		var mesh := parts[i].mesh
		if not source_arrays.has(mesh):
			source_arrays[mesh] = mesh.surface_get_arrays(0)
		var src: Array = source_arrays[mesh]
		var x := xforms[i]
		var nbasis := x.basis.inverse().transposed()
		var base := verts.size()
		var pv: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
		var color := (parts[i].material_override as StandardMaterial3D).albedo_color
		# Whole-array transforms run in the engine; only the normals need a GDScript pass.
		verts.append_array(x * pv)
		var tn: PackedVector3Array = Transform3D(nbasis, Vector3.ZERO) * pn
		for v in tn.size():
			tn[v] = tn[v].normalized()
		normals.append_array(tn)
		if colored:
			var fill := PackedColorArray()
			fill.resize(pv.size())
			fill.fill(color)
			colors.append_array(fill)
		var idx: PackedInt32Array = src[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			idx = PackedInt32Array(range(pv.size()))
		# A mirrored part turns its triangles inside out; flip them back.
		var mirrored := x.basis.determinant() < 0.0
		var first := indices.size()
		indices.resize(first + idx.size())
		for t in range(0, idx.size(), 3):
			indices[first + t] = base + idx[t]
			indices[first + t + 1] = base + (idx[t + 2] if mirrored else idx[t + 1])
			indices[first + t + 2] = base + (idx[t + 1] if mirrored else idx[t + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	if colored:
		arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


static func _vertex_colors() -> StandardMaterial3D:
	if _vertex_color_mat == null:
		_vertex_color_mat = mat(Color.WHITE)
		_vertex_color_mat.vertex_color_use_as_albedo = true
		_vertex_color_mat.vertex_color_is_srgb = true
	return _vertex_color_mat


## Sand Burrower: a squat, sandy mole-beetle with digging claws and a spiked back.
static func _sand_burrower(b: Node3D, r: float) -> void:
	var shell := Color(0.78, 0.58, 0.32)
	sphere(b, r, shell.darkened(0.25), Vector3(0, r * 0.35, 0), Vector3(1.25, 0.45, 1.35))
	sphere(b, r, shell, Vector3(0, r * 0.75, -r * 0.1), Vector3(1.05, 0.75, 1.15))
	for i in 3:
		cone(b, r * 0.16, r * 0.45, Color(0.35, 0.22, 0.12), Vector3(0, r * 1.35, -r * 0.45 + i * r * 0.35), Vector3(-0.3, 0, 0))
	for side: float in [-1.0, 1.0]:
		sphere(b, r * 0.3, Color(0.5, 0.34, 0.2), Vector3(side * r * 0.85, r * 0.35, r * 0.6), Vector3(1.0, 0.5, 1.3))
		for claw in 3:
			cone(b, r * 0.06, r * 0.3, Color(0.95, 0.9, 0.8), Vector3(side * r * (0.75 + claw * 0.12), r * 0.25, r * 0.95), Vector3(PI * 0.5, 0, 0))
	face(b, Vector3(0, r * 0.85, r * 0.85), r * 0.3, r * 0.2, true)


## The mound a burrowing Sand Burrower pushes along: a dirt hump with rocks and a crack.
static func _burrow_mound(root: Node3D, r: float) -> void:
	var mound := Node3D.new()
	mound.name = "Mound"
	root.add_child(mound)
	sphere(mound, r * 1.2, Color(0.62, 0.45, 0.26), Vector3(0, 0, 0), Vector3(1.2, 0.45, 1.2))
	sphere(mound, r * 0.7, Color(0.72, 0.55, 0.33), Vector3(0, r * 0.15, 0), Vector3(1.2, 0.5, 1.0))
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		sphere(mound, r * 0.22, Color(0.42, 0.33, 0.25), Vector3(cos(a) * r * 1.0, r * 0.1, sin(a) * r * 1.0), Vector3(1.0, 0.7, 1.0))
	cylinder(mound, r * 0.08, r * 0.05, Color(0.2, 0.12, 0.08), Vector3(0, r * 0.52, 0), Vector3(0, 0, PI * 0.5))


## Blight Pylon: a cracked violet crystal obelisk on a root-wrapped base, glowing at the seams.
static func _blight_pylon(b: Node3D, r: float) -> void:
	var stone := Color(0.25, 0.15, 0.3)
	var glow := Color(0.85, 0.4, 1.0)
	cylinder(b, r * 1.0, r * 0.5, stone, Vector3(0, r * 0.25, 0))
	for i in 5:
		var a := TAU * i / 5.0
		cylinder(b, r * 0.12, r * 0.9, Color(0.3, 0.2, 0.12), Vector3(cos(a) * r * 0.9, r * 0.35, sin(a) * r * 0.9), Vector3(0, 0, 0.5).rotated(Vector3.UP, a))
	cone(b, r * 0.6, r * 3.0, stone.lightened(0.1), Vector3(0, r * 1.9, 0))
	cone(b, r * 0.3, r * 2.2, glow, Vector3(0, r * 2.1, 0), Vector3.ZERO, 2.5)
	sphere(b, r * 0.35, glow, Vector3(0, r * 3.7, 0), Vector3.ONE, 3.0)
	torus(b, r * 0.7, glow, Vector3(0, r * 2.4, 0), 2.0, 0.8)


static func _boss_tag(root: Node3D, r: float, kind: String, color: Color) -> void:
	var tag := Label3D.new()
	tag.text = GameData.BOSS_NAMES[kind]
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	# Constant on-screen size, so the tag never fills the screen when the boss is close.
	tag.fixed_size = true
	tag.font_size = 40
	tag.outline_size = 14
	tag.outline_modulate = Color(0.04, 0.05, 0.12)
	tag.pixel_size = 0.0012
	tag.modulate = color
	tag.position = Vector3(0, r * 2.7, 0)
	tag.name = "Tag"
	root.add_child(tag)
	# Introduce the boss, then leave the name to the boss bar so it doesn't cover the fight.
	var fade := tag.create_tween().set_parallel()
	fade.tween_property(tag, "modulate:a", 0.0, 0.5).set_delay(2.0)
	fade.tween_property(tag, "outline_modulate:a", 0.0, 0.5).set_delay(2.0)
	fade.chain().tween_callback(tag.queue_free)


## Small blight slime: dark plum goo, glowing toxic drips, a wilted sprout and fangs.
static func _blightling(b: Node3D, r: float) -> void:
	var goo := Color(0.28, 0.2, 0.33)
	var toxic := Color(0.6, 0.9, 0.2)
	sphere(b, r, goo.darkened(0.2), Vector3(0, r * 0.18, 0), Vector3(1.25, 0.25, 1.25))
	sphere(b, r, goo, Vector3(0, r * 0.75, 0), Vector3(1.0, 0.82, 1.0))
	sphere(b, r * 0.18, toxic, Vector3(r * 0.75, r * 0.55, r * 0.3), Vector3(1.0, 1.6, 1.0), 1.2)
	sphere(b, r * 0.14, toxic, Vector3(-r * 0.7, r * 0.45, r * 0.45), Vector3(1.0, 1.7, 1.0), 1.2)
	sphere(b, r * 0.2, toxic, Vector3(r * 0.2, r * 1.3, -r * 0.3), Vector3.ONE, 1.0)
	cylinder(b, r * 0.05, r * 0.4, Color(0.35, 0.25, 0.15), Vector3(0, r * 1.5, 0), Vector3(0, 0, 0.4))
	sphere(b, r * 0.2, Color(0.4, 0.3, 0.15), Vector3(-r * 0.15, r * 1.72, 0), Vector3(1.4, 0.4, 0.8))
	face(b, Vector3(0, r * 1.0, r * 0.78), r * 0.3, r * 0.22, true)
	sphere(b, r * 0.2, Color(0.1, 0.03, 0.08), Vector3(0, r * 0.58, r * 0.84), Vector3(1.6, 0.6, 0.4))
	for side: float in [-1.0, 1.0]:
		cone(b, r * 0.06, r * 0.16, Color(1, 1, 0.95), Vector3(side * r * 0.14, r * 0.55, r * 0.9), Vector3(PI, 0, 0))


## Fast thorn beetle: split red shell, mandibles, six legs.
static func _thorn_beetle(b: Node3D, r: float) -> void:
	var shell := Color(0.85, 0.25, 0.18)
	var dark := Color(0.18, 0.08, 0.08)
	for side: float in [-1.0, 1.0]:
		sphere(b, r, shell, Vector3(side * r * 0.42, r * 0.85, -r * 0.1), Vector3(0.55, 0.7, 1.15))
		cone(b, r * 0.1, r * 0.55, dark, Vector3(side * r * 0.25, r * 0.75, r * 1.2), Vector3(PI / 2.0, 0, -side * 0.5))
		for k in 3:
			var z := (k - 1) * r * 0.5
			cylinder(b, r * 0.06, r * 0.75, dark, Vector3(side * r * 0.75, r * 0.35, z), Vector3(0, 0, side * 1.0))
		sphere(b, r * 0.14, Color(1.0, 0.85, 0.3), Vector3(side * r * 0.42, r * 1.25, -r * 0.2), Vector3.ONE, 0.8)
	box(b, Vector3(r * 0.08, r * 0.5, r * 2.0), dark, Vector3(0, r * 1.15, -r * 0.1))
	sphere(b, r * 0.45, dark, Vector3(0, r * 0.75, r * 0.85))
	face(b, Vector3(0, r * 0.85, r * 1.15), r * 0.2, r * 0.15, true)


## Elite brute: bulky ogre with horns, thorny back, claws and glowing eyes.
static func _bramble_ogre(b: Node3D, r: float) -> void:
	var hide := Color(0.3, 0.13, 0.36)
	var thorn := Color(0.55, 0.75, 0.25)
	var bone := Color(0.95, 0.9, 0.78)
	sphere(b, r, hide, Vector3(0, r * 0.9, 0), Vector3(1.15, 0.95, 1.05))
	sphere(b, r * 0.65, hide.lightened(0.25), Vector3(0, r * 0.75, r * 0.45), Vector3(1.0, 0.9, 0.6))
	for side: float in [-1.0, 1.0]:
		cone(b, r * 0.2, r * 0.8, bone, Vector3(side * r * 0.55, r * 1.75, r * 0.1), Vector3(0.3, 0, -side * 0.7))
		sphere(b, r * 0.32, hide.darkened(0.1), Vector3(side * r * 1.05, r * 0.6, r * 0.3))
		for k in 3:
			cone(b, r * 0.06, r * 0.25, bone, Vector3(side * r * 1.05 + (k - 1) * r * 0.12, r * 0.4, r * 0.6), Vector3(PI / 2.0, 0, 0))
		sphere(b, r * 0.13, Color(1.0, 0.9, 0.2), Vector3(side * r * 0.3, r * 1.15, r * 0.78), Vector3(1.2, 0.8, 0.6), 2.5)
		box(b, Vector3(r * 0.4, r * 0.1, r * 0.1), Color(0.1, 0.03, 0.1), Vector3(side * r * 0.3, r * 1.32, r * 0.8), Vector3(0, 0, side * 0.4))
	for i in 7:
		var piv := Node3D.new()
		piv.position = Vector3(0, r * 1.2, -r * 0.3)
		piv.rotation.y = PI * 0.65 + PI * 0.7 * i / 6.0
		b.add_child(piv)
		cone(piv, r * 0.13, r * 0.55, thorn, Vector3(r * 0.75, 0.0, 0.0), Vector3(0.0, 0.0, -1.0))
	sphere(b, r * 0.22, Color(0.1, 0.03, 0.08), Vector3(0, r * 0.75, r * 0.95), Vector3(1.8, 0.5, 0.4))
	for side: float in [-1.0, 1.0]:
		cone(b, r * 0.07, r * 0.25, bone, Vector3(side * r * 0.25, r * 0.85, r * 1.0), Vector3.ZERO)


## The boss: a giant crowned toadstool king with a cape, claws and burning eyes.
static func _rot_king(b: Node3D, r: float) -> void:
	var stem := Color(0.9, 0.84, 0.72)
	var cap := Color(0.7, 0.1, 0.2)
	var gold := Color(1.0, 0.78, 0.2)
	var cape := Color(0.25, 0.08, 0.3)
	sphere(b, r * 1.0, cape, Vector3(0, r * 0.9, -r * 0.35), Vector3(1.05, 1.0, 0.45))
	cylinder(b, r * 0.58, r * 1.35, stem, Vector3(0, r * 0.68, 0))
	sphere(b, r * 0.62, stem.darkened(0.1), Vector3(0, r * 0.12, 0), Vector3(1.2, 0.3, 1.2))
	sphere(b, r * 1.25, cap, Vector3(0, r * 1.5, 0), Vector3(1.0, 0.55, 1.0))
	sphere(b, r * 1.1, cap.darkened(0.35), Vector3(0, r * 1.33, 0), Vector3(1.05, 0.15, 1.05))
	for i in 10:
		var a := TAU * i / 10.0
		var rr := r * (0.45 if i % 2 == 0 else 0.85)
		sphere(b, r * 0.15, Color(1, 0.96, 0.88), Vector3(cos(a) * rr, r * 1.78 - (rr - r * 0.45) * 0.35, sin(a) * rr), Vector3(1.0, 0.35, 1.0))
	cylinder(b, r * 0.4, r * 0.18, gold, Vector3(0, r * 2.15, 0), Vector3.ZERO, 0.6)
	for i in 6:
		var a := TAU * i / 6.0
		cone(b, r * 0.09, r * 0.38, gold, Vector3(cos(a) * r * 0.37, r * 2.4, sin(a) * r * 0.37), Vector3.ZERO, 0.6)
	sphere(b, r * 0.12, Color(0.3, 1.0, 0.9), Vector3(0, r * 2.2, r * 0.4), Vector3.ONE, 2.5)
	for side: float in [-1.0, 1.0]:
		sphere(b, r * 0.15, Color(1.0, 0.15, 0.1), Vector3(side * r * 0.22, r * 0.95, r * 0.55), Vector3(1.2, 0.7, 0.5), 3.0)
		box(b, Vector3(r * 0.32, r * 0.07, r * 0.07), Color(0.15, 0.03, 0.05), Vector3(side * r * 0.22, r * 1.08, r * 0.58), Vector3(0, 0, side * 0.45))
		cylinder(b, r * 0.12, r * 0.9, stem.darkened(0.15), Vector3(side * r * 0.8, r * 0.7, r * 0.2), Vector3(0.3, 0, side * 0.9))
		for k in 3:
			cone(b, r * 0.06, r * 0.3, Color(0.2, 0.08, 0.1), Vector3(side * r * 1.2, r * 0.35 + k * r * 0.08, r * 0.35 + (k - 1) * r * 0.1), Vector3(PI * 0.75, 0, 0))
	sphere(b, r * 0.22, Color(0.12, 0.02, 0.05), Vector3(0, r * 0.62, r * 0.56), Vector3(1.8, 0.7, 0.4))
	for i in 5:
		cone(b, r * 0.05, r * 0.14, Color(1, 1, 0.95), Vector3((i - 2) * r * 0.1, r * 0.72, r * 0.62), Vector3(PI, 0, 0))


## Glowing spores drifting up around the boss.
static func _add_spores(root: Node3D, r: float) -> void:
	var p := GPUParticles3D.new()
	p.amount = 40
	p.lifetime = 2.5
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = r * 1.3
	pm.gravity = Vector3(0, 0.6, 0)
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	p.process_material = pm
	var mesh := SphereMesh.new()
	mesh.radius = 0.07
	mesh.height = 0.14
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = mat(Color(0.75, 1.0, 0.35), 3.0)
	p.draw_pass_1 = mesh
	p.position = Vector3(0, r * 1.2, 0)
	root.add_child(p)


## Ranged plant: a squat bulb with a toxic mouth-cannon that lobs spore bombs.
static func _spore_spitter(b: Node3D, r: float) -> void:
	var skin := Color(0.2, 0.42, 0.25)
	var toxic := Color(0.65, 0.95, 0.2)
	for i in 5:
		var piv := Node3D.new()
		piv.rotation.y = TAU * i / 5.0
		b.add_child(piv)
		sphere(piv, r * 0.45, skin.darkened(0.2), Vector3(r * 0.75, r * 0.15, 0.0), Vector3(1.5, 0.3, 0.8))
	sphere(b, r, skin, Vector3(0, r * 0.85, 0), Vector3(1.0, 0.95, 1.0))
	sphere(b, r * 0.55, Color(0.55, 0.2, 0.6), Vector3(0, r * 1.55, -r * 0.1), Vector3(1.0, 0.6, 1.0))
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		cone(b, r * 0.1, r * 0.4, toxic, Vector3(cos(a) * r * 0.3, r * 1.85, sin(a) * r * 0.3 - r * 0.1), Vector3.ZERO, 0.8)
	cylinder(b, r * 0.3, r * 0.6, Color(0.5, 0.18, 0.55), Vector3(0, r * 0.9, r * 0.95), Vector3(PI / 2.0, 0, 0))
	cylinder(b, r * 0.2, r * 0.62, toxic, Vector3(0, r * 0.9, r * 0.97), Vector3(PI / 2.0, 0, 0), 1.5)
	face(b, Vector3(0, r * 1.3, r * 0.75), r * 0.32, r * 0.2, true)


## Wooden chest with gold trim. Child "Lid" is the hinge pivot.
static func build_chest() -> Node3D:
	var root := Node3D.new()
	var wood := Color(0.55, 0.32, 0.15)
	var gold := Color(1.0, 0.8, 0.25)
	box(root, Vector3(0.9, 0.5, 0.6), wood, Vector3(0, 0.25, 0))
	box(root, Vector3(0.95, 0.08, 0.65), gold, Vector3(0, 0.08, 0), Vector3.ZERO, 0.4)
	box(root, Vector3(0.1, 0.52, 0.66), gold, Vector3(-0.3, 0.26, 0), Vector3.ZERO, 0.4)
	box(root, Vector3(0.1, 0.52, 0.66), gold, Vector3(0.3, 0.26, 0), Vector3.ZERO, 0.4)
	var lid := Node3D.new()
	lid.name = "Lid"
	lid.position = Vector3(0, 0.5, -0.3)
	root.add_child(lid)
	box(lid, Vector3(0.92, 0.22, 0.62), wood.lightened(0.1), Vector3(0, 0.11, 0.3))
	box(lid, Vector3(0.96, 0.06, 0.66), gold, Vector3(0, 0.22, 0.3), Vector3.ZERO, 0.4)
	box(lid, Vector3(0.16, 0.18, 0.06), gold, Vector3(0, 0.02, 0.62), Vector3.ZERO, 0.8)
	var glow := sphere(root, 0.6, Color(1.0, 0.85, 0.3), Vector3(0, 0.4, 0), Vector3(1.4, 0.8, 1.2), 1.2, 0.18)
	glow.name = "Glow"
	return root


## A grassy stone pillar the guardian can climb onto. Visual only; the caller adds collision.
static func build_pillar(parent: Node3D, r: float, h: float, rng: RandomNumberGenerator,
		base_color: Color, top_color: Color, biome: String) -> void:
	var stone := base_color.lightened(rng.randf_range(0.0, 0.12))
	var cap := Vector3.UP * (h - 0.07)
	if biome in ["garden", "night"]:
		var petals := Color("ff87a8") if biome == "garden" else Color("a78aff")
		cylinder(parent, r * 0.88, h - 0.12, stone, Vector3.UP * (h - 0.12) * 0.5)
		for i in 8:
			var angle := i * TAU / 8
			var out := Vector3.RIGHT.rotated(Vector3.UP, angle)
			var bud := sphere(parent, r * 0.39, petals, cap + out * r * 0.69, Vector3(1, 0.28, 0.76))
			bud.rotation.y = angle
			if i % 2 == 0:
				sphere(parent, r * 0.3, top_color, out * r * 0.79 + Vector3.UP * h * 0.4, Vector3(1, 1.35, 1))
		cylinder(parent, r * 0.64, 0.15, Color("ffbe42") if biome == "garden" else Color("75eedf"), cap)
	elif biome == "desert":
		for i in 4:
			var y := h * (i + 0.5) / 4
			var layer := stone.lightened(0.09 * i) if i < 3 else top_color
			var slab := cylinder(parent, r * (1.04 if i % 2 else 0.92), h / 4, layer, Vector3.UP * y)
			slab.rotation.y = i * 0.3
	else:
		var tint := Color("8ceaff") if biome == "frost" else (Color("ff6424") if biome == "volcano" else Color("fa56de"))
		cylinder(parent, r * 0.9, h, stone, Vector3.UP * h * 0.5)
		for i in 7:
			var a := i * TAU / 7
			var side := Vector3.RIGHT.rotated(Vector3.UP, a) * r * 0.79
			var length := h * rng.randf_range(0.56, 0.95)
			box(parent, Vector3(r * 0.35, length, r * 0.62), stone, side + Vector3.UP * length * 0.5, Vector3.UP * a)
			box(parent, Vector3(r * 0.36, 0.08, r * 0.63), tint, side + Vector3.UP * length, Vector3.UP * a, 0.5)
		cylinder(parent, r, 0.16, top_color, cap)


## Springy red toadstool. Returns the cap node so it can wobble when bounced on.
static func build_bounce_mushroom(parent: Node3D) -> Node3D:
	cylinder(parent, 0.35, 0.75, Color(0.95, 0.92, 0.85), Vector3(0, 0.37, 0))
	var cap := Node3D.new()
	cap.name = "Cap"
	cap.position = Vector3(0, 0.8, 0)
	parent.add_child(cap)
	sphere(cap, 1.2, Color(0.95, 0.25, 0.3), Vector3(0, 0.05, 0), Vector3(1.0, 0.42, 1.0))
	sphere(cap, 1.05, Color(0.98, 0.9, 0.8), Vector3(0, -0.05, 0), Vector3(1.0, 0.12, 1.0))
	for i in 7:
		var a := TAU * i / 7.0
		var rr := 0.35 if i % 2 == 0 else 0.75
		sphere(cap, 0.16, Color(1, 1, 1), Vector3(cos(a) * rr, 0.42 - rr * 0.18, sin(a) * rr), Vector3(1.0, 0.35, 1.0))
	torus(parent, 1.35, Color(1.0, 0.6, 0.7), Vector3(0, 0.05, 0), 1.0, 0.5)
	return cap


# ---------------------------------------------------------------- new guardians

## Upper half of a sphere, with its flat base at `pos` (for mushroom caps).
static func dome(parent: Node3D, r: float, color: Color, pos: Vector3, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var m: Mesh = _mesh_cache.get("dome")
	if m == null:
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 1.0
		sm.is_hemisphere = true
		sm.radial_segments = 24
		sm.rings = 8
		m = _cached_mesh("dome", sm)
	var s := scl * r
	var base := -m.get_aabb().position.y * s.y
	return _add(parent, m, color, pos + Vector3(0, base, 0), s, Vector3.ZERO, 0.0, 1.0)


## Sleepy toadstool: a red domed cap with white spots and gills, a white stem with a
## frilly ring, and a bulb at the base, with drifting spores.
static func _puffcap(b: Node3D) -> void:
	var stem := Color(0.97, 0.94, 0.86)
	var cap := Color(0.88, 0.16, 0.12)
	var gills := Color(0.93, 0.86, 0.74)
	# Bulb at the base (doubles as feet) and little stubby arms.
	sphere(b, 0.36, stem.darkened(0.08), Vector3(0, 0.16, 0), Vector3(1.0, 0.5, 1.0))
	for side: float in [-1.0, 1.0]:
		sphere(b, 0.09, stem, Vector3(side * 0.36, 0.42, 0.05), Vector3(0.8, 1.3, 0.8))
	# Stem, slightly wider at the bottom.
	sphere(b, 0.3, stem, Vector3(0, 0.52, 0), Vector3(1.0, 1.5, 0.95))
	# Frilly ring (skirt) just under the cap.
	sphere(b, 0.36, stem.darkened(0.04), Vector3(0, 0.86, 0), Vector3(1.0, 0.16, 1.0))
	for i in 12:
		var a := TAU * i / 12.0
		sphere(b, 0.07, stem.darkened(0.06), Vector3(cos(a) * 0.34, 0.8, sin(a) * 0.34), Vector3(1.0, 1.2, 1.0))
	# Cap: a wide red dome over a pale gill disc.
	# The whole cap hangs from a joint at the top of the stem, so it can wave about.
	var capn := pivot(b, "Cap", Vector3(0, 0.95, 0))
	var base := Vector3.ZERO
	cylinder(capn, 0.74, 0.05, gills, base + Vector3(0, -0.01, 0))
	for i in 18:
		var a := TAU * i / 18.0
		box(capn, Vector3(0.02, 0.03, 0.4), gills.darkened(0.15), base + Vector3(cos(a) * 0.48, -0.04, sin(a) * 0.48), Vector3(0, -a + PI / 2.0, 0))
	dome(capn, 1.0, cap, base, Vector3(0.78, 0.5, 0.78))
	# White spots spread over the dome.
	var spots := [[PI / 2.0, 0.0, 0.11]]
	for i in 5:
		spots.append([0.95, TAU * i / 5.0 + 0.3, 0.1])
	for i in 8:
		spots.append([0.38, TAU * i / 8.0, 0.085])
	for sp in spots:
		var e: float = sp[0]
		var a: float = sp[1]
		var d := Vector3(cos(e) * cos(a), sin(e), cos(e) * sin(a))
		sphere(capn, float(sp[2]), Color(1, 1, 1), base + Vector3(d.x * 0.77, d.y * 0.49, d.z * 0.77), Vector3(1.0, 0.55, 1.0))
	face(b, Vector3(0, 0.56, 0.27), 0.12, 0.095)
	# Sleepy half-closed lids.
	for side: float in [-1.0, 1.0]:
		sphere(b, 0.1, stem, Vector3(side * 0.12, 0.62, 0.28), Vector3(1.1, 0.6, 0.7))
	sphere(b, 0.04, Color(0.4, 0.15, 0.2), Vector3(0, 0.42, 0.31), Vector3(1.5, 0.6, 0.5))
	sphere(b, 0.05, Color(1.0, 0.6, 0.65), Vector3(-0.21, 0.47, 0.24))
	sphere(b, 0.05, Color(1.0, 0.6, 0.65), Vector3(0.21, 0.47, 0.24))
	for i in 3:
		sphere(capn, 0.05, Color(0.65, 1.0, 0.4), Vector3(-0.5 + i * 0.5, 0.65 + i * 0.12, -0.2), Vector3.ONE, 2.0)


## Dandelion "clock": a white puffball of seed tufts on a green stem, with jagged leaves at the base.
static func _zephyr(b: Node3D) -> void:
	var leaf := Color(0.3, 0.6, 0.25)
	var stem := Color(0.45, 0.68, 0.32)
	var fluff := Color(0.97, 0.98, 1.0)
	var head := Vector3(0, 1.0, 0)
	# Rosette of jagged dandelion leaves; they paddle like feet to carry the body along.
	var leaves: Array = []
	for i in 5:
		var piv := Node3D.new()
		piv.position = Vector3(0, 0.06, 0)
		piv.rotation.y = TAU * i / 5.0 + 0.3
		b.add_child(piv)
		leaves.append(piv)
		sphere(piv, 0.3, leaf, Vector3(0.32, 0.0, 0.0), Vector3(1.0, 0.08, 0.28))
		for k in 3:
			sphere(piv, 0.08, leaf.lightened(0.05), Vector3(0.18 + k * 0.15, 0.0, 0.07), Vector3(1.0, 0.1, 0.5))
			sphere(piv, 0.08, leaf.lightened(0.05), Vector3(0.18 + k * 0.15, 0.0, -0.07), Vector3(1.0, 0.1, 0.5))
	b.set_meta("leaves", leaves)
	# Everything above the leaves sways on a joint at the base.
	var u := pivot(b, "Upper", Vector3.ZERO)
	# Stem and the green sepals curling down under the head.
	cylinder(u, 0.08, 0.62, stem, Vector3(0, 0.4, 0))
	for i in 6:
		var piv := Node3D.new()
		piv.position = Vector3(0, 0.68, 0)
		piv.rotation.y = TAU * i / 6.0
		u.add_child(piv)
		cone(piv, 0.04, 0.22, stem.darkened(0.1), Vector3(0.1, -0.06, 0.0), Vector3(0, 0, -2.4))
	sphere(u, 0.12, stem, Vector3(0, 0.72, 0))
	# Puffball: a soft core with seed tufts spread evenly over a sphere (Fibonacci spiral),
	# leaving the front clear for the face.
	sphere(u, 0.36, Color(0.95, 0.94, 0.88), head)
	var n := 52
	for i in n:
		var y := 1.0 - (i + 0.5) / float(n) * 2.0
		var rr := sqrt(1.0 - y * y)
		var phi := i * 2.39996
		var dirv := Vector3(cos(phi) * rr, y, sin(phi) * rr)
		if dirv.z > 0.72:
			continue
		sphere(u, 0.025, Color(0.85, 0.85, 0.8), head + dirv * 0.4)
		sphere(u, 0.09, fluff, head + dirv * 0.5, Vector3(1.0, 1.0, 1.0), 0.25, 0.9)
	# A couple of seeds drifting away on the wind.
	for s in [Vector3(0.55, 1.65, -0.2), Vector3(-0.4, 1.8, -0.35)]:
		cylinder(u, 0.012, 0.18, Color(0.85, 0.85, 0.8), s)
		sphere(u, 0.07, fluff, s + Vector3(0, 0.12, 0), Vector3(1.0, 0.5, 1.0), 0.25, 0.9)
	face(u, head + Vector3(0, 0.03, 0.34), 0.13, 0.1)
	sphere(u, 0.04, Color(0.35, 0.25, 0.2), head + Vector3(0, -0.12, 0.36), Vector3(1.5, 0.6, 0.5))
	sphere(u, 0.05, Color(1.0, 0.7, 0.75), head + Vector3(-0.22, -0.07, 0.29))
	sphere(u, 0.05, Color(1.0, 0.7, 0.75), head + Vector3(0.22, -0.07, 0.29))


## Saguaro cactus in a terracotta pot: a tall ribbed column with two bent-up arms,
## clusters of white spines along the ribs and a pink flower on top.
static func _prickle(b: Node3D) -> void:
	var green := Color(0.3, 0.6, 0.3)
	var rib := green.darkened(0.12)
	var clay := Color(0.82, 0.45, 0.28)
	var spine := Color(1.0, 0.98, 0.88)
	# Terracotta pot with a rim and soil.
	cylinder(b, 0.34, 0.36, clay, Vector3(0, 0.18, 0))
	cylinder(b, 0.41, 0.12, clay.lightened(0.1), Vector3(0, 0.38, 0))
	cylinder(b, 0.36, 0.02, Color(0.35, 0.22, 0.14), Vector3(0, 0.445, 0))
	# The column: straight body with a rounded top and vertical ribs.
	var base_y := 0.44
	var body_h := 0.72
	var r := 0.3
	cylinder(b, r, body_h, green, Vector3(0, base_y + body_h * 0.5, 0))
	sphere(b, r, green, Vector3(0, base_y + body_h, 0), Vector3(1.0, 0.85, 1.0))
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var off := Vector3(cos(a), 0, sin(a)) * (r - 0.02)
		cylinder(b, 0.055, body_h, rib, off + Vector3(0, base_y + body_h * 0.5, 0))
		sphere(b, 0.055, rib, off * 0.8 + Vector3(0, base_y + body_h + 0.1, 0))
		# Spine clusters (white areoles with little spines) along each rib, away from the face.
		if sin(a) > 0.6:
			continue
		for y: float in [0.62, 0.86, 1.06]:
			var p := off * 1.18 + Vector3(0, y, 0)
			sphere(b, 0.028, spine, p)
			var piv := Node3D.new()
			piv.position = p
			piv.rotation.y = -a
			b.add_child(piv)
			for t: float in [-0.5, 0.5]:
				cone(piv, 0.012, 0.12, spine, Vector3(0.05, t * 0.08, 0), Vector3(0, 0, -PI / 2.0 + t))
	# Two L-shaped arms that bend upward, at different heights.
	for side: float in [-1.0, 1.0]:
		var y := 0.72 if side < 0.0 else 0.86
		var up := 0.3 if side < 0.0 else 0.24
		var sh := Vector3(side * 0.28, y, 0)
		var arm := pivot(b, "ArmL" if side < 0.0 else "ArmR", sh)
		cylinder(arm, 0.11, 0.3, green, Vector3(side * 0.42, y, 0) - sh, Vector3(0, 0, side * PI / 2.0))
		sphere(arm, 0.11, green, Vector3(side * 0.57, y, 0) - sh)
		cylinder(arm, 0.11, up, green, Vector3(side * 0.57, y + up * 0.5, 0) - sh)
		sphere(arm, 0.11, green, Vector3(side * 0.57, y + up, 0) - sh, Vector3(1.0, 0.9, 1.0))
		for t: float in [0.3, 0.75]:
			cone(arm, 0.012, 0.11, spine, Vector3(side * 0.69, y + up * t, 0) - sh, Vector3(0, 0, -side * PI / 2.0))
		cone(arm, 0.012, 0.11, spine, Vector3(side * 0.57, y + up + 0.14, 0) - sh)
	# Pink flower on top.
	var ft := Vector3(0, base_y + body_h + r * 0.85 + 0.02, 0)
	for i in 6:
		var a := TAU * i / 6.0
		sphere(b, 0.08, Color(1.0, 0.5, 0.72), ft + Vector3(cos(a) * 0.09, 0.02, sin(a) * 0.09), Vector3(1.0, 0.5, 1.0), 0.2)
	sphere(b, 0.05, Color(1.0, 0.9, 0.3), ft + Vector3(0, 0.05, 0))
	face(b, Vector3(0, 0.88, r + 0.01), 0.12, 0.095)
	sphere(b, 0.04, Color(0.2, 0.3, 0.12), Vector3(0, 0.72, r + 0.04), Vector3(1.6, 0.6, 0.5))
	sphere(b, 0.05, Color(1.0, 0.6, 0.7), Vector3(-0.2, 0.76, r - 0.04))
	sphere(b, 0.05, Color(1.0, 0.6, 0.7), Vector3(0.2, 0.76, r - 0.04))


## Bumblebee: a big fuzzy abdomen striped yellow and black with a white tail, a black
## fuzzy thorax with a yellow collar, a round head, see-through wings and a stinger.
static func _buzzby(b: Node3D) -> void:
	var yellow := Color(1.0, 0.78, 0.15)
	var black := Color(0.12, 0.1, 0.1)
	var white := Color(0.98, 0.96, 0.9)
	# Legs: two to stand on, plus little front legs.
	for side: float in [-1.0, 1.0]:
		cylinder(b, 0.03, 0.42, black, Vector3(side * 0.14, 0.21, 0.08))
		sphere(b, 0.07, black, Vector3(side * 0.14, 0.04, 0.13), Vector3(1.0, 0.6, 1.4))
		cylinder(b, 0.025, 0.28, black, Vector3(side * 0.3, 0.62, 0.18), Vector3(0.4, 0, side * 0.9))
	# Abdomen: plump segments following an egg-shaped profile, banded yellow / black
	# with a white tail, so the stripes wrap all the way round.
	# It hangs from a hinge where it meets the thorax, so it can swing round to sting.
	var hinge := Vector3(0, 0.62, 0.05)
	var abd := pivot(b, "Abdomen", hinge)
	var ac := Vector3(0, 0.6, -0.26) - hinge
	var cols := [yellow, black, yellow, black, white, white]
	for k in cols.size():
		var dz := 0.36 - k * 0.15
		var r := 0.44 * sqrt(1.0 - pow(dz / 0.58, 2.0))
		sphere(abd, r, cols[k], ac + Vector3(0, 0, dz), Vector3(1.0, 0.95, 0.6))
	# A little fuzz along the stripe edges.
	for k: int in [1, 3]:
		var dz := 0.36 - k * 0.15
		var r := 0.44 * sqrt(1.0 - pow(dz / 0.58, 2.0))
		for i in 10:
			var a := TAU * i / 10.0
			sphere(abd, 0.05, cols[k], ac + Vector3(cos(a) * r * 0.98, sin(a) * r * 0.93, dz + 0.04))
	cone(abd, 0.075, 0.3, black, ac + Vector3(0, -0.02, -0.66), Vector3(-PI / 2.0, 0, 0))
	# Thorax: black and fuzzy, with a bright yellow collar.
	var tc := Vector3(0, 0.74, 0.06)
	sphere(b, 0.28, black, tc)
	for i in 14:
		var a := TAU * i / 14.0
		sphere(b, 0.085, yellow.lightened(0.1), tc + Vector3(cos(a) * 0.25, 0.17, sin(a) * 0.25))
	for i in 8:
		var a := TAU * i / 8.0
		sphere(b, 0.08, black.lightened(0.08), tc + Vector3(cos(a) * 0.24, -0.06, sin(a) * 0.24))
	# Wings on top of the thorax, angled back.
	for side: float in [-1.0, 1.0]:
		var wing := sphere(b, 0.34, Color(0.85, 0.95, 1.0), tc + Vector3(side * 0.3, 0.32, -0.25),
			Vector3(0.16, 0.55, 1.0), 0.3, 0.45)
		wing.name = "WingL" if side < 0.0 else "WingR"
	# Head with antennae that bend at the tips.
	var hc := Vector3(0, 1.1, 0.14)
	sphere(b, 0.31, yellow, hc)
	for side: float in [-1.0, 1.0]:
		var ap := hc + Vector3(side * 0.06, 0.24, 0.03)
		var ant := pivot(b, "AntL" if side < 0.0 else "AntR", ap)
		cylinder(ant, 0.022, 0.32, black, hc + Vector3(side * 0.12, 0.38, 0.05) - ap, Vector3(0.2, 0.0, -side * 0.35))
		cylinder(ant, 0.02, 0.16, black, hc + Vector3(side * 0.25, 0.56, 0.12) - ap, Vector3(0.9, 0.0, -side * 0.6))
		sphere(ant, 0.05, black, hc + Vector3(side * 0.3, 0.6, 0.2) - ap)
	face(b, hc + Vector3(0, 0.03, 0.27), 0.13, 0.1)
	sphere(b, 0.035, Color(0.35, 0.15, 0.05), hc + Vector3(0, -0.12, 0.29), Vector3(1.6, 0.6, 0.5))
	sphere(b, 0.05, Color(1.0, 0.55, 0.4), hc + Vector3(-0.2, -0.07, 0.23))
	sphere(b, 0.05, Color(1.0, 0.55, 0.4), hc + Vector3(0.2, -0.07, 0.23))


## A living maple leaf: the whole body is a five-lobed, toothed leaf with veins and a face,
## standing on twig legs, with the leaf stalk trailing behind like a tail.
static func _sprig(b: Node3D) -> void:
	var leaf := Color(0.93, 0.33, 0.12)
	var vein := Color(0.7, 0.18, 0.08)
	var twig := Color(0.45, 0.3, 0.18)
	var c := Vector3(0, 0.98, 0)
	var depth := 0.09
	# Twig legs and arms with little leaf-bud hands and feet.
	for side: float in [-1.0, 1.0]:
		var leg := pivot(b, "LegL" if side < 0.0 else "LegR", Vector3(side * 0.13, 0.62, 0.0))
		cylinder(leg, 0.035, 0.6, twig, Vector3(0, -0.3, 0.0))
		sphere(leg, 0.08, twig.darkened(0.2), Vector3(0, -0.58, 0.06), Vector3(1.0, 0.6, 1.4))
		var sh := c + Vector3(side * 0.22, -0.12, 0.1)
		var arm := pivot(b, "ArmL" if side < 0.0 else "ArmR", sh)
		cylinder(arm, 0.03, 0.34, twig, c + Vector3(side * 0.36, -0.22, 0.1) - sh, Vector3(0, 0, side * 1.0))
		sphere(arm, 0.06, Color(0.98, 0.6, 0.2), c + Vector3(side * 0.5, -0.32, 0.1) - sh)
	# The leaf stalk (petiole) curving down and back.
	cylinder(b, 0.03, 0.45, twig, c + Vector3(0, -0.45, -0.18), Vector3(-0.6, 0, 0))
	# Palm of the leaf.
	sphere(b, 0.34, leaf, c, Vector3(1.0, 0.95, depth / 0.34))
	# Five lobes: a long top lobe, two upper side lobes and two short lower ones,
	# each with a pointed tip, jagged teeth and a central vein.
	var flex_list: Array = []
	var lobes := [[0.0, 0.66], [0.95, 0.58], [-0.95, 0.58], [1.95, 0.38], [-1.95, 0.38]]
	for lb in lobes:
		var piv := Node3D.new()
		piv.position = c
		piv.rotation.z = float(lb[0])
		b.add_child(piv)
		# Inner joint so each lobe can flutter in and out of the leaf's plane.
		var flex := pivot(piv, "Flex", Vector3.ZERO)
		flex_list.append(flex)
		var len: float = lb[1]
		sphere(flex, 1.0, leaf, Vector3(0, len * 0.5, 0), Vector3(0.18, len * 0.5, depth * 0.85))
		cone(flex, 0.08, 0.2, leaf, Vector3(0, len + 0.06, 0), Vector3.ZERO)
		for side: float in [-1.0, 1.0]:
			for t: float in [0.45, 0.78]:
				cone(flex, 0.055, 0.16, leaf, Vector3(side * 0.15, len * t, 0), Vector3(0, 0, -side * 0.95))
		cylinder(flex, 0.013, len + 0.08, vein, Vector3(0, (len + 0.08) * 0.5, depth * 0.8))
		# Side veins branching off.
		for side: float in [-1.0, 1.0]:
			cylinder(flex, 0.009, 0.16, vein, Vector3(side * 0.05, len * 0.6, depth * 0.78), Vector3(0, 0, -side * 0.8))
	b.set_meta("lobes", flex_list)
	face(b, c + Vector3(0, 0.04, depth + 0.02), 0.13, 0.095)
	sphere(b, 0.035, Color(0.35, 0.1, 0.05), c + Vector3(0, -0.12, depth + 0.03), Vector3(1.6, 0.6, 0.5))
	sphere(b, 0.05, Color(1.0, 0.62, 0.5), c + Vector3(-0.21, -0.06, depth + 0.01), Vector3(1.0, 1.0, 0.4))
	sphere(b, 0.05, Color(1.0, 0.62, 0.5), c + Vector3(0.21, -0.06, depth + 0.01), Vector3(1.0, 1.0, 0.4))


## Triangular prism, e.g. for carved jack-o'-lantern eyes. Faces +Z; `spin` turns the triangle
## (0 points one corner down).
static func tri(parent: Node3D, size: float, depth: float, color: Color, pos: Vector3, spin: float, glow: float) -> MeshInstance3D:
	var m: Mesh = _mesh_cache.get("tri")
	if m == null:
		var cm := CylinderMesh.new()
		cm.top_radius = 1.0
		cm.bottom_radius = 1.0
		cm.height = 1.0
		cm.radial_segments = 3
		cm.rings = 1
		m = _cached_mesh("tri", cm)
	var piv := Node3D.new()
	piv.position = pos
	piv.rotation.z = spin
	parent.add_child(piv)
	return _add(piv, m, color, Vector3.ZERO, Vector3(size, depth, size), Vector3(PI / 2.0, 0, 0), glow, 1.0)


## Pumpkin: a squat, deeply ribbed orange gourd with a thick curved stem, vine leaves and
## a curly tendril, and a glowing carved jack-o'-lantern face (with a grumpy frown).
static func _gourdon(b: Node3D) -> void:
	var orange := Color(0.98, 0.52, 0.1)
	var green := Color(0.28, 0.52, 0.2)
	var candle := Color(1.0, 0.8, 0.25)
	for side: float in [-1.0, 1.0]:
		var foot := pivot(b, "LegL" if side < 0.0 else "LegR", Vector3(side * 0.3, 0.06, 0.15))
		sphere(foot, 0.15, green.darkened(0.2), Vector3.ZERO, Vector3(1.2, 0.5, 1.3))
		var arm := pivot(b, "ArmL" if side < 0.0 else "ArmR", Vector3(side * 0.62, 0.55, 0.05))
		sphere(arm, 0.12, green, Vector3(side * 0.18, -0.1, 0.0), Vector3(0.8, 1.0, 0.8))
	var c := Vector3(0, 0.5, 0)
	sphere(b, 0.5, orange.darkened(0.25), c, Vector3(1.0, 0.78, 1.0))
	# Ten plump ribs; the shading alternates so the grooves between them show.
	for i in 10:
		var piv := Node3D.new()
		piv.position = c
		piv.rotation.y = TAU * i / 10.0 + PI / 2.0
		b.add_child(piv)
		var col := orange if i % 2 == 0 else orange.darkened(0.07)
		sphere(piv, 0.4, col, Vector3(0.33, 0.0, 0.0), Vector3(0.78, 0.9, 0.55))
	# Sunken top, thick curved stem with a flared cap.
	var top := c + Vector3(0, 0.32, 0)
	sphere(b, 0.16, orange.darkened(0.3), top, Vector3(1.0, 0.4, 1.0))
	var stem := Color(0.4, 0.38, 0.18)
	cylinder(b, 0.09, 0.2, stem, top + Vector3(0, 0.1, 0))
	cylinder(b, 0.075, 0.2, stem, top + Vector3(0.05, 0.26, 0), Vector3(0, 0, -0.5))
	sphere(b, 0.085, stem.lightened(0.1), top + Vector3(0.11, 0.35, 0), Vector3(1.0, 0.6, 1.0))
	# Two big vine leaves.
	for lf in [[Vector3(-0.22, 0.04, -0.05), 0.5], [Vector3(0.12, 0.02, -0.22), -0.9]]:
		var piv := Node3D.new()
		piv.position = top + (lf[0] as Vector3)
		piv.rotation = Vector3(0.0, float(lf[1]), 0.25)
		b.add_child(piv)
		sphere(piv, 0.2, green, Vector3(-0.12, 0, 0), Vector3(1.0, 0.12, 0.8))
		for k in 3:
			sphere(piv, 0.1, green.lightened(0.06), Vector3(-0.2 - 0.06 * k, 0.01, (k - 1) * 0.13), Vector3(1.0, 0.12, 0.8))
	# Curly tendril.
	for i in 9:
		var t := i * 0.7
		sphere(b, 0.025, green.lightened(0.15), top + Vector3(0.18 + cos(t) * 0.07 + i * 0.015, 0.05 + i * 0.03, sin(t) * 0.07 + 0.1))
	# Carved face: dark hollows with candle light glowing inside.
	var f := c + Vector3(0, 0.0, 0.0)
	for side: float in [-1.0, 1.0]:
		var ep := f + Vector3(side * 0.17, 0.1, 0.55)
		tri(b, 0.11, 0.1, Color(0.25, 0.08, 0.02), ep, PI + side * 0.35, 0.0)
		tri(b, 0.08, 0.12, candle, ep + Vector3(0, 0, 0.01), PI + side * 0.35, 2.5)
	tri(b, 0.05, 0.12, candle, f + Vector3(0, -0.02, 0.6), PI, 2.5)
	# Grumpy frown: a slit that turns down at the corners, with a couple of teeth.
	box(b, Vector3(0.22, 0.06, 0.1), candle, f + Vector3(0, -0.14, 0.57), Vector3.ZERO, 2.5)
	for side: float in [-1.0, 1.0]:
		box(b, Vector3(0.1, 0.055, 0.1), candle, f + Vector3(side * 0.14, -0.17, 0.55), Vector3(0, -side * 0.35, -side * 0.5), 2.5)
		box(b, Vector3(0.045, 0.04, 0.11), orange, f + Vector3(side * 0.05, -0.125, 0.58))


# ---------------------------------------------------------------- new enemies

## Walking bomb with a sparking fuse. Child "Spark" glows when the fuse is lit.
static func _puffbomb(b: Node3D, r: float) -> void:
	var shell := Color(0.22, 0.16, 0.28)
	for side: float in [-1.0, 1.0]:
		sphere(b, r * 0.25, Color(0.15, 0.1, 0.15), Vector3(side * r * 0.4, r * 0.15, 0), Vector3(1.0, 0.6, 1.3))
	sphere(b, r, shell, Vector3(0, r * 1.0, 0))
	box(b, Vector3(r * 2.02, r * 0.22, r * 0.22), Color(0.85, 0.2, 0.15), Vector3(0, r * 1.0, 0), Vector3(0, 0.5, 0), 0.4)
	cylinder(b, r * 0.12, r * 0.5, Color(0.55, 0.45, 0.35), Vector3(r * 0.15, r * 2.1, 0), Vector3(0, 0, -0.4))
	var spark := sphere(b, r * 0.2, Color(1.0, 0.6, 0.1), Vector3(r * 0.3, r * 2.4, 0), Vector3.ONE, 3.0)
	spark.name = "Spark"
	face(b, Vector3(0, r * 1.1, r * 0.82), r * 0.3, r * 0.22, true)


## Armoured turtle with a bark shell; weapons barely scratch it.
static func _barkback(b: Node3D, r: float) -> void:
	var bark := Color(0.42, 0.28, 0.16)
	var skin := Color(0.5, 0.6, 0.35)
	for i in 4:
		var sx := -1.0 if i < 2 else 1.0
		var sz := -1.0 if i % 2 == 0 else 1.0
		cylinder(b, r * 0.18, r * 0.5, skin, Vector3(sx * r * 0.55, r * 0.2, sz * r * 0.5))
	sphere(b, r, bark, Vector3(0, r * 0.65, 0), Vector3(1.15, 0.7, 1.2))
	for i in 6:
		var a := TAU * i / 6.0
		sphere(b, r * 0.35, bark.darkened(0.25), Vector3(cos(a) * r * 0.55, r * 1.05, sin(a) * r * 0.55), Vector3(1.0, 0.35, 1.0))
	sphere(b, r * 0.4, bark.darkened(0.3), Vector3(0, r * 1.2, 0), Vector3(1.0, 0.4, 1.0))
	sphere(b, r * 0.3, Color(0.35, 0.6, 0.25), Vector3(r * 0.3, r * 1.3, -r * 0.2), Vector3(1.4, 0.4, 1.0))
	sphere(b, r * 0.38, skin, Vector3(0, r * 0.6, r * 1.15))
	face(b, Vector3(0, r * 0.72, r * 1.42), r * 0.17, r * 0.13, true)


## Floating ghost flame. The model floats; the enemy script moves it up and down.
static func _gloomwisp(b: Node3D, r: float) -> void:
	var c := Color(0.45, 0.85, 0.9)
	sphere(b, r, c, Vector3(0, 0, 0), Vector3(1.0, 0.9, 1.0), 1.2, 0.75)
	cone(b, r * 0.7, r * 1.4, c.lightened(0.2), Vector3(0, r * 1.1, -r * 0.1), Vector3(-0.3, 0, 0), 1.5)
	for i in 3:
		sphere(b, r * (0.3 - i * 0.07), c, Vector3(0, -r * (0.7 + i * 0.35), -r * (0.3 + i * 0.3)), Vector3.ONE, 1.0, 0.6)
	for side: float in [-1.0, 1.0]:
		sphere(b, r * 0.2, Color(0.15, 0.05, 0.3), Vector3(side * r * 0.35, r * 0.15, r * 0.8), Vector3(1.0, 1.3, 0.5))
		sphere(b, r * 0.08, Color(1.0, 1.0, 0.6), Vector3(side * r * 0.35, r * 0.2, r * 0.9), Vector3.ONE, 3.0)


## Big translucent slime with little slimes visible inside - it splits when popped.
static func _gloop(b: Node3D, r: float) -> void:
	var c := Color(0.45, 0.7, 0.3)
	sphere(b, r * 0.4, Color(0.28, 0.2, 0.33), Vector3(-r * 0.3, r * 0.6, 0), Vector3.ONE)
	sphere(b, r * 0.35, Color(0.28, 0.2, 0.33), Vector3(r * 0.35, r * 0.75, -r * 0.1), Vector3.ONE)
	sphere(b, r * 0.3, Color(0.28, 0.2, 0.33), Vector3(0, r * 1.05, -r * 0.3), Vector3.ONE)
	sphere(b, r, c, Vector3(0, r * 0.8, 0), Vector3(1.05, 0.85, 1.05), 0.2, 0.55)
	sphere(b, r * 0.2, c.lightened(0.5), Vector3(r * 0.4, r * 1.3, r * 0.3), Vector3.ONE, 0.5, 0.7)
	face(b, Vector3(0, r * 1.0, r * 0.82), r * 0.28, r * 0.2, true)


# ---------------------------------------------------------------- new bosses

## Hulking ice golem: stacked boulders, glowing crystals and huge fists.
static func _frost_golem(b: Node3D, r: float) -> void:
	var rock := Color(0.55, 0.65, 0.78)
	var ice := Color(0.55, 0.9, 1.0)
	for side: float in [-1.0, 1.0]:
		sphere(b, r * 0.35, rock.darkened(0.15), Vector3(side * r * 0.45, r * 0.25, 0), Vector3(1.0, 0.8, 1.1))
		sphere(b, r * 0.4, rock.darkened(0.1), Vector3(side * r * 1.0, r * 1.0, r * 0.2))
		sphere(b, r * 0.45, rock, Vector3(side * r * 1.15, r * 0.45, r * 0.45))
	sphere(b, r * 0.9, rock, Vector3(0, r * 1.0, 0), Vector3(1.1, 0.9, 0.9))
	sphere(b, r * 0.55, rock.lightened(0.1), Vector3(0, r * 1.8, r * 0.1))
	sphere(b, r * 0.5, Color(0.95, 0.97, 1.0), Vector3(0, r * 2.1, 0), Vector3(1.2, 0.4, 1.1))
	for i in 7:
		var a := PI * 0.7 + PI * 0.6 * i / 6.0
		cone(b, r * 0.15, r * 0.7, ice, Vector3(cos(a) * r * 0.6, r * 1.5, sin(a) * r * 0.5 - r * 0.2), Vector3(0.0, 0.0, -cos(a) * 0.6), 1.5)
	for side: float in [-1.0, 1.0]:
		sphere(b, r * 0.13, Color(0.4, 0.95, 1.0), Vector3(side * r * 0.2, r * 1.85, r * 0.55), Vector3(1.3, 0.7, 0.5), 3.0)
	box(b, Vector3(r * 0.5, r * 0.08, r * 0.1), Color(0.1, 0.15, 0.3), Vector3(0, r * 1.62, r * 0.6))


## Giant black beetle with glowing magma cracks and a battering-ram horn.
static func _magma_beetle(b: Node3D, r: float) -> void:
	var shell := Color(0.15, 0.1, 0.1)
	var magma := Color(1.0, 0.45, 0.1)
	for side: float in [-1.0, 1.0]:
		for k in 3:
			cylinder(b, r * 0.08, r * 1.0, shell, Vector3(side * r * 0.95, r * 0.35, (k - 1) * r * 0.6), Vector3(0, 0, side * 1.0))
		sphere(b, r * 0.95, shell, Vector3(side * r * 0.42, r * 0.85, -r * 0.15), Vector3(0.55, 0.7, 1.2))
	box(b, Vector3(r * 0.12, r * 0.5, r * 2.2), magma, Vector3(0, r * 1.25, -r * 0.15), Vector3.ZERO, 2.5)
	for i in 4:
		box(b, Vector3(r * 0.9, r * 0.07, r * 0.07), magma, Vector3(0, r * 1.15, -r * 0.8 + i * r * 0.45), Vector3(0, 0.3 * (i % 2 * 2 - 1), 0), 2.0)
	sphere(b, r * 0.55, shell, Vector3(0, r * 0.85, r * 1.0))
	cone(b, r * 0.25, r * 1.3, Color(0.3, 0.15, 0.1), Vector3(0, r * 1.3, r * 1.5), Vector3(1.0, 0, 0))
	cone(b, r * 0.12, r * 0.4, magma, Vector3(0, r * 1.75, r * 2.0), Vector3(1.0, 0, 0), 2.0)
	for side: float in [-1.0, 1.0]:
		sphere(b, r * 0.12, Color(1.0, 0.8, 0.2), Vector3(side * r * 0.25, r * 1.0, r * 1.45), Vector3.ONE, 3.0)
		cone(b, r * 0.08, r * 0.45, shell, Vector3(side * r * 0.3, r * 0.65, r * 1.55), Vector3(PI / 2.0, 0, -side * 0.5))


## A body segment hung on its own node, so the walk animation can ripple along the body.
static func _seg(parent: Node3D, segs: Array, pos: Vector3) -> Node3D:
	var n := pivot(parent, "Seg%d" % segs.size(), pos)
	n.set_meta("base", pos)
	segs.append(n)
	return n


## Wriggle: a pink earthworm. Its tail lies along the ground and the front half curls up
## into a round head, with a darker saddle band and a little leaf stuck on top.
static func _wriggle(b: Node3D) -> void:
	var pink := Color(0.93, 0.56, 0.6)
	var band := Color(0.8, 0.38, 0.45)
	var segs: Array = []
	var n := 10
	var p0 := Vector3(0, 0.17, -0.8)
	var p1 := Vector3(0, 0.17, 0.15)
	var p2 := Vector3(0, 1.0, 0.05)
	for k in n:
		var u := float(k) / float(n - 1)
		var pos := p0.lerp(p1, u).lerp(p1.lerp(p2, u), u)
		var r := lerpf(0.15, 0.24, u)
		var seg := _seg(b, segs, pos)
		if k == n - 1:
			sphere(seg, 0.3, pink, Vector3.ZERO, Vector3(1.0, 1.05, 0.95))
		else:
			sphere(seg, r, band if k == 5 or k == 6 else pink, Vector3.ZERO, Vector3(1.0, 1.0, 1.0))
			# Faint ring lines between segments.
			sphere(seg, r * 1.02, pink.darkened(0.12), Vector3.ZERO, Vector3(1.0, 1.0, 0.25))
	var head: Node3D = segs[n - 1]
	face(head, Vector3(0, 0.06, 0.25), 0.11, 0.1)
	sphere(head, 0.04, Color(0.45, 0.12, 0.18), Vector3(0, -0.1, 0.28), Vector3(1.8, 0.6, 0.5))
	for side: float in [-1.0, 1.0]:
		sphere(head, 0.05, Color(1.0, 0.45, 0.5), Vector3(side * 0.18, -0.05, 0.22))
	# A leaf hat.
	sphere(head, 0.16, Color(0.35, 0.7, 0.3), Vector3(0.05, 0.3, -0.02), Vector3(1.0, 0.18, 0.55), 0.1)
	cylinder(head, 0.02, 0.12, Color(0.3, 0.5, 0.2), Vector3(-0.08, 0.3, -0.02), Vector3(0, 0, 1.2))
	b.set_meta("segs", segs)


## Munch: a chubby green caterpillar crawling on stubby legs, with yellow spots,
## a raised round head and two knobbly antennae.
static func _munch(b: Node3D) -> void:
	var green := Color(0.5, 0.8, 0.3)
	var dark := Color(0.3, 0.5, 0.2)
	var yellow := Color(1.0, 0.85, 0.25)
	var segs: Array = []
	for k in 6:
		var pos := Vector3(0, 0.3, -0.95 + k * 0.27)
		var seg := _seg(b, segs, pos)
		var r := 0.27 if k > 0 else 0.22
		sphere(seg, r, green if k % 2 == 0 else green.darkened(0.08), Vector3.ZERO)
		sphere(seg, 0.07, yellow, Vector3(0, r * 0.9, 0), Vector3(1.0, 0.5, 1.0), 0.2)
		for side: float in [-1.0, 1.0]:
			sphere(seg, 0.06, dark, Vector3(side * r * 0.55, -r * 0.85, 0.02), Vector3(1.0, 1.0, 1.2))
			sphere(seg, 0.05, yellow, Vector3(side * r * 0.75, r * 0.45, 0), Vector3.ONE, 0.2)
	# Head, raised up at the front.
	var head := _seg(b, segs, Vector3(0, 0.72, 0.62))
	sphere(head, 0.36, green.lightened(0.08), Vector3.ZERO)
	face(head, Vector3(0, 0.04, 0.3), 0.13, 0.11)
	sphere(head, 0.05, Color(0.25, 0.1, 0.05), Vector3(0, -0.14, 0.33), Vector3(1.8, 0.7, 0.5))
	for side: float in [-1.0, 1.0]:
		sphere(head, 0.055, Color(1.0, 0.55, 0.45), Vector3(side * 0.22, -0.08, 0.27))
	# Neck filling the gap between body and head.
	sphere(_seg(b, segs, Vector3(0, 0.46, 0.45)), 0.25, green, Vector3.ZERO)
	segs.erase(head)
	segs.append(head)
	for side: float in [-1.0, 1.0]:
		var ap := Vector3(side * 0.12, 1.02, 0.6)
		var ant := pivot(b, "AntL" if side < 0.0 else "AntR", ap)
		cylinder(ant, 0.025, 0.32, dark, Vector3(side * 0.06, 0.14, 0), Vector3(0, 0, -side * 0.4))
		sphere(ant, 0.065, yellow, Vector3(side * 0.13, 0.3, 0), Vector3.ONE, 0.3)
	b.set_meta("segs", segs)


## Plume: a big round robin with a red-orange breast, folding wings, a fanned tail
## and thin orange legs. Built heavy, to match its huge health.
static func _plume(b: Node3D) -> void:
	var brown := Color(0.5, 0.38, 0.3)
	var breast := Color(0.92, 0.45, 0.22)
	var cream := Color(0.98, 0.92, 0.8)
	var leg := Color(0.95, 0.6, 0.25)
	# Legs hang from the hips so they can step.
	for side: float in [-1.0, 1.0]:
		var hip := pivot(b, "LegL" if side < 0.0 else "LegR", Vector3(side * 0.2, 0.36, 0.05))
		cylinder(hip, 0.04, 0.34, leg, Vector3(0, -0.17, 0))
		for t in 3:
			cylinder(hip, 0.03, 0.18, leg, Vector3((t - 1) * 0.06, -0.33, 0.08), Vector3(PI / 2.0, (t - 1) * 0.5, 0))
	# Round body and belly.
	sphere(b, 0.6, brown, Vector3(0, 0.86, -0.05), Vector3(1.0, 0.92, 1.05))
	sphere(b, 0.5, breast, Vector3(0, 0.84, 0.3), Vector3(0.9, 0.95, 0.66))
	sphere(b, 0.3, cream, Vector3(0, 0.56, 0.38), Vector3(1.0, 0.6, 0.55))
	# Tail fan.
	for k in 3:
		sphere(b, 0.2, brown.darkened(0.15), Vector3((k - 1) * 0.15, 0.95, -0.72), Vector3(0.6, 0.15, 1.5)).rotation = Vector3(-0.6, (k - 1) * 0.35, 0)
	# Wings hinge at the shoulders.
	for side: float in [-1.0, 1.0]:
		var w := pivot(b, "WingL" if side < 0.0 else "WingR", Vector3(side * 0.52, 1.08, -0.02))
		sphere(w, 0.36, brown.darkened(0.08), Vector3(side * 0.04, -0.24, -0.06), Vector3(0.22, 0.9, 1.0))
		sphere(w, 0.22, brown.darkened(0.25), Vector3(side * 0.08, -0.44, -0.24), Vector3(0.25, 0.6, 1.0))
	# Head with beak, eyes and a little crest, hinged at the neck so it can peck.
	var head := pivot(b, "Head", Vector3(0, 1.25, 0.08))
	var hc := Vector3(0, 0.25, 0.04)
	sphere(head, 0.36, brown, hc)
	sphere(head, 0.27, breast, hc + Vector3(0, -0.12, 0.14), Vector3(1.0, 0.8, 0.7))
	face(head, hc + Vector3(0, 0.06, 0.3), 0.13, 0.1)
	cone(head, 0.09, 0.22, Color(1.0, 0.78, 0.2), hc + Vector3(0, -0.06, 0.43), Vector3(PI / 2.0, 0, 0))
	for k in 3:
		sphere(head, 0.09, brown.darkened(0.15), hc + Vector3(0, 0.34 + k * 0.02, -0.05 - k * 0.1), Vector3(0.4, 1.0, 0.6)).rotation.x = -0.5 - k * 0.2
	# Built at a roomy size, then shrunk so it stands only a little taller than the others.
	for c in b.get_children():
		(c as Node3D).position *= 0.82
		(c as Node3D).scale *= 0.82


static func _dune_scorpion(b: Node3D, r: float) -> void:
	var amber := Color("eb8c32")
	var shell := Color("873633")
	var jewel := Color("65ffdb")
	sphere(b, r, shell, Vector3.UP * r * 0.62, Vector3(0.95, 0.63, 1.05))
	for i in 3:
		sphere(b, r * 0.76, amber, Vector3(0, 0.8, -0.52 + i * 0.44) * r, Vector3(1, 0.61, 0.48))
	for side: float in [-1.0, 1.0]:
		for i in 3:
			cylinder(b, r * 0.1, r * 0.95, shell, Vector3(side * 0.96, 0.32, 0.4 * i - 0.5) * r, Vector3(0, 0, side * 0.91))
		sphere(b, r * 0.38, amber, Vector3(side, 0.63, 0.89) * r, Vector3(0.95, 0.92, 1.25))
		for k: float in [-1.0, 1.0]:
			cone(b, r * 0.16, r * 0.57, shell, Vector3(side + k * 0.17, 0.66, 1.37) * r, Vector3(1.57, -k * 0.28, 0))
		sphere(b, r * 0.13, jewel, Vector3(side * 0.27, 0.92, 0.94) * r, Vector3.ONE, 2.0)
	var tail := Node3D.new()
	tail.name = "Tail"
	b.add_child(tail)
	for i in 6:
		var angle := float(i) * 0.52
		sphere(tail, r * (0.27 - 0.015 * i), amber if i % 2 else shell, Vector3(0, 1.35 - cos(angle) * 0.75, -0.7 - sin(angle) * 0.75) * r)
	cone(tail, r * 0.23, r * 0.85, jewel, Vector3(0, 1.95, -0.58) * r, Vector3(2.0, 0, 0), 1.2)


static func _luna_moth(b: Node3D, r: float) -> void:
	var mint := Color("82ffd5")
	var velvet := Color("442960")
	sphere(b, r * 0.62, velvet, Vector3.UP * r, Vector3(1.0, 1.36, 1.0))
	sphere(b, r * 0.51, Color("fff0c9"), Vector3(0, 1.25, 0.37) * r)
	for side: float in [-1.0, 1.0]:
		var wing := Node3D.new()
		wing.name = "LeftWing" if side < 0 else "RightWing"
		b.add_child(wing)
		for i in 2:
			var scale_factor := 1.0 if i == 0 else 0.75
			var pos := Vector3(side * scale_factor, 1.4 - i * 0.76, 0) * r
			var shape := Vector3(1.0, 0.67, 0.17)
			var angle := side * (0.56 - i * 1.23)
			sphere(wing, r * scale_factor, velvet, pos, shape).rotation.z = angle
			sphere(wing, r * scale_factor * 0.84, Color("987aff"), pos + Vector3.BACK * r * 0.05, shape).rotation.z = angle
			sphere(wing, r * 0.23 * scale_factor, mint, pos + Vector3.BACK * r * 0.19, Vector3(1, 1, 0.2), 1.3)
		sphere(b, r * 0.13, velvet, Vector3(side * 0.2, 1.26, 0.83) * r)
		cone(b, r * 0.09, r * 0.73, mint, Vector3(side * 0.35, 1.82, 0.33) * r, Vector3(0, 0, -side * 0.58), 1.0)


static func _blight_eye(b: Node3D, r: float) -> void:
	var ember := Color("ff407d")
	var night := Color("291937")
	var center := Vector3.UP * r
	sphere(b, r * 0.92, night, center)
	sphere(b, r * 0.63, Color("ffd87d"), center + Vector3.BACK * r * 0.55, Vector3(1, 0.92, 0.6), 1.1)
	sphere(b, r * 0.46, ember, center + Vector3.BACK * r * 0.82, Vector3(1, 1, 0.4), 1.4)
	sphere(b, r * 0.37, night, center + Vector3.BACK * r, Vector3(0.35, 1, 0.22))
	var crown := Node3D.new()
	crown.name = "Crown"
	crown.position = center
	b.add_child(crown)
	for i in 10:
		var angle := TAU * i / 10.0
		var axis := Vector3.UP.rotated(Vector3.BACK, angle)
		cone(crown, r * 0.24, r * 0.78, Color("773c98"), axis * r * 1.12, Vector3(0, 0, angle))
		sphere(crown, r * 0.11, ember, axis * r * 0.94 + Vector3.BACK * r * 0.2, Vector3.ONE, 1.8)
