extends Node

const HeroAnim := preload("res://scripts/hero_anim.gd")
const Progress := preload("res://scripts/progress.gd")
## Entry point: title screen, guardian select, HUD, level-up / pause / game-over screens.
## Also contains a headless test mode: run with `-- --autotest=<0-3> [--seconds=N] [--boss] [--ui]`.

const WorldScript := preload("res://scripts/game_world.gd")
const AudioScript := preload("res://scripts/audio.gd")
const TouchControls := preload("res://scripts/touch_controls.gd")

const GOLD := Color(1.0, 0.86, 0.35)
const INK := Color(0.18, 0.1, 0.05)

var ui: CanvasLayer
var theme_res: Theme
var screen: Control
var hud: Control
var world
var menu_world: Node3D
var menu_heroes: Array[Node3D] = []
var menu_mode := ""
var menu_backdrop: Node3D
var menu_t := 0.0
var selected := 0
var card_buttons: Array[Button] = []
var desc_label: Label
var next_button: Button
## True on the very first visit, while the player picks a starter guardian.
var starter_mode := false
var auto_unlocktest := false
var auto_chesttest := false
var chest_step := 0
var chest_hp := 0.0
## --lockview: menus use a blank scratch save and show locks as a new player sees them.
var auto_lockview := false
var paused_overlay := false

var hp_bar: ProgressBar
var hp_label: Label
var xp_bar: ProgressBar
var info_label: Label
var time_label: Label
var weapon_label: Label
var boss_box: VBoxContainer
var boss_bar: ProgressBar
var msg_label: Label
var msg_tween: Tween
var dash_bar: ProgressBar
var fly_row: HBoxContainer
var fly_bar: ProgressBar
var special_row: HBoxContainer
var special_name: Label
var special_bar: ProgressBar
var boss_name_label: Label
var power_label: Label
var combo_label: Label
var combo_tween: Tween
var menu_cam: Camera3D

## True while the player is using a touch screen; a key, gamepad or real mouse turns it off.
var touch_mode := false
var touch: TouchControls
var touch_settings := ConfigFile.new()
## True when the screen is too small for the full-size menus (phones, small embeds).
var compact := false
## "Turn your device" cover, shown while a touch screen is held upright.
var rotate_cover: CanvasLayer
var canvas_name := ""
var hint_labels: Array[Label] = []
var auto_phone := false
## Kept here so the browser can call it for as long as the game runs.
var tab_callback: JavaScriptObject
## Sharpness of the 3D picture on phones and tablets; drops when the game runs slowly.
var picture_scale := 1.0
var slow_time := 0.0

var autotest := false
var auto_touch := false
var touch_step := 0
var touch_t := 0.0
var touch_mark := 0.0
var auto_ui := false
var auto_char := 0
var auto_seconds := 120.0
var auto_boss := false
var auto_t := 0.0
var auto_report := 0.0
var auto_choice := ""
var auto_choice_timer := 0.0
var auto_levelups := 0
var auto_quit_timer := -1.0
var shot_dir := ""
var shots_taken := {}
var auto_mortal := false
var auto_weakboss := false
var auto_hearts := false
var auto_keys := false
var auto_flyhold := false
var auto_special_t := -1.0
var flyhold_step := 0
var flyhold_pounds := 0
var auto_crowd := false
var auto_frail := false
var auto_stomper := false
var auto_choice_sent := false
var jump_held := false
var heart_stage := 0
var heart_hp_before := 0.0
var pause_stage := 0
var pause_wait := 0.0
var fps_min := 9999.0
var fps_sum := 0.0
var fps_n := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(AudioScript.new())
	_setup_input()
	_build_theme()
	ui = CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	_parse_args()
	touch_mode = auto_touch or _is_handheld()
	if OS.has_feature("web"):
		tab_callback = JavaScriptBridge.create_callback(_on_tab_change)
		JavaScriptBridge.get_interface("document").addEventListener("visibilitychange", tab_callback)
	_fit_screen()
	get_window().size_changed.connect(_fit_screen)
	if auto_unlocktest:
		_unlock_test()
		get_tree().quit()
		return
	if autotest and not auto_ui:
		_start_game(auto_char)
	else:
		_show_title()


# ---------------------------------------------------------------- setup

func _setup_input() -> void:
	_add_keys("move_left", [KEY_A, KEY_LEFT])
	_add_keys("move_right", [KEY_D, KEY_RIGHT])
	_add_keys("move_up", [KEY_W, KEY_UP])
	_add_keys("move_down", [KEY_S, KEY_DOWN])
	_add_keys("jump", [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER])
	_add_keys("pause", [KEY_ESCAPE, KEY_P])
	_add_keys("toggle_music", [KEY_M])
	_add_keys("dash", [KEY_SHIFT, KEY_K])
	_add_keys("cam_left", [KEY_Q])
	_add_keys("cam_right", [KEY_E])
	_add_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_add_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_add_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_add_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)
	var jb := InputEventJoypadButton.new()
	jb.button_index = JOY_BUTTON_A
	InputMap.action_add_event("jump", jb)
	var pb := InputEventJoypadButton.new()
	pb.button_index = JOY_BUTTON_START
	InputMap.action_add_event("pause", pb)
	for pair in [["dash", JOY_BUTTON_B], ["cam_left", JOY_BUTTON_LEFT_SHOULDER], ["cam_right", JOY_BUTTON_RIGHT_SHOULDER]]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = pair[1]
		InputMap.action_add_event(String(pair[0]), ev)


func _add_keys(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _add_axis(action: String, axis: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)


func _build_theme() -> void:
	theme_res = Theme.new()
	theme_res.default_font_size = 22
	var normal := _box(Color(0.99, 0.94, 0.8), INK)
	var hover := _box(Color(1.0, 0.98, 0.88), Color(0.85, 0.55, 0.1))
	var pressed := _box(Color(1.0, 0.85, 0.45), Color(0.85, 0.55, 0.1))
	var focus := _box(Color(0, 0, 0, 0), Color(1.0, 0.75, 0.2))
	focus.draw_center = false
	focus.set_border_width_all(5)
	theme_res.set_stylebox("normal", "Button", normal)
	theme_res.set_stylebox("hover", "Button", hover)
	theme_res.set_stylebox("mouse_hover", "Button", hover)
	theme_res.set_stylebox("pressed", "Button", pressed)
	theme_res.set_stylebox("hover_pressed", "Button", pressed)
	theme_res.set_stylebox("focus", "Button", focus)
	theme_res.set_stylebox("key_focus", "Button", focus)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		theme_res.set_color(c, "Button", Color(0.32, 0.18, 0.08))
	theme_res.set_font_size("font_size", "Button", 24)
	theme_res.set_color("font_color", "Label", Color(1, 1, 1))
	theme_res.set_color("font_outline_color", "Label", INK)
	theme_res.set_constant("outline_size", "Label", 8)


func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autotest"):
			autotest = true
			var parts := a.split("=")
			if parts.size() > 1:
				auto_char = clampi(int(parts[1]), 0, GameData.CHARACTERS.size() - 1)
		elif a.begins_with("--seconds="):
			auto_seconds = float(a.split("=")[1])
		elif a == "--boss":
			auto_boss = true
		elif a == "--ui":
			auto_ui = true
		elif a.begins_with("--shots="):
			shot_dir = a.split("=")[1]
		elif a == "--mortal":
			auto_mortal = true
		elif a == "--weakboss":
			auto_weakboss = true
		elif a == "--hearts":
			auto_hearts = true
		elif a == "--keys":
			auto_keys = true
		elif a == "--flyhold":
			auto_flyhold = true
			auto_keys = true
		elif a == "--phone":
			auto_phone = true
		elif a == "--touch":
			auto_touch = true
			auto_keys = true
		elif a == "--crowd":
			auto_crowd = true
		elif a == "--stomper":
			auto_stomper = true
		elif a.begins_with("--level="):
			selected_level = clampi(int(a.split("=")[1]), 0, GameData.LEVELS.size() - 1)
		elif a.begins_with("--difficulty="):
			selected_difficulty = a.split("=")[1]
		elif a == "--lockview":
			auto_lockview = true
			Progress.path = "user://progress_lockview.cfg"
			DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
		elif a == "--chesttest":
			auto_chesttest = true
		elif a == "--unlocktest":
			auto_unlocktest = true
		elif a == "--frail":
			auto_mortal = true
			auto_frail = true
	Autoplay.apply_args(OS.get_cmdline_user_args())


## Saves a screenshot once per name when running with --shots=<dir> (needs a real window, not --headless).
func _shot(shot_name: String) -> void:
	if shot_dir == "" or shots_taken.has(shot_name):
		return
	shots_taken[shot_name] = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(shot_dir)
	var path := shot_dir.path_join(shot_name + ".png")
	img.save_png(path)
	print("SHOT saved ", path)


# ---------------------------------------------------------------- touch screens

## Phones and tablets in the browser. An iPad calls itself a Mac, but no real Mac has a touch screen.
func _is_handheld() -> bool:
	return OS.has_feature("web_android") or OS.has_feature("web_ios") \
			or (OS.has_feature("web_macos") and DisplayServer.is_touchscreen_available())


func _set_touch_mode(on: bool) -> void:
	if on == touch_mode:
		return
	touch_mode = on
	_layout_hud()
	_set_hints()
	if menu_mode == "select":
		_focus_cards(card_buttons, selected)
	elif menu_mode == "maps":
		_focus_cards(level_buttons, selected_level)
	_fit_screen()


## Switching apps or tabs pauses the game and silences it until the player is back.
func _on_tab_change(_args: Array) -> void:
	var hidden := bool(JavaScriptBridge.get_interface("document").hidden)
	AudioServer.set_bus_mute(0, hidden)
	if hidden:
		_auto_pause()


## Phone screens have far more pixels than their graphics chips can fill. The 3D picture is
## drawn at about 1280x720 worth of pixels; menus, text and buttons stay fully sharp.
func _fit_picture(pixels: Vector2) -> void:
	if _is_handheld():
		var budget := sqrt(1280.0 * 720.0 / maxf(pixels.x * pixels.y, 1.0))
		get_viewport().scaling_3d_scale = clampf(budget * picture_scale, 0.25, 1.0)


## Trades a little more sharpness for speed if the game stays under 28 FPS
## (iPhones in Low Power Mode run at 30, which is fine).
func _watch_speed(delta: float) -> void:
	if not _is_handheld() or world == null or get_tree().paused or picture_scale <= 0.6:
		return
	slow_time = slow_time + delta if Engine.get_frames_per_second() < 28.0 else 0.0
	if slow_time > 3.0:
		slow_time = 0.0
		picture_scale -= 0.2
		_fit_picture(Vector2(get_window().size))


## A button for browsers that allow full screen (not iPhones), or null.
func _fullscreen_button() -> Button:
	if not OS.has_feature("web") or not bool(JavaScriptBridge.eval(
			"!!(document.fullscreenEnabled || document.webkitFullscreenEnabled)", true)):
		return null
	return _button("FULL SCREEN", func() -> void:
		var on := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if on else DisplayServer.WINDOW_MODE_FULLSCREEN))


