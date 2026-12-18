## Loaded with preload() as TouchControls by main.gd.
extends Control

const TOUCH_HINTS := ["Left thumb: move     DASH: dodge     Swipe the right side: turn the camera",
	"JUMP onto enemies to stomp     Tap JUMP again in mid-air to pound     Glim, Buzzby & Plume: hold JUMP to fly"]
const KEY_HINTS := ["Move: WASD     Jump: Space / Enter (land on enemies to stomp!)     Ground pound: tap Jump in mid-air     Dash: Shift",
	"Glim, Buzzby & Plume: hold Jump in mid-air to fly     Rotate camera: Q / E     Pause: Esc     Music: M"]
## On-screen controls for phones and tablets: a floating joystick on the left, JUMP and DASH
## on the right, a pause button in the top corner, and swiping the empty right side turns the
## camera. Every finger is tracked on its own, so moving and jumping work at the same time.
## It presses the same input actions as the keyboard, so the guardian needs no special handling.

signal pause_pressed

const STICK_RADIUS := 70.0
const JUMP_RADIUS := 64.0
const DASH_RADIUS := 46.0
const PAUSE_RADIUS := 30.0
## Buttons catch touches a little outside their edge, since thumbs are not precise.
const HIT_MARGIN := 1.25
## Camera turn in radians per unit swiped.
const SWIPE_TURN := 0.007
const MOVE_ACTIONS := ["move_left", "move_right", "move_up", "move_down"]

var world
# Only scale the artwork. Thumb targets and joystick travel stay predictable.
var button_scale := 0.85
var button_opacity := 0.35
## What each finger is doing: touch index -> "stick", "jump", "dash", "camera" or "none".
var fingers := {}
var stick_origin := Vector2.ZERO
var stick := Vector2.ZERO


## The two lines of control hints on the title screen.
static func hints(touch: bool) -> Array:
	return TOUCH_HINTS if touch else KEY_HINTS


## A clear scrollbar under a card strip, showing that more cards lie to the side and which part is in view.
## Sideways strips get a ‹ and › button at either end that scroll about one card. Each fades
## out when there is nothing more that way, so cut-off cards clearly mean "more this way".
static func arrow_strip(parent: Control, sc: ScrollContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var arrows: Array[Button] = []
	for dir: int in [-1, 1]:
		var b := Button.new()
		b.text = "‹" if dir < 0 else "›"
		b.custom_minimum_size = Vector2(38, 0)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 30)
		b.pressed.connect(func() -> void:
			var goal := sc.scroll_horizontal + roundi(dir * maxf(sc.size.x * 0.6, 120.0))
			sc.create_tween().tween_property(sc, "scroll_horizontal", goal, 0.2))
		arrows.append(b)
	row.add_child(arrows[0])
	row.add_child(sc)
	row.add_child(arrows[1])
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bar := sc.get_h_scroll_bar()
	var refresh := func(_value: float = 0.0) -> void:
		var more := scroll_room(sc.scroll_horizontal, bar.max_value, sc.size.x)
		arrows[0].modulate.a = 1.0 if more.x else 0.25
		arrows[1].modulate.a = 1.0 if more.y else 0.25
	bar.value_changed.connect(refresh)
	bar.changed.connect(refresh)
	sc.resized.connect(refresh)


## Whether a strip scrolled to `at` (content `width`, view `view`) has more on the left (x) and right (y).
static func scroll_room(at: float, width: float, view: float) -> Vector2i:
	return Vector2i(1 if at > 2.0 else 0, 1 if at + view < width - 2.0 else 0)


static func show_scroll(sc: ScrollContainer) -> void:
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	var bar := sc.get_h_scroll_bar()
	bar.custom_minimum_size.y = 10
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.06, 0.12, 0.17, 0.6)
	track.set_corner_radius_all(5)
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(1.0, 0.86, 0.35)
	grab.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("scroll", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, grab)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func jump_center() -> Vector2:
	return size - Vector2(104.0, 108.0)


func dash_center() -> Vector2:
	return size - Vector2(232.0, 74.0)


func power_center() -> Vector2:
	return size - Vector2(229, 194)


func pause_center() -> Vector2:
	return Vector2(size.x - 48.0, 56.0)


func _notification(what: int) -> void:
	# A pause, a level-up card, a lost window or a switch to the keyboard must never
	# leave the guardian running or flying on its own.
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_EXIT_TREE, NOTIFICATION_VISIBILITY_CHANGED,
			NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		release_all()


func release_all() -> void:
	for index: int in fingers.keys():
		_lift(index)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		_lift(event.index)
		if event.pressed:
			_touch(event.index, event.position)
	elif event is InputEventScreenDrag:
		if not fingers.has(event.index):
			# A thumb that stayed down through a level-up picks up the joystick again.
			if _in_stick_area(event.position) and not "stick" in fingers.values():
				_touch(event.index, event.position)
		elif fingers[event.index] == "stick":
			_move_stick(event.position)
		elif fingers[event.index] == "camera":
			world.cam_yaw_target -= event.relative.x * SWIPE_TURN


