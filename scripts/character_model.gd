class_name CharacterModel
extends RefCounted
## Builds chunky, toy-like 3D models for the guardians and the Blight from primitive meshes.
## Every model faces +Z and has a child named "Body" that scripts animate.


static func mat(color: Color, glow: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = 0.55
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
		_:
			_lilypip(body)
	return root


static func _thistle(b: Node3D) -> void:
	var purple := Color(0.6, 0.35, 0.85)
	var light := Color(0.84, 0.64, 1.0)
	var green := Color(0.32, 0.64, 0.3)
	sphere(b, 0.15, green.darkened(0.15), Vector3(-0.2, 0.1, 0.05), Vector3(1.0, 0.7, 1.3))
	sphere(b, 0.15, green.darkened(0.15), Vector3(0.2, 0.1, 0.05), Vector3(1.0, 0.7, 1.3))
	sphere(b, 0.32, green, Vector3(0, 0.38, 0), Vector3(1.25, 0.75, 1.25))
	for i in 6:
		var piv := Node3D.new()
		piv.position = Vector3(0, 0.4, 0)
		piv.rotation.y = TAU * i / 6.0
		b.add_child(piv)
		sphere(piv, 0.16, green.darkened(0.1), Vector3(0.34, 0.0, 0.0), Vector3(1.4, 0.35, 0.7))
	sphere(b, 0.5, purple, Vector3(0, 0.88, 0))
	for i in 12:
		var piv := Node3D.new()
		piv.position = Vector3(0, 1.0, 0)
		piv.rotation.y = TAU * i / 12.0
		b.add_child(piv)
		cone(piv, 0.07, 0.36, light, Vector3(0.42, 0.05 + 0.12 * (i % 2), 0.0), Vector3(0.0, 0.0, -0.9))
	for i in 3:
		cone(b, 0.06, 0.42, Color(1.0, 0.55, 0.8), Vector3((i - 1) * 0.12, 1.45, 0.0), Vector3(0.0, 0.0, -(i - 1) * 0.35))
	sphere(b, 0.14, green, Vector3(-0.52, 0.62, 0.05), Vector3(0.6, 0.35, 1.1))
	sphere(b, 0.14, green, Vector3(0.52, 0.62, 0.05), Vector3(0.6, 0.35, 1.1))
	face(b, Vector3(0, 0.93, 0.43), 0.17, 0.12)
	sphere(b, 0.06, Color(0.35, 0.1, 0.3), Vector3(0, 0.74, 0.47), Vector3(1.6, 0.6, 0.5))
	sphere(b, 0.06, Color(1.0, 0.6, 0.78), Vector3(-0.3, 0.78, 0.4))
	sphere(b, 0.06, Color(1.0, 0.6, 0.78), Vector3(0.3, 0.78, 0.4))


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


static func _cobble(b: Node3D) -> void:
	var stone := Color(0.6, 0.6, 0.64)
	var moss := Color(0.4, 0.72, 0.32)
	sphere(b, 0.2, stone.darkened(0.15), Vector3(-0.28, 0.14, 0.05), Vector3(1.1, 0.7, 1.3))
	sphere(b, 0.2, stone.darkened(0.15), Vector3(0.28, 0.14, 0.05), Vector3(1.1, 0.7, 1.3))
	sphere(b, 0.62, stone, Vector3(0, 0.72, 0), Vector3(1.12, 0.95, 1.0))
	sphere(b, 0.5, moss, Vector3(0, 1.12, -0.05), Vector3(1.2, 0.42, 1.15))
	cylinder(b, 0.02, 0.22, Color(0.3, 0.55, 0.25), Vector3(0.18, 1.38, 0.0))
	sphere(b, 0.09, Color(1.0, 0.62, 0.78), Vector3(0.18, 1.5, 0.0), Vector3.ONE, 0.3)
	sphere(b, 0.22, stone.darkened(0.08), Vector3(-0.74, 0.62, 0.05))
	sphere(b, 0.22, stone.darkened(0.08), Vector3(0.74, 0.62, 0.05))
	sphere(b, 0.08, stone.darkened(0.25), Vector3(0.38, 0.45, 0.47))
	sphere(b, 0.06, stone.darkened(0.25), Vector3(-0.42, 0.95, 0.4))
	face(b, Vector3(0, 0.84, 0.56), 0.21, 0.13)
	sphere(b, 0.06, Color(0.2, 0.15, 0.2), Vector3(0, 0.62, 0.62), Vector3(2.0, 0.5, 0.5))


static func _lilypip(b: Node3D) -> void:
	var green := Color(0.36, 0.8, 0.42)
	var belly := Color(0.88, 0.96, 0.7)
	for side: float in [-1.0, 1.0]:
		sphere(b, 0.2, green.darkened(0.1), Vector3(side * 0.38, 0.2, -0.12), Vector3(0.9, 0.6, 1.4))
		sphere(b, 0.1, green.darkened(0.1), Vector3(side * 0.22, 0.07, 0.32), Vector3(1.3, 0.5, 1.3))
		sphere(b, 0.2, green, Vector3(side * 0.23, 0.9, 0.1))
		sphere(b, 0.06, Color(1.0, 0.55, 0.65), Vector3(side * 0.34, 0.6, 0.36))
	sphere(b, 0.5, green, Vector3(0, 0.5, 0), Vector3(1.12, 0.82, 1.0))
	sphere(b, 0.38, belly, Vector3(0, 0.42, 0.2), Vector3(1.0, 0.8, 0.6))
	face(b, Vector3(0, 0.93, 0.25), 0.23, 0.13)
	sphere(b, 0.07, Color(0.3, 0.1, 0.15), Vector3(0, 0.66, 0.47), Vector3(3.0, 0.5, 0.4))
	cylinder(b, 0.24, 0.04, Color(0.2, 0.55, 0.3), Vector3(0, 1.02, -0.08), Vector3(0.25, 0.0, 0.0))
	sphere(b, 0.08, Color(1.0, 0.6, 0.8), Vector3(0.05, 1.08, -0.08), Vector3.ONE, 0.3)


# ---------------------------------------------------------------- the Blight

static func build_enemy(kind: String, r: float) -> Node3D:
	var parts := _new_root()
	var root: Node3D = parts[0]
	var b: Node3D = parts[1]
	match kind:
		"slime":
			var c := Color(0.3, 0.24, 0.32)
			sphere(b, r, c, Vector3(0, r * 0.8, 0), Vector3(1.0, 0.8, 1.0))
			sphere(b, r * 0.25, Color(0.6, 0.85, 0.2), Vector3(r * 0.35, r * 1.2, r * 0.25), Vector3.ONE, 0.6)
			sphere(b, r * 0.15, Color(0.6, 0.85, 0.2), Vector3(-r * 0.4, r * 0.9, r * 0.45), Vector3.ONE, 0.6)
			face(b, Vector3(0, r * 1.05, r * 0.78), r * 0.32, r * 0.24, true)
		"runner":
			var c := Color(0.86, 0.33, 0.22)
			sphere(b, r, c, Vector3(0, r, 0), Vector3(1.0, 0.9, 1.2))
			for side: float in [-1.0, 1.0]:
				cone(b, r * 0.22, r * 0.8, Color(0.3, 0.1, 0.1), Vector3(side * r * 0.4, r * 1.75, 0.0), Vector3(0.0, 0.0, -side * 0.4))
				cylinder(b, r * 0.08, r * 0.6, Color(0.3, 0.1, 0.1), Vector3(side * r * 0.5, r * 0.2, r * 0.3))
				cylinder(b, r * 0.08, r * 0.6, Color(0.3, 0.1, 0.1), Vector3(side * r * 0.5, r * 0.2, -r * 0.3))
			face(b, Vector3(0, r * 1.1, r * 1.05), r * 0.35, r * 0.25, true)
		"brute":
			var c := Color(0.32, 0.14, 0.38)
			sphere(b, r, c, Vector3(0, r * 0.85, 0), Vector3(1.1, 0.85, 1.1), 0.1)
			for i in 8:
				var piv := Node3D.new()
				piv.position = Vector3(0, r * 1.0, 0)
				piv.rotation.y = TAU * i / 8.0
				b.add_child(piv)
				cone(piv, r * 0.15, r * 0.6, Color(0.6, 0.75, 0.3), Vector3(r * 0.85, 0.0, 0.0), Vector3(0.0, 0.0, -1.1))
			face(b, Vector3(0, r * 0.95, r * 0.9), r * 0.3, r * 0.2, true)
		"boss":
			cylinder(b, r * 0.55, r * 1.3, Color(0.92, 0.86, 0.74), Vector3(0, r * 0.65, 0))
			sphere(b, r * 1.15, Color(0.72, 0.14, 0.22), Vector3(0, r * 1.45, 0), Vector3(1.0, 0.55, 1.0))
			for i in 9:
				var a := TAU * i / 9.0
				var rr := r * (0.45 if i % 2 == 0 else 0.8)
				sphere(b, r * 0.14, Color(1, 0.96, 0.9), Vector3(cos(a) * rr, r * 1.72, sin(a) * rr), Vector3(1.0, 0.4, 1.0))
			for i in 5:
				var a := TAU * i / 5.0
				cone(b, r * 0.1, r * 0.4, Color(1.0, 0.8, 0.2), Vector3(cos(a) * r * 0.3, r * 2.1, sin(a) * r * 0.3), Vector3.ZERO, 0.8)
			face(b, Vector3(0, r * 0.85, r * 0.52), r * 0.2, r * 0.15, true)
			sphere(b, r * 0.1, Color(0.25, 0.05, 0.1), Vector3(0, r * 0.5, r * 0.55), Vector3(2.2, 0.8, 0.5))
	return root