## Enlarges text and buttons on small browser screens and picks the compact menus when needed.
## At the design size (1280x720) one unit is one CSS pixel; on a phone it would shrink to about
## half, so it is kept at 0.73 or more, which makes a 64-unit button 47 CSS pixels tall.
func _fit_screen() -> void:
	var win := get_window()
	var pixels := Vector2(win.size)
	var factor := 1.0
	var upright := false
	if OS.has_feature("web") or auto_phone:
		var css := pixels / (maxf(DisplayServer.screen_get_scale(), 1.0) if OS.has_feature("web") else 1.0)
		factor = clampf(0.73 / minf(css.x / 1280.0, css.y / 720.0), 1.0, 1.5)
		upright = touch_mode and css.y > css.x
	if not is_equal_approx(win.content_scale_factor, factor):
		win.content_scale_factor = factor
	_fit_picture(pixels)
	_show_rotate_cover(upright)
	if upright:
		return
	var view := get_viewport().get_visible_rect().size
	var small := view.x < 1240.0 or view.y < 640.0
	if small == compact:
		return
	compact = small
	match menu_mode:
		"title":
			_show_title()
		"select":
			_show_select()
		"maps":
			_show_level_select()


func _show_rotate_cover(on: bool) -> void:
	if on == (rotate_cover != null):
		return
	if not on:
		rotate_cover.queue_free()
		rotate_cover = null
		_label_canvas(canvas_name)
		return
	_auto_pause()
	rotate_cover = CanvasLayer.new()
	rotate_cover.layer = 20
	add_child(rotate_cover)
	var bg := ColorRect.new()
	bg.theme = theme_res
	bg.color = Color(0.1, 0.07, 0.16)
	rotate_cover.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var l := _label("Turn your device sideways to play", 56, GOLD, 12)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bg.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 40)
	var shown := canvas_name
	_label_canvas("Rotate device")
	canvas_name = shown


## Moving the keyboard focus selects a card, but a finger also focuses a card when it only
## starts to scroll there. So cards take no focus on touch screens, and only a tap selects.
func _focus_cards(cards: Array[Button], current: int) -> void:
	for b in cards:
		if not is_instance_valid(b):
			return
		b.focus_mode = Control.FOCUS_NONE if touch_mode else Control.FOCUS_ALL
	if not touch_mode:
		cards[current].grab_focus()


func _set_hints() -> void:
	# Fingers do not hover: a card under a scrolling thumb must not look picked.
	theme_res.set_stylebox("hover", "Button", theme_res.get_stylebox("normal" if touch_mode else "mouse_hover", "Button"))
	theme_res.set_stylebox("focus", "Button", StyleBoxEmpty.new() if touch_mode else theme_res.get_stylebox("key_focus", "Button"))
	if hint_labels.is_empty() or not is_instance_valid(hint_labels[0]):
		return
	for i in 2:
		hint_labels[i].text = TouchControls.hints(touch_mode)[i]


## A strip of cards that scrolls sideways by dragging, for the compact menus.
func _card_strip(parent: Control) -> HBoxContainer:
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.scroll_deadzone = 12
	TouchControls.show_scroll(sc)
	parent.add_child(sc)
	var strip := _row(sc, 10)
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return strip


## Compact menus put BACK and the main button on either side of the heading.
func _compact_header(parent: Control, text: String, back: Button, next: Button) -> void:
	var r := HBoxContainer.new()
	parent.add_child(r)
	r.add_child(back)
	var l := _label(text, 32, GOLD, 10)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.add_child(l)
	r.add_child(next)


## Follows whatever the player is using right now.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_set_touch_mode(true)
	elif (event is InputEventKey or event is InputEventJoypadButton) and event.pressed:
		_set_touch_mode(false)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		_set_touch_mode(false)
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		_set_touch_mode(false)


## Swallows taps for a moment when cards pop up mid-fight, so a thumb that is
## busy tapping JUMP doesn't pick a card by accident.
func _guard_taps(s: Control) -> void:
	if not touch_mode:
		return
	var guard := Control.new()
	s.add_child(guard)
	guard.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().create_timer(0.4, true, false, true).timeout.connect(guard.queue_free)


# ---------------------------------------------------------------- UI helpers

func _label(text: String, size: int, color: Color = Color(1, 1, 1), outline: int = 8) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Menu details and hints: on a dark panel, and only a little smaller on phones, which shrink the whole screen.
func _info_label(size: int) -> Label:
	var l := _label("", maxi(size - 1, 21) if compact else size, Color(1, 1, 1), 6)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var panel := _box(Color("10202cc8"), Color("76c8bc80"))
	panel.set_border_width_all(2)
	panel.set_content_margin_all(5)
	l.add_theme_stylebox_override("normal", panel)
	return l


func _button(text: String, cb: Callable, min_size: Vector2 = Vector2(260, 64)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.pressed.connect(_click)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


func _click() -> void:
	Sfx.play("click", -6.0, 0.0)


func _bar(color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.07, 0.12, 0.8)
	bg.set_corner_radius_all(8)
	bg.set_border_width_all(2)
	bg.border_color = INK
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	fg.set_corner_radius_all(8)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func _clear_screen() -> void:
	if screen and is_instance_valid(screen):
		screen.queue_free()
	screen = null
	paused_overlay = false


func _new_screen(dim: float = 0.0) -> Control:
	_clear_screen()
	var s := Control.new()
	s.theme = theme_res
	s.mouse_filter = Control.MOUSE_FILTER_STOP if dim > 0.0 else Control.MOUSE_FILTER_IGNORE
	ui.add_child(s)
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if dim > 0.0:
		var bg := ColorRect.new()
		bg.color = Color(0.05, 0.03, 0.08, dim)
		s.add_child(bg)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen = s
	return s


func _margin_column(parent: Control) -> VBoxContainer:
	var m := MarginContainer.new()
	parent.add_child(m)
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(side, 18 if compact else 36)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8 if compact else 14)
	m.add_child(v)
	return v


func _center_column(parent: Control) -> VBoxContainer:
	var c := CenterContainer.new()
	parent.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10 if compact else 18)
	c.add_child(v)
	return v


func _row(parent: Control, sep: int = 24) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", sep)
	parent.add_child(r)
	return r


func _spacer(parent: Control) -> void:
	var s := Control.new()
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(s)


# ---------------------------------------------------------------- menu world

func _ensure_menu_world() -> void:
	if menu_world:
		return
	menu_world = Node3D.new()
	add_child(menu_world)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	Scenery.add_sky_and_sun(menu_world, "menu")
	# A large island keeps the ring of trees behind the camera, so nothing blocks the lineup.
	Scenery.add_island(menu_world, 13.0, rng)
	menu_backdrop = Scenery.add_menu_backdrop(menu_world, rng)
	menu_heroes.clear()
	var n := GameData.CHARACTERS.size()
	for i in n:
		var c: Dictionary = GameData.CHARACTERS[i]
		var h := CharacterModel.build_hero(String(c["id"]))
		# Staggered in two ranks so all the guardians fit in view.
		h.position = Vector3(-6.6 + i * 13.2 / float(n - 1), 0.0, 1.2 if i % 2 == 0 else -0.3)
		h.set_meta("home_z", h.position.z)
		h.set_meta("home_x", h.position.x)
		menu_world.add_child(h)
		menu_heroes.append(h)
	menu_cam = Camera3D.new()
	menu_cam.fov = 50.0
	menu_world.add_child(menu_cam)
	menu_cam.global_position = Vector3(0.0, 2.0, 11.0)
	menu_cam.look_at(Vector3(0.0, -0.6, 0.0))
	menu_cam.current = true
	_refresh_menu_locks()


## Works out whether the player still has to pick a starter. Locked guardians keep their
## colours in the lineup; only their cards show they are locked.
func _refresh_menu_locks() -> void:
	starter_mode = (not autotest or auto_lockview) and Progress.starter() == ""