func _in_stick_area(pos: Vector2) -> bool:
	return pos.x < size.x * 0.45


func _touch(index: int, pos: Vector2) -> void:
	var role := "camera"
	if pos.distance_to(pause_center()) < PAUSE_RADIUS * HIT_MARGIN:
		pause_pressed.emit()
		return
	if pos.distance_to(jump_center()) < JUMP_RADIUS * HIT_MARGIN:
		role = "jump"
	elif pos.distance_to(dash_center()) < DASH_RADIUS * HIT_MARGIN:
		role = "dash"
	elif pos.distance_to(power_center()) < 52.0:
		role = "ultimate"
	elif _in_stick_area(pos):
		role = "stick"
	if role != "camera" and role in fingers.values():
		role = "none"  # a second finger on the same control does nothing
	fingers[index] = role
	if role == "stick":
		# Keep the whole ring on screen even when the thumb lands near the edge.
		var room := Vector2(STICK_RADIUS, STICK_RADIUS) * 0.8
		stick_origin = pos.clamp(room, (size - room).max(room))
		_move_stick(pos)
	elif role in ["jump", "dash", "ultimate"]:
		Input.action_press(role)


func _lift(index: int) -> void:
	var role: String = fingers.get(index, "none")
	fingers.erase(index)
	if role == "stick":
		stick = Vector2.ZERO
		for action: String in MOVE_ACTIONS:
			Input.action_release(action)
	elif role in ["jump", "dash", "ultimate"]:
		Input.action_release(role)


func _move_stick(pos: Vector2) -> void:
	stick = ((pos - stick_origin) / STICK_RADIUS).limit_length(1.0)
	var amounts := [-stick.x, stick.x, -stick.y, stick.y]
	for i in MOVE_ACTIONS.size():
		if amounts[i] > 0.0:
			Input.action_press(MOVE_ACTIONS[i], amounts[i])
		else:
			Input.action_release(MOVE_ACTIONS[i])


# ---------------------------------------------------------------- drawing

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if world == null or world.player == null:
		return
	var p = world.player
	var held := fingers.values()
	var using := "stick" in held
	var origin := stick_origin if using else Vector2(130.0, size.y - 130.0)
	_disc(origin, STICK_RADIUS, Color(1, 1, 1), 0.22 if using else 0.12)
	draw_circle(origin + stick * STICK_RADIUS, 30.0, Color(1, 1, 1, 0.75 if using else 0.35), true, -1.0, true)

	var jump_size := JUMP_RADIUS * button_scale
	var dash_size := DASH_RADIUS * button_scale
	_disc(jump_center(), jump_size, Color(0.45, 0.85, 0.4), 0.85 if "jump" in held else button_opacity)
	if p.can_fly:
		_ring(jump_center(), jump_size + 8.0, p.fly_meter / p.fly_max, Color(1.0, 0.85, 0.3))
	_caption(jump_center(), "JUMP", roundi(26 * button_scale))

	var ready_amount := 1.0 - clampf(p.dash_cd / p.dash_cooldown_max, 0.0, 1.0)
	_disc(dash_center(), dash_size, Color(0.3, 0.8, 0.85), (0.85 if "dash" in held else button_opacity) if ready_amount >= 1.0 else 0.15)
	if ready_amount < 1.0:
		_ring(dash_center(), dash_size + 6.0, ready_amount, Color(0.4, 0.95, 0.9))
	_caption(dash_center(), "DASH", roundi(20 * button_scale))

	var ready: bool = p.power.charge >= 100
	var r := 46.0 * button_scale
	_disc(power_center(), r, Color("663791"), 0.82 if ready else button_opacity)
	_ring(power_center(), r + 5, p.power.charge / 100.0, Color("ffdf68"))
	# Always named: "CAST", with the charge underneath until it is ready.
	_caption(power_center() - Vector2(0, 0 if ready else 9 * button_scale), "CAST", roundi(20 * button_scale))
	if not ready:
		_caption(power_center() + Vector2(0, 13 * button_scale), "%d%%" % int(p.power.charge), roundi(14 * button_scale))
	_disc(pause_center(), PAUSE_RADIUS, Color(0.1, 0.07, 0.12), 0.55)
	for side: float in [-1.0, 1.0]:
		draw_rect(Rect2(pause_center() + Vector2(side * 7.0 - 3.5, -11.0), Vector2(7.0, 22.0)), Color(1, 1, 1, 0.9))


func _disc(center: Vector2, radius: float, color: Color, alpha: float) -> void:
	draw_circle(center, radius, Color(color, alpha), true, -1.0, true)
	draw_arc(center, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.5), 3.0, true)


func _ring(center: Vector2, radius: float, amount: float, color: Color) -> void:
	if amount > 0.01:
		draw_arc(center, radius, -PI / 2.0, -PI / 2.0 + TAU * clampf(amount, 0.0, 1.0), 48, color, 5.0, true)


func _caption(center: Vector2, text: String, font_size: int) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := center + Vector2(-width / 2.0, font_size * 0.36)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color(0.1, 0.06, 0.08, 0.9))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
