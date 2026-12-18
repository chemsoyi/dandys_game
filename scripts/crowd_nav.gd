extends RefCounted
## Steering for walking Blight around platforms, so crowds flow past them instead of heaping
## against the near side.

## Extra room kept from a platform's edge when passing it.
const CLEAR := 0.35
## How far ahead a platform starts to bend the path.
const LOOKAHEAD := 4.0
## Within this distance of a platform's foot, Blight circles a guardian standing on top.
const RING_BAND := 2.5


## The walking direction `move` bent around the nearest platform between `from` and `goal`.
## A guardian standing on a platform cannot be reached, so the Blight walks around its foot
## (in its own `side` direction) and spreads out, instead of stacking up on the near side.
static func detour(from: Vector3, goal: Vector3, move: Vector3, obstacles: Array, body_r: float, side: float) -> Vector3:
	var to := Vector3(goal.x - from.x, 0.0, goal.z - from.z)
	var dist := to.length()
	if dist < 0.01 or move.length_squared() < 0.0001:
		return move
	var dir := to / dist
	var best_along := INF
	var steer := Vector3.ZERO
	for o: Dictionary in obstacles:
		var c: Vector3 = o["pos"]
		var r := float(o["r"])
		var rim := r + body_r + CLEAR
		var off := Vector3(c.x - from.x, 0.0, c.z - from.z)
		if Vector2(goal.x - c.x, goal.z - c.z).length() < r:
			var d := off.length()
			if d < rim + RING_BAND and d > 0.01:
				var tangent := Vector3(-off.z, 0.0, off.x) / d * side
				var hold := clampf((rim + 0.4 - d) * 0.8, -0.6, 0.6)
				return (tangent - off / d * hold).normalized() * move.length()
			continue
		var along := off.dot(dir)
		if along <= 0.0 or along - rim > LOOKAHEAD or along > dist + rim or along >= best_along:
			continue
		var lateral := off - dir * along
		var miss := lateral.length()
		if miss >= rim:
			continue
		var away := -lateral / miss if miss > 0.05 else dir.cross(Vector3.UP) * side
		var urgency := clampf(1.0 - (along - rim) / LOOKAHEAD, 0.2, 1.0)
		best_along = along
		steer = away * urgency * 1.6
	if steer == Vector3.ZERO:
		return move
	return (move.normalized() + steer).normalized() * move.length()