## Whether guardian `i` can be chosen right now (in starter mode only the two starters can).
func _can_pick(i: int, cfg: ConfigFile = null) -> bool:
	var c: Dictionary = GameData.CHARACTERS[i]
	if autotest and not auto_lockview:
		return true
	if starter_mode:
		return bool(c.get("unlock", {}).get("starter", false))
	return Progress.is_unlocked(c, cfg)


func _clear_menu_world() -> void:
	if menu_world:
		menu_world.queue_free()
	menu_world = null
	menu_heroes.clear()


func _animate_menu(delta: float) -> void:
	menu_t += delta
	if is_instance_valid(menu_backdrop):
		Scenery.animate_backdrop(menu_backdrop, menu_t, delta)
	# A slow swing around the guardians shows off that the scene is 3D.
	if menu_cam:
		# Squarer screens (iPad) see as far to the sides as a 16:9 one, so nobody is cut off.
		var view := get_viewport().get_visible_rect().size
		menu_cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(25.0)) * maxf(1.0, 16.0 / 9.0 * view.y / view.x)))
		var a := sin(menu_t * 0.25) * 0.45
		menu_cam.global_position = Vector3(sin(a) * 11.0, 2.0 + sin(menu_t * 0.4) * 0.2, cos(a) * 11.0)
		# Aimed low so the lineup sits in the upper half, clear of the menu text and buttons.
		menu_cam.look_at(Vector3(0.0, -0.6, 0.0))
	for i in menu_heroes.size():
		var h := menu_heroes[i]
		var body := h.get_node("Body") as Node3D
		var base := 0.25 if GameData.CHARACTERS[i]["id"] == "glim" else 0.0
		if (menu_mode == "select" or menu_mode == "maps") and i == selected:
			h.position.y = absf(sin(menu_t * 5.0)) * 0.45
			h.rotation.y += delta * 2.5
			h.scale = h.scale.lerp(Vector3.ONE * 1.25, minf(1.0, 8.0 * delta))
			h.position.z = lerpf(h.position.z, 2.2, minf(1.0, 6.0 * delta))
			# Step in from the ends of the lineup so the big walking guardian stays in view.
			h.position.x = lerpf(h.position.x, float(h.get_meta("home_x", 0.0)) * 0.7, minf(1.0, 6.0 * delta))
		else:
			h.position.z = lerpf(h.position.z, float(h.get_meta("home_z", 1.0)), minf(1.0, 6.0 * delta))
			h.position.x = lerpf(h.position.x, float(h.get_meta("home_x", 0.0)), minf(1.0, 6.0 * delta))
			h.position.y = 0.0
			h.rotation.y = lerp_angle(h.rotation.y, 0.0, minf(1.0, 5.0 * delta))
			h.scale = h.scale.lerp(Vector3.ONE, minf(1.0, 8.0 * delta))
		# Everyone idles with their own animation; the selected guardian walks on the spot.
		var walking := 1.0 if (menu_mode == "select" or menu_mode == "maps") and i == selected else 0.0
		var g := HeroAnim.animate(body, String(GameData.CHARACTERS[i]["id"]), menu_t + i * 0.7, walking, false)
		body.position.y = base + g.x
		body.rotation.z = g.y


# ---------------------------------------------------------------- screens

func _label_canvas(screen: String) -> void:
	canvas_name = screen
	if OS.has_feature("web"):
		var document = JavaScriptBridge.get_interface("document")
		document.querySelector("canvas").setAttribute("aria-label", "Garden Guard - " + screen)


func _show_title() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	_clear_world()
	_ensure_menu_world()
	menu_mode = "title"
	Sfx.music("menu")
	var s := _new_screen()
	var v := _margin_column(s)
	v.add_child(_label(GameData.GAME_TITLE, 72 if compact else 96, GOLD, 18))
	v.add_child(_label("Defend the garden from the Blight!", 30))
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	if not version.is_empty():
		v.add_child(_label("v" + version, 18))
	_spacer(v)
	var r := _row(v)
	var play := _button("PLAY", _show_select)
	r.add_child(play)
	if not OS.has_feature("web"):
		r.add_child(_button("QUIT", func() -> void: get_tree().quit()))
	var full := _fullscreen_button()
	if full:
		r.add_child(full)
	hint_labels = [_info_label(20), _info_label(20)]
	for l in hint_labels:
		v.add_child(l)
	_set_hints()
	play.grab_focus()
	_label_canvas("Play")


func _show_select() -> void:
	get_tree().paused = false
	_clear_world()
	_ensure_menu_world()
	menu_mode = "select"
	Sfx.music("menu")
	_refresh_menu_locks()
	if not _can_pick(selected):
		for i in GameData.CHARACTERS.size():
			if _can_pick(i):
				selected = i
				break
	var s := _new_screen()
	var v := _margin_column(s)
	var heading := "CHOOSE YOUR FIRST GUARDIAN" if starter_mode else "CHOOSE YOUR GUARDIAN"
	var back := _button("BACK", _show_title, Vector2(160 if compact else 200, 60))
	next_button = _button("NEXT", _confirm_guardian, Vector2(160 if compact else 260, 60))
	if compact:
		_compact_header(v, heading, back, next_button)
	else:
		v.add_child(_label(heading, 56, GOLD, 14))
	var sub := "Guardians unlocked: %d / %d" % [Progress.unlocked_count(), GameData.CHARACTERS.size()]
	if starter_mode:
		sub = "Pick Wriggle or Munch to start. The other one joins you after your first Sunny Garden clear, on any difficulty."
	v.add_child(_label(sub, 17 if compact else 22))
	_spacer(v)
	var strip := _card_strip(v) if compact else null
	desc_label = _info_label(22)
	desc_label.custom_minimum_size = Vector2(0 if compact else 900, 0)
	v.add_child(desc_label)
	card_buttons.clear()
	var group := ButtonGroup.new()
	var per_row := ceili(GameData.CHARACTERS.size() / 2.0)
	var cards := strip
	for i in GameData.CHARACTERS.size():
		if not compact and i % per_row == 0:
			cards = _row(v, 10)
		var c: Dictionary = GameData.CHARACTERS[i]
		var b := Button.new()
		var open := _can_pick(i)
		b.text = "%s\n%s" % [c["name"], c["role"] if open else "Locked"]
		b.custom_minimum_size = Vector2(160, 64)
		b.mouse_filter = Control.MOUSE_FILTER_PASS  # lets a drag that starts on a card scroll the strip
		if not open:
			b.modulate = Color(0.7, 0.7, 0.75)
		b.add_theme_font_size_override("font_size", 19)
		b.toggle_mode = true
		b.button_group = group
		var col: Color = c["color"]
		b.add_theme_stylebox_override("pressed", _box(col.lightened(0.45), col.darkened(0.3)))
		b.add_theme_stylebox_override("hover_pressed", _box(col.lightened(0.55), col.darkened(0.3)))
		b.pressed.connect(_click)
		b.pressed.connect(_select_char.bind(i))
		b.focus_entered.connect(_select_char.bind(i))
		cards.add_child(b)
		card_buttons.append(b)
	if not compact:
		var r := _row(v)
		r.add_child(back)
		r.add_child(next_button)
	_select_char(selected)
	_focus_cards(card_buttons, selected)
	_label_canvas("Choose guardian")


func _select_char(i: int) -> void:
	selected = i
	if i < card_buttons.size():
		card_buttons[i].button_pressed = true
	var c: Dictionary = GameData.CHARACTERS[i]
	var w: Dictionary = GameData.WEAPONS[c["weapon"]]
	var text := "%s the %s - %s\nHP %d    Speed %.1f    Jump %.1f    Stomp %d    Weapon: %s (evolves into %s)" % [
		c["name"], c["role"], c["desc"], int(c["max_hp"]), float(c["speed"]), float(c["jump"]),
		int(c["stomp"]), w["name"], w["evolved"]]
	if String(c["skill_desc"]) != "":
		text += "\nSkill - " + String(c["skill_desc"])
	var open := _can_pick(i)
	if not open:
		text = "LOCKED - %s\n%s" % [Progress.requirement_text(c), text]
	desc_label.text = text
	if next_button:
		next_button.disabled = not open


func _confirm_guardian() -> void:
	if not _can_pick(selected):
		return
	if starter_mode:
		Progress.choose_starter(String(GameData.CHARACTERS[selected]["id"]))
		starter_mode = false
	_show_level_select()


# ---------------------------------------------------------------- maps, difficulty, progress

var selected_level := 0
var selected_difficulty := "medium"
var level_buttons: Array[Button] = []
var map_desc_label: Label


## Counts the clear and returns the names of any guardians it unlocked.
func _mark_cleared(level_idx: int, diff: String) -> Array[String]:
	if autotest:
		return []
	Progress.record_clear(level_idx, diff, String(world.char_data["id"]))
	return Progress.update_unlocks()


