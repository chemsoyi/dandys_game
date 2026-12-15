## Loaded with preload() as HeroAnim by player.gd and main.gd.
extends RefCounted
## Per-guardian walk / idle / flight animation for the parts named in CharacterModel
## (LegL/R, ArmL/R, WingL/R, AntL/R, Cap, Upper, and the "leaves" / "lobes" lists).
##
## `walk` is 0 when standing still and 1 when walking at full speed (blend in between).
## Returns the extra bob height and side-to-side roll for the whole body.


static func animate(body: Node3D, id: String, t: float, walk: float, flying: bool) -> Vector2:
	var y := 0.0
	var roll := 0.0
	match id:
		"thistle":
			# Leaves and leafy arms flutter in the breeze, harder while walking.
			var leaves: Array = body.get_meta("leaves", [])
			for i in leaves.size():
				(leaves[i] as Node3D).rotation.z = sin(t * (3.0 + 5.0 * walk) + i * 1.3) * (0.12 + 0.22 * walk)
			_arms_z(body, sin(t * (2.5 + 6.0 * walk)) * (0.15 + 0.3 * walk))
			y = absf(sin(t * 9.0)) * 0.08 * walk
		"glim":
			# Gentle flutter normally; hard and fast while flying.
			_wings(body, 26.0 if flying else 7.0, 1.0 if flying else 0.28, t)
		"cobble":
			# Slow, heavy swing of feet and hands, with a gentle waddle.
			var sw := sin(t * 4.5)
			_legs_x(body, sw * 0.5 * walk)
			_arms_x(body, -sw * 0.45 * walk)
			roll = sw * 0.06 * walk
			y = absf(sw) * 0.04 * walk
		"lilypip":
			# Small hops as it goes, and a tiny idle bounce.
			y = absf(sin(t * 7.0)) * 0.24 * walk + absf(sin(t * 2.0)) * 0.02 * (1.0 - walk)
		"puffcap":
			# Bouncy walk; the cap wobbles and waves on top.
			y = absf(sin(t * 8.0)) * (0.14 * walk + 0.02)
			var cap := body.get_node_or_null("Cap") as Node3D
			if cap:
				cap.rotation.x = sin(t * 5.0) * (0.06 + 0.12 * walk)
				cap.rotation.z = sin(t * 4.3 + 1.0) * (0.05 + 0.1 * walk)
		"zephyr":
			# The leaves paddle in a wave, carrying the swaying stem and puffball along.
			var leaves: Array = body.get_meta("leaves", [])
			var spd := 2.0 + 6.0 * walk
			for i in leaves.size():
				(leaves[i] as Node3D).rotation.z = sin(t * spd + i * TAU / 5.0) * (0.1 + 0.35 * walk)
			var up := body.get_node_or_null("Upper") as Node3D
			if up:
				up.rotation.z = sin(t * spd) * 0.12 * walk + sin(t * 1.5) * 0.03
				up.rotation.x = sin(t * spd + 1.0) * 0.05 * walk
			y = absf(sin(t * spd)) * 0.08 * walk
		"prickle":
			# The pot hops along; the cactus arms wave a little.
			y = absf(sin(t * 8.0)) * 0.22 * walk
			for side: float in [-1.0, 1.0]:
				var arm := body.get_node_or_null("ArmL" if side < 0.0 else "ArmR") as Node3D
				if arm:
					arm.rotation.z = side * sin(t * (2.0 + 4.0 * walk) + side) * (0.12 + 0.2 * walk)
		"buzzby":
			# Wings buzz like a bumblebee (harder while flying); antennae wave about.
			_wings(body, 75.0 if flying else 50.0, 0.75 if flying else 0.35, t)
			for side: float in [-1.0, 1.0]:
				var ant := body.get_node_or_null("AntL" if side < 0.0 else "AntR") as Node3D
				if ant:
					ant.rotation.x = sin(t * 3.0 + side) * 0.25
					ant.rotation.z = sin(t * 2.3 + side * 2.0) * 0.2
			y = absf(sin(t * 9.0)) * 0.06 * walk
		"sprig":
			# A proper stride on its twig legs, and the leaf tips blow in the wind.
			var sw := sin(t * 10.0)
			_legs_x(body, sw * 0.6 * walk)
			_arms_x(body, -sw * 0.5 * walk)
			var lobes: Array = body.get_meta("lobes", [])
			for i in lobes.size():
				(lobes[i] as Node3D).rotation.x = sin(t * (3.0 + 4.0 * walk) + i * 1.1) * (0.1 + 0.15 * walk)
			y = absf(sw) * 0.06 * walk
		"gourdon":
			# Big stomping steps (each foot lifts, then slams down) and swinging arms.
			var ph := t * 6.0
			for side: float in [-1.0, 1.0]:
				var leg := body.get_node_or_null("LegL" if side < 0.0 else "LegR") as Node3D
				if leg:
					var lift := maxf(0.0, sin(ph) * -side) * 0.2 * walk
					leg.position.y = 0.06 + lift
					leg.rotation.x = -lift * 1.5
			_arms_x(body, sin(ph) * 0.3 * walk)
			roll = sin(ph) * 0.05 * walk
			y = absf(cos(ph)) * 0.04 * walk
		"wriggle":
			# A wave runs from the tail to the head, swaying the body side to side.
			var segs: Array = body.get_meta("segs", [])
			var spd := 3.0 + 7.0 * walk
			for i in segs.size():
				var sg := segs[i] as Node3D
				var k := float(i) / float(maxi(segs.size() - 1, 1))
				sg.position = (sg.get_meta("base") as Vector3) + Vector3(
					sin(t * spd - i * 0.8) * (0.03 + 0.1 * walk) * (0.4 + k),
					absf(sin(t * spd - i * 0.8)) * 0.05 * walk, 0.0)
			y = absf(sin(t * spd)) * 0.03 * walk
		"munch":
			# Humps ripple along the body from tail to head; antennae bob.
			var segs: Array = body.get_meta("segs", [])
			var spd := 2.0 + 8.0 * walk
			for i in segs.size():
				var sg := segs[i] as Node3D
				var hump := maxf(0.0, sin(t * spd - i * 0.9))
				sg.position = (sg.get_meta("base") as Vector3) + Vector3(0.0, hump * (0.02 + 0.14 * walk), 0.0)
			for side: float in [-1.0, 1.0]:
				var ant := body.get_node_or_null("AntL" if side < 0.0 else "AntR") as Node3D
				if ant:
					ant.rotation.x = sin(t * 4.0 + side) * 0.3
					ant.rotation.z = sin(t * 3.1 + side * 2.0) * 0.15
		"plume":
			# A heavy waddle; wings rest with a ruffle, and beat hard while flying.
			var sw := sin(t * 7.0)
			if flying:
				_wings(body, 14.0, 0.9, t)
				# Legs tucked back in flight.
				for leg_name: String in ["LegL", "LegR"]:
					var lg := body.get_node_or_null(leg_name) as Node3D
					if lg:
						lg.rotation.x = 0.7
			else:
				_wings(body, 3.0, 0.08 + 0.1 * walk, t)
				_legs_x(body, sw * 0.55 * walk)
				roll = sw * 0.09 * walk
				y = absf(sw) * 0.06 * walk
	return Vector2(y, roll)


## Opposite swing for LegL / LegR around the hip (forward / back).
static func _legs_x(body: Node3D, a: float) -> void:
	var l := body.get_node_or_null("LegL") as Node3D
	var r := body.get_node_or_null("LegR") as Node3D
	if l:
		l.rotation.x = a
	if r:
		r.rotation.x = -a


static func _arms_x(body: Node3D, a: float) -> void:
	var l := body.get_node_or_null("ArmL") as Node3D
	var r := body.get_node_or_null("ArmR") as Node3D
	if l:
		l.rotation.x = a
	if r:
		r.rotation.x = -a


## Arms flapping up and down together (mirrored).
static func _arms_z(body: Node3D, a: float) -> void:
	var l := body.get_node_or_null("ArmL") as Node3D
	var r := body.get_node_or_null("ArmR") as Node3D
	if l:
		l.rotation.z = -a
	if r:
		r.rotation.z = a


static func _wings(body: Node3D, speed: float, amp: float, t: float) -> void:
	var flap := sin(t * speed) * amp
	var l := body.get_node_or_null("WingL") as Node3D
	var r := body.get_node_or_null("WingR") as Node3D
	if l:
		l.rotation.z = flap
	if r:
		r.rotation.z = -flap
