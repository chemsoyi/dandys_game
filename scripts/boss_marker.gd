class_name BossMarker
extends Polygon2D
## Arrow at the screen edge pointing to a boss that is out of view.


var main: Node


func _init(owner_main: Node) -> void:
	main = owner_main
	polygon = PackedVector2Array([Vector2(22, 0), Vector2(-12, -16), Vector2(-5, 0), Vector2(-12, 16)])
	color = Color(1.0, 0.3, 0.32)
	var rim := Line2D.new()
	rim.points = polygon
	rim.closed = true
	rim.width = 3.0
	rim.default_color = Color("fff3c4")
	add_child(rim)
	scale = Vector2.ONE * 1.5
	visible = false


func _process(_delta: float) -> void:
	track(main.get("world"))


## Show or hide the arrow for the running world (or null).
func track(world) -> void:
	var b = world._alive_boss() if world != null and world.boss_spawned and not get_tree().paused else null
	if b == null:
		visible = false
		return
	var cam: Camera3D = world.camera
	var at: Vector3 = b.global_position + Vector3.UP * 1.5
	var size := get_viewport().get_visible_rect().size
	# Keep the arrow clear of the top HUD and above the boss bar.
	var area := Rect2(Vector2(60, 110), size - Vector2(120, 230))
	var behind := cam.is_position_behind(at)
	var point := cam.unproject_position(at)
	visible = behind or not Rect2(Vector2.ZERO, size).grow(-30).has_point(point)
	if visible:
		var dir := point - size / 2.0
		if behind:
			dir = -dir
		position = edge_point(area, dir)
		rotation = dir.angle()


## Where a ray from the middle of `area` in direction `dir` leaves it.
static func edge_point(area: Rect2, dir: Vector2) -> Vector2:
	var c := area.get_center()
	if dir.length_squared() < 0.0001:
		return Vector2(c.x, area.end.y)
	var half := area.size / 2.0
	var t := minf(half.x / absf(dir.x) if dir.x != 0.0 else INF, half.y / absf(dir.y) if dir.y != 0.0 else INF)
	return c + dir * t