func _show_level_select() -> void:
	get_tree().paused = false
	_clear_world()
	_ensure_menu_world()
	menu_mode = "maps"
	var s := _new_screen()
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.03, 0.08, 0.45)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := _margin_column(s)
	var back := _button("BACK", _show_select, Vector2(160 if compact else 200, 60))
	var go := _button("START!", func() -> void: _start_game(selected), Vector2(160 if compact else 260, 60))
	if compact:
		_compact_header(v, "CHOOSE A MAP", back, go)
	else:
		v.add_child(_label("CHOOSE A MAP", 52, GOLD, 14))
	var diff_row := _row(v, 14)
	diff_row.add_child(_label("Difficulty:", 24))
	var dgroup := ButtonGroup.new()
	for d: String in GameData.DIFFICULTY_ORDER:
		var info: Dictionary = GameData.DIFFICULTIES[d]
		var b := Button.new()
		b.text = String(info["name"])
		b.custom_minimum_size = Vector2(150, 50)
		b.toggle_mode = true
		b.button_group = dgroup
		var col: Color = info["color"]
		b.add_theme_stylebox_override("pressed", _box(col.lightened(0.3), col.darkened(0.35)))
		b.add_theme_stylebox_override("hover_pressed", _box(col.lightened(0.4), col.darkened(0.35)))
		b.button_pressed = d == selected_difficulty
		b.pressed.connect(_click)
		b.pressed.connect(func() -> void:
			selected_difficulty = d
			_refresh_level_buttons())
		diff_row.add_child(b)
	var grid: Container
	if compact:
		grid = _card_strip(v)
	else:
		grid = GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 14)
		grid.add_theme_constant_override("v_separation", 12)
		var center := CenterContainer.new()
		center.add_child(grid)
		v.add_child(center)
	level_buttons.clear()
	var lgroup := ButtonGroup.new()
	for i in GameData.LEVELS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(320 if compact else 370, 112)
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.toggle_mode = true
		b.button_group = lgroup
		var th := Scenery.theme(String(GameData.LEVELS[i]["theme"]))
		var col: Color = th["sky_horizon"]
		b.add_theme_stylebox_override("normal", _box(col.lerp(Color(1, 1, 1), 0.55), INK))
		b.add_theme_stylebox_override("pressed", _box(col.lerp(Color(1, 1, 1), 0.2), Color(0.85, 0.55, 0.1)))
		b.add_theme_stylebox_override("hover_pressed", _box(col.lerp(Color(1, 1, 1), 0.3), Color(0.85, 0.55, 0.1)))
		b.add_theme_font_size_override("font_size", 19)
		b.pressed.connect(_click)
		b.pressed.connect(_select_level.bind(i))
		b.focus_entered.connect(_select_level.bind(i))
		grid.add_child(b)
		level_buttons.append(b)
	map_desc_label = _info_label(21)
	map_desc_label.custom_minimum_size = Vector2(0 if compact else 1000, 0)
	v.add_child(map_desc_label)
	_spacer(v)
	if not compact:
		var r := _row(v)
		r.add_child(back)
		r.add_child(go)
	_refresh_level_buttons()
	_select_level(selected_level)
	_focus_cards(level_buttons, selected_level)
	_label_canvas("Choose map")


func _refresh_level_buttons() -> void:
	for i in level_buttons.size():
		var lv: Dictionary = GameData.LEVELS[i]
		var bosses: Array = []
		for b in lv["bosses"]:
			bosses.append(String(GameData.BOSS_NAMES[b["kind"]]).capitalize())
		var cleared: Array = []
		for d: String in GameData.DIFFICULTY_ORDER:
			var n := Progress.clears(i, d)
			if n > 0:
				cleared.append("%s x%d" % [GameData.DIFFICULTIES[d]["name"], n])
		level_buttons[i].text = "%d. %s\nBoss: %s\n%s" % [i + 1, lv["name"], ", ".join(bosses),
			("Cleared: " + ", ".join(cleared)) if not cleared.is_empty() else "Not cleared yet"]


func _select_level(i: int) -> void:
	selected_level = i
	if i < level_buttons.size():
		level_buttons[i].button_pressed = true
	var lv: Dictionary = GameData.LEVELS[i]
	var kinds: Array = []
	for e in lv["enemies"]:
		kinds.append(String(GameData.ENEMY_NAMES[e[0]]))
	if map_desc_label:
		map_desc_label.text = "%s\nHazard: %s     Enemies: %s" % [lv["desc"], GameData.HAZARD_NAMES[lv["hazard"]], ", ".join(kinds)] + GameData.returning_note(lv)


func _start_game(idx: int) -> void:
	selected = idx
	_clear_screen()
	_clear_menu_world()
	_clear_world()
	menu_mode = ""
	get_tree().paused = false
	Engine.time_scale = 1.0
	world = WorldScript.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	Sfx.music("battle")
	world.hud_changed.connect(_update_hud)
	world.level_up.connect(_on_level_up)
	world.game_over.connect(_on_game_over)
	world.message.connect(_show_message)
	world.combo.connect(_show_combo)
	_build_hud()
	world.start(GameData.CHARACTERS[idx], selected_level, selected_difficulty)
	touch = TouchControls.new()
	if not autotest:
		touch_settings.load("user://touch.cfg")
	_apply_touch_settings()
	touch.world = world
	touch.pause_pressed.connect(_auto_pause)
	hud.add_child(touch)
	_layout_hud()
	touch_step = 0
	_label_canvas("Playing")
	if autotest and auto_boss:
		world.compress_bosses(20.0)
	if auto_touch or auto_flyhold:
		Autoplay.empty_arena(world)
	if autotest:
		world.player.use_ai = not auto_keys
		world.player.god_mode = not auto_mortal
		if auto_weakboss:
			world.boss_hp_override = 80.0
		if auto_frail:
			world.player.max_hp = 1.0
			world.player.hp = 1.0
		if auto_crowd:
			world.time_alive = 150.0
			world.disable_bosses()
			for i in 150:
				world.spawn_enemy(["slime", "runner", "brute"][i % 3], world._spawn_point())
		auto_t = 0.0
		print("AUTOTEST start: %s on %s/%s (mortal=%s keys=%s weakboss=%s crowd=%s)" % [
			world.char_data["name"], world.map_data["name"], world.difficulty_id, auto_mortal, auto_keys, auto_weakboss, auto_crowd])


func _clear_world() -> void:
	if world and is_instance_valid(world):
		world.queue_free()
	world = null
	if hud and is_instance_valid(hud):
		hud.queue_free()
	hud = null


# ---------------------------------------------------------------- HUD

func _build_hud() -> void:
	hud = Control.new()
	hud.theme = theme_res
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	xp_bar = _bar(Color(0.4, 0.85, 1.0))
	hud.add_child(xp_bar)
	xp_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	xp_bar.offset_bottom = 14
	var xp_tag := _label("XP", 12, Color(0.85, 0.97, 1.0))
	xp_tag.position = Vector2(8, -3)
	xp_bar.add_child(xp_tag)

	var tl := VBoxContainer.new()
	tl.position = Vector2(20, 24)
	hud.add_child(tl)
	hp_label = _label("", 22)
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tl.add_child(hp_label)
	hp_bar = _bar(Color(0.95, 0.32, 0.38))
	hp_bar.custom_minimum_size = Vector2(228, 16)
	tl.add_child(hp_bar)
	weapon_label = _label("", 20)
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tl.add_child(weapon_label)
	var dash_row := HBoxContainer.new()
	dash_row.add_theme_constant_override("separation", 8)
	tl.add_child(dash_row)
	var dl := _label("DASH", 16)
	dash_row.add_child(dl)
	dash_bar = _bar(Color(0.4, 0.95, 0.9))
	dash_bar.custom_minimum_size = Vector2(120, 14)
	dash_bar.max_value = 1.0
	dash_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dash_row.add_child(dash_bar)
	fly_row = HBoxContainer.new()
	fly_row.add_theme_constant_override("separation", 8)
	tl.add_child(fly_row)
	fly_row.add_child(_label("FLIGHT", 16))
	fly_bar = _bar(Color(1.0, 0.85, 0.3))
	fly_bar.custom_minimum_size = Vector2(120, 14)
	fly_bar.max_value = 1.0
	fly_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fly_row.add_child(fly_bar)
	fly_row.visible = false
	special_row = HBoxContainer.new()
	special_row.add_theme_constant_override("separation", 8)
	tl.add_child(special_row)
	special_name = _label("STING", 16)
	special_row.add_child(special_name)
	special_bar = _bar(Color(1.0, 0.5, 0.6))
	special_bar.custom_minimum_size = Vector2(120, 14)
	special_bar.max_value = 1.0
	special_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	special_row.add_child(special_bar)
	special_row.visible = false
	power_label =_label("", 24, Color(1.0, 0.85, 0.3), 10)
	power_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tl.add_child(power_label)

	combo_label = _label("", 54, Color(1.0, 0.8, 0.2), 14)
	hud.add_child(combo_label)
	combo_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	combo_label.offset_left = -300
	combo_label.offset_right = 300
	combo_label.offset_top = 135
	combo_label.offset_bottom = 210
	combo_label.pivot_offset = Vector2(300, 37)
	combo_label.modulate.a = 0.0

	time_label = _label("", 20 if compact else 22, Color("fff2cc"), 0)
	hud.add_child(time_label)
	time_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	time_label.offset_left = -190
	time_label.offset_right = 190
	time_label.offset_top = 22
	time_label.offset_bottom = 62
	time_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var clock_bg := _box(Color("152637dd"), Color("76c8bc"))
	clock_bg.set_border_width_all(2)
	clock_bg.content_margin_top = 3
	clock_bg.content_margin_bottom = 3
	time_label.add_theme_stylebox_override("normal", clock_bg)

	info_label = _label("", 22)
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(info_label)
	info_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	info_label.offset_top = 24
	info_label.offset_right = -24
	info_label.offset_bottom = 90

	boss_box = VBoxContainer.new()
	hud.add_child(boss_box)
	boss_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	boss_box.offset_left = 240
	boss_box.offset_right = -240
	boss_box.offset_top = -80
	boss_box.offset_bottom = -24
	boss_name_label = _label("", 24, Color(1.0, 0.55, 0.55))
	boss_box.add_child(boss_name_label)
	boss_bar = _bar(Color(0.85, 0.2, 0.3))
	boss_bar.custom_minimum_size = Vector2(0, 20)
	boss_box.add_child(boss_bar)
	boss_box.visible = false

	hud.add_child(BossMarker.new(self))

	# Announcements sit in a strip under the clock, keeping the middle of the screen clear.
	msg_label = _label("", 20 if compact else 24, GOLD, 6)
	hud.add_child(msg_label)
	msg_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	msg_label.offset_left = -300 if compact else -360
	msg_label.offset_right = -msg_label.offset_left
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var strip := _box(Color("1a1208d9"), GOLD)
	strip.set_border_width_all(2)
	strip.content_margin_top = 4
	strip.content_margin_bottom = 4
	msg_label.add_theme_stylebox_override("normal", strip)
	msg_label.modulate.a = 0.0
	_place_messages()


## Moves the corners of the HUD out from under the thumbs while the touch controls show.
func _layout_hud() -> void:
	if hud == null or not is_instance_valid(hud) or touch == null:
		return
	touch.visible = touch_mode
	info_label.offset_right = -100.0 if touch_mode else -24.0
	boss_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if touch_mode else Control.PRESET_BOTTOM_WIDE)
	boss_box.offset_left = 340.0 if touch_mode else 240.0
	boss_box.offset_right = -boss_box.offset_left
	boss_box.offset_top = 66.0 if touch_mode else -80.0
	boss_box.offset_bottom = 122.0 if touch_mode else -24.0
	_place_messages()


## Under the clock, or under the boss bar when touch controls move it to the top.
func _place_messages() -> void:
	if msg_label == null or not is_instance_valid(msg_label):
		return
	msg_label.offset_top = 128.0 if touch_mode else 70.0
	msg_label.offset_bottom = msg_label.offset_top + (60.0 if compact else 70.0)


func _update_hud() -> void:
	if world == null or hud == null or world.player == null:
		return
	var p = world.player
	hp_bar.max_value = p.max_hp
	hp_bar.value = p.hp
	hp_label.text = "%s   HP %d / %d" % [world.char_data["name"], int(ceil(p.hp)), int(p.max_hp)]
	weapon_label.text = "%s  (Lv %d)" % [world.weapon.display_name(), world.weapon.level]
	dash_bar.value = 1.0 - clampf(p.dash_cd / p.dash_cooldown_max, 0.0, 1.0)
	if world.powerup != "":
		var bad: bool = world.is_debuff()
		power_label.text = "%s%s  %ds" % ["CURSED: " if bad else "", String(world.powerup).to_upper(), int(ceil(world.powerup_time))]
		power_label.add_theme_color_override("font_color", Color(0.8, 0.55, 1.0) if bad else Color(1.0, 0.85, 0.3))
	else:
		power_label.text = ""
	xp_bar.max_value = world.xp_next
	xp_bar.value = world.xp
	var t: float = world.time_alive
	var line := "%02d:%02d" % [int(t) / 60, int(t) % 60]
	var nb: Dictionary = world.next_boss_info()
	if not nb.is_empty() and world._alive_boss() == null:
		var left := maxf(float(nb["time"]) - t, 0.0)
		line += "     %s ARRIVES IN %d:%02d" % [nb["name"], int(left) / 60, int(left) % 60]
	time_label.text = line
	info_label.text = "Lv %d   ·   %d cleared" % [world.level, world.kills]
	fly_row.visible = p.can_fly
	fly_bar.value = p.fly_meter / p.fly_max
	special_row.visible = p.special != ""
	if p.special != "":
		special_name.text = {"sting": "STING", "eat": "GULP", "peck": "PECK"}.get(p.special, "")
		special_bar.value = 1.0 - clampf(p.special_cd / p.special_cd_max, 0.0, 1.0)
	var b = world._alive_boss()
	if b != null:
		boss_box.visible = true
		var opening: bool = b.dazed > 0.0
		boss_name_label.text = "%s   %d%%" % [GameData.BOSS_NAMES[b.kind], ceili(100.0 * b.hp / b.max_hp)]
		if opening:
			boss_name_label.text += "   ×%.1f  %.1fs" % [b.DAZE_BONUS, ceilf(b.dazed * 10.0) / 10.0]
		boss_name_label.add_theme_color_override("font_color", GOLD if opening else Color("ff9999"))
		boss_bar.max_value = b.max_hp
		boss_bar.value = b.hp
	else:
		boss_box.visible = false


func _show_combo(count: int) -> void:
	if combo_label == null or not is_instance_valid(combo_label):
		return
	combo_label.text = "COMBO x%d!" % count
	if combo_tween:
		combo_tween.kill()
	combo_label.modulate.a = 1.0
	combo_label.scale = Vector2.ONE * (1.6 + minf(count, 10) * 0.05)
	combo_tween = combo_label.create_tween()
	combo_tween.tween_property(combo_label, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	combo_tween.tween_interval(0.9)
	combo_tween.tween_property(combo_label, "modulate:a", 0.0, 0.4)


func _show_message(text: String) -> void:
	if msg_label == null or not is_instance_valid(msg_label):
		return
	msg_label.text = text
	if msg_tween:
		msg_tween.kill()
	msg_label.modulate.a = 1.0
	msg_tween = msg_label.create_tween()
	msg_tween.tween_interval(2.0)
	msg_tween.tween_property(msg_label, "modulate:a", 0.0, 0.6)


# ---------------------------------------------------------------- overlays

func _on_level_up(options: Array) -> void:
	if autotest and not auto_ui and not auto_keys:
		auto_levelups += 1
		world.apply_upgrade(String(options[0]["id"]))
		return
	get_tree().paused = true
	var s := _new_screen(0.78)
	var v := _center_column(s)
	v.add_child(_label("LEVEL UP!", 64, GOLD, 14))
	v.add_child(_label("Tap a blessing" if touch_mode else "Choose a blessing  (1 / 2 / 3)", 24))
	var r := _row(v, 20)
	var first: Button = null
	for i in options.size():
		var o: Dictionary = options[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(290, 210)
		b.accessibility_name = "%s. %s" % [o["title"], o["desc"]]
		var accent: Color = [Color("195743"), Color("633b7c"), Color("7c381d")][i]
		b.add_theme_stylebox_override("normal", _box(accent.lerp(Color.WHITE, 0.9), accent))
		var stack := VBoxContainer.new()
		stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.alignment = BoxContainer.ALIGNMENT_CENTER
		b.add_child(stack)
		stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
		for line in [_label("—  %d  —" % (i + 1), 18, accent, 0),
				_label(o["title"], 26, accent, 0), _label(o["desc"], 21, INK, 0)]:
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			stack.add_child(line)
		b.pressed.connect(_click)
		b.pressed.connect(_choose.bind(String(o["id"])))
		r.add_child(b)
		if first == null:
			first = b
	first.grab_focus()
	_guard_taps(s)
	if autotest and not auto_touch:
		auto_choice = String(options[auto_levelups % options.size()]["id"])
		auto_choice_timer = 0.3


func _choose(id: String) -> void:
	_clear_screen()
	get_tree().paused = false
	if world:
		world.apply_upgrade(id)


## Pauses a running game; does nothing if it is already stopped.
func _auto_pause() -> void:
	if world and not world.awaiting_choice and not world.finished and not paused_overlay:
		_toggle_pause()


func _apply_touch_settings() -> void:
	touch.button_scale = clampf(float(touch_settings.get_value("buttons", "size", 85)), 75, 100) / 100.0
	touch.button_opacity = clampf(float(touch_settings.get_value("buttons", "opacity", 35)), 20, 70) / 100.0


func _touch_option(row: Control, key: String, title: String, values: Array) -> void:
	var button := _button("", Callable())
	var refresh := func() -> void:
		var value := touch.button_scale if key == "size" else touch.button_opacity
		button.text = "%s: %d%%" % [title, roundi(value * 100)]
	button.pressed.connect(func() -> void:
		var index := values.find(touch_settings.get_value("buttons", key, values[0]))
		touch_settings.set_value("buttons", key, values[(index + 1) % values.size()])
		_apply_touch_settings()
		refresh.call()
		if not autotest:
			touch_settings.save("user://touch.cfg"))
	refresh.call()
	row.add_child(button)


func _toggle_pause() -> void:
	if paused_overlay:
		_label_canvas("Playing")
		_clear_screen()
		get_tree().paused = false
		return
	get_tree().paused = true
	var s := _new_screen(0.74)
	paused_overlay = true
	var v := _center_column(s)
	v.add_child(_label("PAUSED", 56 if compact else 72, GOLD, 14))
	var grid := GridContainer.new()
	grid.columns = 2 if compact else 1
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	var resume := _button("RESUME", _toggle_pause)
	grid.add_child(resume)
	grid.add_child(_button("RESTART", func() -> void: _start_game(selected)))
	var music := _button("", Callable())
	var name_music := func() -> void: music.text = "MUSIC: ON" if Sfx.inst.music_enabled else "MUSIC: OFF"
	music.pressed.connect(func() -> void:
		Sfx.toggle_music()
		name_music.call())
	name_music.call()
	grid.add_child(music)
	grid.add_child(_button("MAIN MENU", _show_title))
	var full := _fullscreen_button()
	if full:
		grid.add_child(full)
	if touch_mode:
		var controls := _row(v, 14)
		_touch_option(controls, "size", "BUTTON SIZE", [85, 100, 75])
		_touch_option(controls, "opacity", "OPACITY", [35, 50, 70, 20])
	resume.grab_focus()
	_label_canvas("Paused")


func _on_game_over(victory: bool) -> void:
	Engine.time_scale = 1.0
	if autotest:
		_print_report("AUTOTEST_RESULT victory=%s" % victory)
		if not auto_ui:
			get_tree().quit()
			return
		auto_quit_timer = 1.0
	get_tree().paused = true
	# The HUD stops updating here, so retire the boss bar rather than freeze it mid-drain.
	boss_box.visible = false
	Sfx.inst.stop_music()
	Sfx.play("victory" if victory else "defeat", -2.0, 0.0)
	var s := _new_screen(0.6)
	var v := _center_column(s)
	var map_name: String = world.map_data["name"]
	var diff_name: String = GameData.DIFFICULTIES[world.difficulty_id]["name"]
	if victory:
		var fresh := _mark_cleared(selected_level, selected_difficulty)
		v.add_child(_label("VICTORY!", 64 if compact else 84, GOLD, 16))
		v.add_child(_label("%s cleared on %s!" % [map_name, diff_name], 28))
		for n in fresh:
			v.add_child(_label("NEW GUARDIAN UNLOCKED: %s!" % n.to_upper(), 34, Color(0.6, 1.0, 0.6), 12))
	else:
		v.add_child(_label("THE GARDEN HAS FALLEN", 52 if compact else 64, Color(1.0, 0.45, 0.45), 14))
		v.add_child(_label("%s - %s" % [map_name, diff_name], 24))
		if world.player.last_hit != "":
			v.add_child(_label("Final hit: " + world.player.last_hit, 22, Color(1.0, 0.7, 0.6)))
	var t: float = world.time_alive
	v.add_child(_label("Survived %02d:%02d     Level %d     Blight cleared: %d" % [int(t) / 60, int(t) % 60, world.level, world.kills], 26))
	var build := _label("%s build:   %s" % [world.char_data["name"], world.build_summary(world.weapon.display_name(), world.weapon.level, world.chosen)], 18 if compact else 20)
	build.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	build.custom_minimum_size.x = 700 if compact else 900
	v.add_child(build)
	var r := _row(v, 16)
	var first: Button
	if victory and selected_level < GameData.LEVELS.size() - 1:
		first = _button("NEXT MAP", func() -> void:
			selected_level += 1
			_start_game(selected), Vector2(200 if compact else 220, 64))
		r.add_child(first)
	var again := _button("PLAY AGAIN", func() -> void: _start_game(selected), Vector2(200 if compact else 220, 64))
	r.add_child(again)
	r.add_child(_button("CHANGE MAP", _show_level_select, Vector2(200 if compact else 220, 64)))
	r.add_child(_button("MAIN MENU", _show_title, Vector2(200 if compact else 220, 64)))
	(first if first else again).grab_focus()
	_guard_taps(s)
	if autotest:
		_shot("6_gameover")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_music"):
		var on := Sfx.toggle_music()
		_show_message("Music on" if on else "Music off")
		return
	if world == null:
		return
	if event.is_action_pressed("pause") and not world.awaiting_choice and not world.finished:
		_toggle_pause()
		get_viewport().set_input_as_handled()
	elif world.awaiting_choice and event is InputEventKey and event.pressed and screen:
		var idx: int = event.keycode - KEY_1
		var buttons := screen.find_children("*", "Button", true, false)
		if idx >= 0 and idx < buttons.size():
			(buttons[idx] as Button).pressed.emit()


# ---------------------------------------------------------------- loop & autotest

func _process(delta: float) -> void:
	# Menus turn the first finger into mouse clicks. During play the fingers belong to the touch
	# controls; otherwise a thumb on the joystick would block other fingers from tapping a card.
	Input.emulate_mouse_from_touch = world == null or get_tree().paused
	_watch_speed(delta)
	if menu_world:
		_animate_menu(delta)


func _exit_tree() -> void:
	# Release the shared mesh/material caches so nothing leaks at shutdown.
	CharacterModel._mat_cache.clear()
	CharacterModel._mesh_cache.clear()
	Sfx.inst = null


func _physics_process(delta: float) -> void:
	if not autotest:
		return
	if auto_quit_timer >= 0.0:
		auto_quit_timer -= delta
		if auto_quit_timer < 0.0:
			print("AUTOTEST_DONE")
			get_tree().quit()
		return
	if auto_ui and world == null:
		# Walk through the menus like a player would.
		auto_t += delta
		if menu_mode == "title" and auto_t > 0.4:
			_shot("1_title")
		if menu_mode == "title" and auto_t > 0.8:
			selected = auto_char
			_show_select()
		elif menu_mode == "select" and auto_t > 1.3:
			_shot("2_select")
			if auto_touch and compact:
				_strip_test()
		if menu_mode == "select" and auto_t > 1.8:
			_select_char(auto_char)
			_show_level_select()
		elif menu_mode == "maps" and auto_t > 2.3:
			_shot("2b_maps")
		if menu_mode == "maps" and auto_t > 2.8:
			_start_game(auto_char)
		return
	if world == null or world.player == null:
		return
	if auto_touch:
		_touch_test(delta)
		return
	if auto_choice != "":
		auto_choice_timer -= delta
		if auto_choice_timer < 0.15:
			_shot("4_levelup")
		if auto_choice_timer <= 0.0 and not auto_choice_sent:
			auto_choice_sent = true
			auto_levelups += 1
			if auto_keys and auto_levelups % 2 == 1:
				print("AUTOTEST input: picking level-up card 1 with the '1' key")
				_send_key(KEY_1)
			elif auto_keys:
				print("AUTOTEST input: clicking level-up card 2 with the mouse")
				_click_button(1)
			else:
				_choose(auto_choice)
		if auto_choice_sent and not get_tree().paused:
			if auto_keys:
				print("AUTOTEST PASS level-up choice accepted -> %s Lv%d" % [world.weapon.display_name(), world.weapon.level])
			auto_choice = ""
			auto_choice_sent = false
		elif auto_choice_sent and auto_choice_timer < -1.0:
			print("AUTOTEST FAIL level-up input was ignored")
			var id := auto_choice
			auto_choice = ""
			auto_choice_sent = false
			_choose(id)
		return
	_pause_test(delta)
	if get_tree().paused:
		return
	auto_t += delta
	var p = world.player
	var target := Vector3(cos(auto_t * 0.35), 0.0, sin(auto_t * 0.35)) * 10.0
	var to: Vector3 = target - p.global_position
	var want := Vector2(to.x, to.z).normalized()
	var jump_now := fmod(auto_t, 0.7) < delta
	if auto_flyhold:
		_flyhold_test(p)
		return
	if auto_chesttest:
		_chest_test(p)
		return
	if auto_stomper:
		# Chase the nearest enemy and jump on it, to exercise stomp combos.
		var e = world.nearest_enemy(p.global_position, 30.0)
		if e != null:
			var off: Vector3 = e.global_position - p.global_position
			want = Vector2(off.x, off.z).normalized()
			jump_now = p.is_on_floor() and Vector2(off.x, off.z).length() < 2.2
		p.ai_input = want
		p.ai_jump = jump_now
		_heart_test(delta)
		if p.combo >= 4:
			_shot("10_combo")
		if world.powerup != "":
			_shot("9_powerup_" + String(world.powerup))
		auto_report += delta
		if auto_report >= 10.0:
			auto_report = 0.0
			_print_report("AUTOTEST t=%.0f" % auto_t)
		if auto_t >= auto_seconds:
			_print_report("AUTOTEST_RESULT timeout")
			print("AUTOTEST_DONE")
			get_tree().quit()
		return
	if auto_keys:
		_press_direction(want)
		if jump_held:
			Input.action_release("jump")
			jump_held = false
		elif jump_now:
			Input.action_press("jump")
			jump_held = true
	else:
		p.ai_input = want
		if jump_now:
			p.ai_jump = true
		# Every third jump, ground-pound at the top of the arc; dash every few seconds.
		if not p.is_on_floor() and p.air_time >= 0.35 and p.air_time < 0.37 and int(auto_t / 0.7) % 3 == 0:
			p.ai_jump = true
		if fmod(auto_t, 2.6) < delta:
			p.ai_dash = true
		if Autoplay.on:
			Autoplay.drive(world, p, delta)
	if auto_keys and fmod(auto_t, 2.6) < delta:
		Input.action_press("dash")
	elif auto_keys:
		Input.action_release("dash")
	_heart_test(delta)
	# Screenshot a special move (sting / gulp) just after it starts.
	if p.specials_used > 0 and auto_special_t < 0.0:
		auto_special_t = auto_t
	if auto_special_t >= 0.0 and auto_t - auto_special_t > 0.12:
		_shot("11_special")
	if auto_t > 3.0:
		var fps := Engine.get_frames_per_second()
		fps_min = minf(fps_min, fps)
		fps_sum += fps
		fps_n += 1
	if auto_t > 14.0:
		_shot("3_gameplay")
	if auto_t > 6.0 and not p.is_on_floor() and p.velocity.y < -2.0:
		_shot("7_jump_guide")
	if world.swarm_at > 0.0 and world.swarm_at - world.time_alive < 1.5:
		_shot("8_swarm_warning")
	if auto_t > 45.0:
		_shot("5_boss")
	auto_report += delta
	if auto_report >= 10.0:
		auto_report = 0.0
		_print_report("AUTOTEST t=%.0f" % auto_t)
	if auto_t >= auto_seconds:
		_print_report("AUTOTEST_RESULT timeout")
		# Review clips just stop: a timeout is not a defeat, so it must not show the defeat screen.
		if auto_ui and not Autoplay.on:
			_toggle_pause()
			_toggle_pause()
			world.finished = true
			_on_game_over(false)
		else:
			print("AUTOTEST_DONE")
			get_tree().quit()


func _send_key(k: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = pressed
		Input.parse_input_event(ev)


func _click_button(index: int) -> void:
	var buttons := screen.find_children("*", "Button", true, false)
	if index >= buttons.size():
		return
	var pos := (buttons[index] as Button).get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = pos
	move.global_position = pos
	get_viewport().push_input(move, true)
	for pressed: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		get_viewport().push_input(ev, true)


## Drives movement through the real input actions, as a keyboard or stick would.
func _press_direction(v: Vector2) -> void:
	var amounts := {"move_right": maxf(v.x, 0.0), "move_left": maxf(-v.x, 0.0),
		"move_down": maxf(v.y, 0.0), "move_up": maxf(-v.y, 0.0)}
	for action: String in amounts:
		var s: float = amounts[action]
		if s > 0.05:
			Input.action_press(action, s)
		else:
			Input.action_release(action)


## --flyhold: drives the real Jump action to check hold-to-fly for Glim / Buzzby.
## Each step fires once when its time is reached.
func _flyhold_test(p) -> void:
	var steps := [
		[1.0, "press"],                       # jump from the ground and keep holding
		[3.0, "check_flying:hold from take-off flies"],
		[4.0, "release"],
		[4.1, "check_dropped:release stops flight without a pound"],
		[6.0, "press"], [6.05, "release"],    # normal jump...
		[6.4, "press_count"], [6.5, "release"],   # ...then a quick tap in mid-air
		[6.55, "check_pound:quick tap in mid-air ground-pounds"],
		[8.0, "press"], [8.05, "release"],
		[8.4, "press"],                       # fresh press in mid-air, then hold
		[9.8, "check_flying:fresh press in mid-air and hold flies"],
		[10.0, "release"],
		[10.1, "check_dropped:release after holding does not pound"],
		[11.0, "done"],
	]
	if flyhold_step >= steps.size() or auto_t < float(steps[flyhold_step][0]):
		return
	var act: String = steps[flyhold_step][1]
	flyhold_step += 1
	var label := act.get_slice(":", 1)
	match act.get_slice(":", 0):
		"press":
			Input.action_press("jump")
		"press_count":
			flyhold_pounds = p.pounds
			Input.action_press("jump")
		"release":
			Input.action_release("jump")
		"check_flying":
			print("AUTOTEST %s %s (flying=%s meter=%.1f)" % ["PASS" if p.flying else "FAIL", label, p.flying, p.fly_meter])
		"check_dropped":
			var ok: bool = not p.flying and not p.pounding
			print("AUTOTEST %s %s (flying=%s pounding=%s)" % ["PASS" if ok else "FAIL", label, p.flying, p.pounding])
		"check_pound":
			var ok: bool = p.pounding or p.pounds > flyhold_pounds
			print("AUTOTEST %s %s (pounding=%s)" % ["PASS" if ok else "FAIL", label, p.pounding])
		"done":
			print("AUTOTEST_DONE")
			get_tree().quit()


## The control tests expect exact moves at exact times, so take away everything random that
## could get in the way: enemies, pillars and the bounce mushrooms that fling the guardian up.
## --touch: plays with real (simulated) fingers and checks every on-screen control.
func _touch_test(delta: float) -> void:
	var p = world.player
	var left := Vector2(150.0, touch.size.y - 150.0)
	var swipe := Vector2(touch.size.x * 0.7, touch.size.y * 0.5)
	var steps := [
		[0.2, func() -> void:
			touch_mark = p.global_position.x
			_finger(0, left, true)],
		[0.25, func() -> void: _slide(0, left + Vector2(80, 0), Vector2(80, 0))],
		[0.8, func() -> void:
			_check("joystick moves the guardian", p.global_position.x > touch_mark + 1.5)
			_finger(7, touch.jump_center(), true)],
		[0.9, func() -> void:
			_check("second finger jumps while moving", not p.is_on_floor() and p.velocity.x > 1.0)
			_finger(7, touch.jump_center(), false)],
		[1.05, func() -> void:
			touch_mark = p.pounds
			_finger(7, touch.jump_center(), true)],
		[1.1, func() -> void: _finger(7, touch.jump_center(), false)],
		[1.2, func() -> void: _check("tap in mid-air ground-pounds", p.pounding or p.pounds > touch_mark)],
		[2.2, func() -> void:
			touch_mark = p.dashes
			_finger(7, touch.dash_center(), true)],
		[2.3, func() -> void:
			_check("DASH dashes", p.dashes > touch_mark)
			_finger(7, touch.dash_center(), false)
			touch_mark = world.cam_yaw_target],
		[2.4, func() -> void: _finger(7, swipe, true)],
		[2.45, func() -> void: _slide(7, swipe - Vector2(100, 0), Vector2(-100, 0))],
		[2.5, func() -> void:
			_check("swiping turns the camera", world.cam_yaw_target > touch_mark + 0.5)
			_finger(7, swipe, false)],
		[3.0, func() -> void: _finger(0, left, false)],
		[3.1, func() -> void:
			_check("lifting the thumb stops the guardian", not Input.is_action_pressed("move_right"))
			_finger(7, touch.jump_center(), true)],
		[4.4, func() -> void:
			_check("holding JUMP flies only for flyers", p.flying == p.can_fly)
			_finger(0, left, true)],
		[4.5, func() -> void: _finger(9, touch.pause_center(), true)],
		[4.7, func() -> void:
			_shot("13_touch_pause")
			_check("pause button pauses and lets go of every control", get_tree().paused and paused_overlay
				and touch.fingers.is_empty() and not Input.is_action_pressed("jump"))
			for i: int in [0, 7, 9]:
				_finger(i, left, false)],
		[4.8, func() -> void:
			var buttons := screen.find_children("*", "Button", true, false)
			buttons[-2].pressed.emit()
			buttons[-1].pressed.emit()
			_check("pause changes touch size and opacity", is_equal_approx(touch.button_scale, 1.0)
				and is_equal_approx(touch.button_opacity, 0.5))],
		[4.9, func() -> void: _tap_button(0, true)],
		[4.95, func() -> void: _tap_button(0, false)],
		[5.1, func() -> void:
			_check("tapping RESUME resumes", not get_tree().paused)
			_finger(0, left, true)
			world.add_xp(world.xp_next)],
		[5.2, func() -> void: _tap_button(1, true)],
		[5.25, func() -> void: _tap_button(1, false)],
		[5.4, func() -> void:
			_check("a stray tap right after a level-up picks nothing", world.awaiting_choice)
			_shot("14_touch_levelup")],
		[5.8, func() -> void: _tap_button(1, true)],
		[5.85, func() -> void: _tap_button(1, false)],
		[6.0, func() -> void:
			_check("card can be tapped with a thumb still on the joystick", not world.awaiting_choice)
			_slide(0, left + Vector2(60, 0), Vector2(60, 0))],
		[6.05, func() -> void: _slide(0, left + Vector2(140, 0), Vector2(80, 0))],
		[6.1, func() -> void:
			_check("thumb picks up the joystick again", Input.is_action_pressed("move_right"))
			touch.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
			_check("losing focus lets go", not Input.is_action_pressed("move_right"))
			_finger(0, left, false)
			_shot("15_touch_play")],
		[6.3, func() -> void: _send_key(KEY_A)],
		[6.4, func() -> void:
			_check("a key hides the touch controls", not touch.visible)
			_finger(0, swipe, true)
			_finger(0, swipe, false)],
		[6.5, func() -> void:
			_check("a touch brings them back", touch.visible)
			print("AUTOTEST_DONE")
			get_tree().quit()],
	]
	touch_t += delta
	if touch_step < steps.size() and touch_t >= float(steps[touch_step][0]):
		touch_step += 1
		(steps[touch_step - 1][1] as Callable).call()
		# Deliver synthetic gestures before the next physics tick, even when
		# movie capture combines several physics ticks in one rendered frame.
		Input.flush_buffered_events()


## Drags the guardian strip sideways: it should scroll without picking the card under the finger.
func _strip_test() -> void:
	var card := card_buttons[3].get_global_rect().get_center()
	if touch_step == 0:
		touch_step = 1
		touch_mark = selected
		_finger(0, card, true)
		for i in range(1, 11):
			_slide(0, card - Vector2(20 * i, 0), Vector2(-20, 0))
	elif touch_step == 1 and auto_t > 1.6:
		touch_step = 2
		_finger(0, card, false)
	elif touch_step == 2 and auto_t > 1.7:
		touch_step = 3
		var strip := card_buttons[0].get_parent().get_parent() as ScrollContainer
		_check("dragging the card strip scrolls it (%d) without picking a card" % strip.scroll_horizontal,
			strip.scroll_horizontal > 100 and selected == int(touch_mark))


func _check(label: String, ok: bool) -> void:
	print("AUTOTEST %s %s" % ["PASS" if ok else "FAIL", label])


func _finger(index: int, pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = get_viewport().get_final_transform() * pos
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _slide(index: int, pos: Vector2, relative: Vector2) -> void:
	var to_window := get_viewport().get_final_transform()
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = to_window * pos
	ev.relative = to_window.basis_xform(relative)
	Input.parse_input_event(ev)


func _tap_button(index: int, pressed: bool) -> void:
	var buttons := screen.find_children("*", "Button", true, false) if screen else []
	if index < buttons.size():
		_finger(9, (buttons[index] as Button).get_global_rect().get_center(), pressed)


## --chesttest: applies every chest buff and curse in turn and checks it takes effect
## (with --shots, also saves a screenshot of each).
func _chest_test(p) -> void:
	var kinds: Array = world.POWERUPS + world.DEBUFFS
	var step_t := 1.0 + chest_step * 0.5
	if chest_step >= kinds.size() * 2 or auto_t < step_t:
		if chest_step >= kinds.size() * 2:
			print("AUTOTEST_DONE")
			get_tree().quit()
		return
	var kind: String = kinds[chest_step / 2]
	if chest_step % 2 == 0:
		p.god_mode = false
		chest_hp = p.hp
		world.give_powerup(kind)
		if kind == "swarmed":
			world.spawn_timer = 0.0  # spawn on the next frame, at the cursed pace
		if kind == "tired":
			# Try to dash: the curse should stop it.
			chest_hp = p.dashes
			p.dash_cd = 0.0
			p.ai_dash = true
	elif chest_step % 2 == 1 and auto_t < step_t + 0.1:
		_shot("12_chest_" + kind)
		return
	else:
		var ok := false
		match kind:
			"frenzy": ok = world.weapon.frenzy
			"magnet": ok = world.magnet_all
			"giant": ok = p.giant
			"swift": ok = p.speed_mult > 1.0
			"shield":
				p.invuln = 0.0
				var before: float = p.hp
				p.hurt(10.0)
				ok = p.shielded and p.hp == before
			"lucky": ok = world.powerup == "lucky"
			"sluggish": ok = p.speed_mult < 1.0
			"jammed": ok = world.weapon.jammed
			"fragile":
				p.invuln = 0.0
				var before: float = p.hp
				p.hurt(10.0)
				ok = is_equal_approx(before - p.hp, 15.0)
			"tired": ok = p.tired and p.dashes == int(chest_hp)
			"heavy": ok = p.jump_mult < 1.0
			"swarmed":
				var normal: float = maxf(0.25, 0.85 - world.time_alive * 0.0035) / world.spawn_mult
				ok = world.last_spawn_interval < normal * 0.6
		world.powerup_time = 0.01
		print("AUTOTEST %s chest effect %s (debuff=%s)" % ["PASS" if ok else "FAIL", kind, world.is_debuff()])
		p.hp = p.max_hp
	chest_step += 1


## Opens and closes the pause menu with the real Esc key, checking each step.
func _pause_test(delta: float) -> void:
	if not auto_keys or world.awaiting_choice:
		return
	match pause_stage:
		0:
			if auto_t > 8.0:
				print("AUTOTEST input: pressing Esc")
				_send_key(KEY_ESCAPE)
				pause_stage = 1
				pause_wait = 0.0
		1:
			pause_wait += delta
			if pause_wait > 0.25:
				var ok := get_tree().paused and paused_overlay
				print("AUTOTEST %s Esc opened the pause menu" % ("PASS" if ok else "FAIL"))
				_send_key(KEY_ESCAPE)
				pause_stage = 2
				pause_wait = 0.0
		2:
			pause_wait += delta
			if pause_wait > 0.25:
				var ok := not get_tree().paused and not paused_overlay
				print("AUTOTEST %s Esc closed the pause menu" % ("PASS" if ok else "FAIL"))
				pause_stage = 3


## Hurts the guardian, drops a heart beside it and checks that picking it up heals.
func _heart_test(_delta: float) -> void:
	if not auto_hearts:
		return
	var p = world.player
	if heart_stage == 0 and auto_t > 3.0:
		p.hp = p.max_hp * 0.5
		heart_hp_before = p.hp
		world._drop(p.global_position + Vector3(1.5, 0.0, 0.0), 0, "heart")
		heart_stage = 1
	elif heart_stage == 1 and auto_t > 6.0:
		var ok: bool = world.hearts_collected == 1
		print("AUTOTEST %s heart pickup: collected=%d hp %d -> %d (damage taken meanwhile is subtracted)" % [
			"PASS" if ok else "FAIL", world.hearts_collected, int(heart_hp_before), int(p.hp)])
		heart_stage = 2


## --unlocktest: plays through the unlock rules on a scratch save file and checks each step.
func _unlock_test() -> void:
	Progress.path = "user://progress_unlocktest.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
	var results := []
	var check := func(label: String, ok: bool) -> void:
		print("AUTOTEST %s %s" % ["PASS" if ok else "FAIL", label])
		results.append(ok)
	var unlocked := func(id: String) -> bool:
		for c: Dictionary in GameData.CHARACTERS:
			if c["id"] == id:
				return Progress.is_unlocked(c)
		return false
	check.call("nothing unlocked on a fresh save", Progress.unlocked_count() == 0)
	Progress.choose_starter("wriggle")
	check.call("starter Wriggle unlocked, Munch still locked", unlocked.call("wriggle") and not unlocked.call("munch"))
	Progress.record_clear(0, "easy", "wriggle")
	var fresh: Array = Progress.update_unlocks()
	check.call("Munch, and not Thistle, unlocked by the first Sunny Garden clear %s" % [fresh], fresh == ["Munch"])
	Progress.record_clear(0, "medium", "thistle")
	Progress.record_clear(0, "medium", "thistle")
	check.call("Glim not unlocked by medium clears", not unlocked.call("glim"))
	Progress.record_clear(0, "medium", "thistle")
	fresh = Progress.update_unlocks()
	check.call("Cobble unlocked after 3 medium clears %s" % [fresh], fresh == ["Cobble"])
	check.call("Thistle still locked at 3 medium clears", not unlocked.call("thistle"))
	Progress.record_clear(0, "medium", "thistle")
	Progress.record_clear(0, "hard", "thistle")
	fresh = Progress.update_unlocks()
	check.call("Glim, Lilypip and Sprig by a hard clear, which also counts as Thistle's fifth medium clear %s" % [fresh],
		fresh == ["Thistle", "Glim", "Lilypip", "Sprig"])
	check.call("Buzzby needs the clears as Glim", not unlocked.call("buzzby"))
	for i in 4:
		Progress.record_clear(0, "medium", "glim")
	check.call("Buzzby locked at 4 clears as Glim", not unlocked.call("buzzby"))
	Progress.record_clear(0, "medium", "glim")
	fresh = Progress.update_unlocks()
	check.call("Buzzby unlocked after 5 medium clears as Glim %s" % [fresh], fresh == ["Buzzby"])
	Progress.record_clear(3, "easy", "glim")
	Progress.record_clear(3, "easy", "glim")
	Progress.record_clear(1, "easy", "glim")
	Progress.record_clear(2, "medium", "glim")
	Progress.record_clear(2, "medium", "glim")
	fresh = Progress.update_unlocks()
	check.call("Puffcap and Prickle unlocked, Zephyr not yet %s" % [fresh], fresh == ["Puffcap", "Prickle"])
	for i in 4:
		Progress.record_clear(1, "easy", "glim")
	Progress.record_clear(4, "easy", "glim")
	Progress.record_clear(4, "hard", "glim")
	fresh = Progress.update_unlocks()
	check.call("Zephyr and Gourdon (any difficulty) unlocked %s" % [fresh], fresh == ["Zephyr", "Gourdon"])
	check.call("Plume still locked without every map on Hard", not unlocked.call("plume"))
	for i in GameData.LEVELS.size():
		Progress.record_clear(i, "hard", "glim")
	for i in 3:
		Progress.record_clear(5, "hard", "glim")
	fresh = Progress.update_unlocks()
	check.call("Plume still locked with Blight Core cleared on Hard 4 times %s" % [fresh], fresh.is_empty())
	Progress.record_clear(5, "hard", "glim")
	fresh = Progress.update_unlocks()
	check.call("Plume unlocked with every map on Hard, Blight Core on Hard 5 times and every guardian %s" % [fresh], fresh == ["Plume"])
	check.call("all %d guardians unlocked" % GameData.CHARACTERS.size(), Progress.unlocked_count() == GameData.CHARACTERS.size())
	var plume: Dictionary = GameData.CHARACTERS[GameData.CHARACTERS.size() - 1]
	print("    sample text: ", Progress.requirement_text(GameData.CHARACTERS[9]), " | ", Progress.requirement_text(plume))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
	print("AUTOTEST_RESULT unlocks %d/%d passed" % [results.count(true), results.size()])
	print("AUTOTEST_DONE")


func _print_report(prefix: String) -> void:
	if world == null:
		return
	var p = world.player
	var fps_txt := ""
	if fps_n > 0:
		fps_txt = " | fps avg=%.0f min=%.0f" % [fps_sum / fps_n, fps_min]
	prefix += " | survived=%ds hp=%d/%d%s" % [int(world.time_alive), int(p.hp), int(p.max_hp), fps_txt]
	var b = world._alive_boss()
	var boss_txt := "defeated=%d/%d" % [world.bosses_defeated, world.boss_schedule.size()]
	if b != null:
		boss_txt += " current=%s %d/%d" % [b.kind, int(b.hp), int(b.max_hp)]
	print("%s | level=%d kills=%d enemies=%d gems=%d weapon=%s Lv%d | stomps=%d dmg_taken=%d levelups=%d | boss=%s" % [
		prefix, world.level, world.kills, world.enemies_cache.size(), get_tree().get_node_count_in_group("gems"),
		world.weapon.display_name(), world.weapon.level, p.stomps, int(p.damage_taken), auto_levelups, boss_txt])
	print("    moves: dashes=%d pounds=%d bounces=%d max_combo=%d chests=%d powerups=%d obstacles=%d flights=%d air_jumps=%d meteors=%d revives=%d specials=%d" % [
		p.dashes, p.pounds, p.bounces, p.max_combo, world.chests_opened, world.powerups_used, world.obstacles.size(),
		p.flights, p.air_jumps_used, world.meteors, p.revives, p.specials_used])
	var kinds := {}
	for e in world.enemies_cache:
		if is_instance_valid(e):
			kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
	print("    enemies on field: %s" % str(kinds))
