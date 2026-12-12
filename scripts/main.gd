extends Node
## Entry point: title screen, guardian select, HUD, level-up / pause / game-over screens.
## Also contains a headless test mode: run with `-- --autotest=<0-3> [--seconds=N] [--boss] [--ui]`.

const WorldScript := preload("res://scripts/game_world.gd")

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
var menu_t := 0.0
var selected := 0
var card_buttons: Array[Button] = []
var desc_label: Label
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

var autotest := false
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
var auto_crowd := false
var auto_frail := false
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
	_setup_input()
	_build_theme()
	ui = CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	_parse_args()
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
	_add_keys("jump", [KEY_SPACE])
	_add_keys("pause", [KEY_ESCAPE, KEY_P])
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
	theme_res.set_stylebox("pressed", "Button", pressed)
	theme_res.set_stylebox("hover_pressed", "Button", pressed)
	theme_res.set_stylebox("focus", "Button", focus)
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
		elif a == "--crowd":
			auto_crowd = true
		elif a == "--frail":
			auto_mortal = true
			auto_frail = true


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


# ---------------------------------------------------------------- UI helpers

func _label(text: String, size: int, color: Color = Color(1, 1, 1), outline: int = 8) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _button(text: String, cb: Callable, min_size: Vector2 = Vector2(260, 64)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.pressed.connect(cb)
	return b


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
		m.add_theme_constant_override(side, 36)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	m.add_child(v)
	return v


func _center_column(parent: Control) -> VBoxContainer:
	var c := CenterContainer.new()
	parent.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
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
	Scenery.add_sky_and_sun(menu_world)
	Scenery.add_island(menu_world, 7.0, rng)
	menu_heroes.clear()
	for i in GameData.CHARACTERS.size():
		var c: Dictionary = GameData.CHARACTERS[i]
		var h := CharacterModel.build_hero(String(c["id"]))
		h.position = Vector3(-3.3 + i * 2.2, 0.0, 1.0)
		menu_world.add_child(h)
		menu_heroes.append(h)
	var cam := Camera3D.new()
	cam.fov = 50.0
	menu_world.add_child(cam)
	cam.global_position = Vector3(0.0, 2.6, 8.5)
	cam.look_at(Vector3(0.0, 1.1, 0.0))
	cam.current = true


func _clear_menu_world() -> void:
	if menu_world:
		menu_world.queue_free()
	menu_world = null
	menu_heroes.clear()


func _animate_menu(delta: float) -> void:
	menu_t += delta
	for i in menu_heroes.size():
		var h := menu_heroes[i]
		var body := h.get_node("Body") as Node3D
		var base := 0.25 if i == 1 else 0.0
		if menu_mode == "select" and i == selected:
			h.position.y = absf(sin(menu_t * 5.0)) * 0.45
			h.rotation.y += delta * 2.5
			h.scale = h.scale.lerp(Vector3.ONE * 1.25, minf(1.0, 8.0 * delta))
		else:
			h.position.y = 0.0
			h.rotation.y = lerp_angle(h.rotation.y, 0.0, minf(1.0, 5.0 * delta))
			h.scale = h.scale.lerp(Vector3.ONE, minf(1.0, 8.0 * delta))
		body.position.y = base + absf(sin(menu_t * 2.5 + i * 0.8)) * 0.08


# ---------------------------------------------------------------- screens

func _show_title() -> void:
	get_tree().paused = false
	_clear_world()
	_ensure_menu_world()
	menu_mode = "title"
	var s := _new_screen()
	var v := _margin_column(s)
	v.add_child(_label(GameData.GAME_TITLE, 96, GOLD, 18))
	v.add_child(_label("Defend the garden from the Blight!", 30))
	_spacer(v)
	var r := _row(v)
	var play := _button("PLAY", _show_select)
	r.add_child(play)
	r.add_child(_button("QUIT", func() -> void: get_tree().quit()))
	v.add_child(_label("Move: WASD / Arrows     Jump: Space - land on enemies to stomp them!     Pause: Esc", 20))
	play.grab_focus()


func _show_select() -> void:
	get_tree().paused = false
	_clear_world()
	_ensure_menu_world()
	menu_mode = "select"
	var s := _new_screen()
	var v := _margin_column(s)
	v.add_child(_label("CHOOSE YOUR GUARDIAN", 56, GOLD, 14))
	_spacer(v)
	desc_label = _label("", 22)
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size = Vector2(900, 0)
	v.add_child(desc_label)
	var cards := _row(v, 16)
	card_buttons.clear()
	var group := ButtonGroup.new()
	for i in GameData.CHARACTERS.size():
		var c: Dictionary = GameData.CHARACTERS[i]
		var b := Button.new()
		b.text = "%s\n%s" % [c["name"], c["role"]]
		b.custom_minimum_size = Vector2(230, 86)
		b.toggle_mode = true
		b.button_group = group
		var col: Color = c["color"]
		b.add_theme_stylebox_override("pressed", _box(col.lightened(0.45), col.darkened(0.3)))
		b.add_theme_stylebox_override("hover_pressed", _box(col.lightened(0.55), col.darkened(0.3)))
		b.pressed.connect(_select_char.bind(i))
		b.focus_entered.connect(_select_char.bind(i))
		cards.add_child(b)
		card_buttons.append(b)
	var r := _row(v)
	r.add_child(_button("BACK", _show_title, Vector2(200, 60)))
	r.add_child(_button("START!", func() -> void: _start_game(selected), Vector2(260, 60)))
	_select_char(selected)
	card_buttons[selected].grab_focus()


func _select_char(i: int) -> void:
	selected = i
	if i < card_buttons.size():
		card_buttons[i].button_pressed = true
	var c: Dictionary = GameData.CHARACTERS[i]
	var w: Dictionary = GameData.WEAPONS[c["weapon"]]
	desc_label.text = "%s the %s - %s\nHP %d    Speed %.1f    Jump %.1f    Stomp %d    Weapon: %s (evolves into %s)" % [
		c["name"], c["role"], c["desc"], int(c["max_hp"]), float(c["speed"]), float(c["jump"]),
		int(c["stomp"]), w["name"], w["evolved"]]


func _start_game(idx: int) -> void:
	selected = idx
	_clear_screen()
	_clear_menu_world()
	_clear_world()
	menu_mode = ""
	get_tree().paused = false
	world = WorldScript.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	world.hud_changed.connect(_update_hud)
	world.level_up.connect(_on_level_up)
	world.game_over.connect(_on_game_over)
	world.message.connect(_show_message)
	if autotest and auto_boss:
		world.boss_time = 20.0
	_build_hud()
	world.start(GameData.CHARACTERS[idx])
	if autotest:
		world.player.use_ai = not auto_keys
		world.player.god_mode = not auto_mortal
		if auto_weakboss:
			world.boss_hp_override = 150.0
		if auto_frail:
			world.player.max_hp = 1.0
			world.player.hp = 1.0
		if auto_crowd:
			world.time_alive = 150.0
			world.boss_time = 99999.0
			for i in 150:
				world.spawn_enemy(["slime", "runner", "brute"][i % 3], world._spawn_point())
		auto_t = 0.0
		print("AUTOTEST start: %s (mortal=%s keys=%s weakboss=%s crowd=%s)" % [
			world.char_data["name"], auto_mortal, auto_keys, auto_weakboss, auto_crowd])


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

	var tl := VBoxContainer.new()
	tl.position = Vector2(20, 24)
	hud.add_child(tl)
	hp_label = _label("", 22)
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tl.add_child(hp_label)
	hp_bar = _bar(Color(0.95, 0.32, 0.38))
	hp_bar.custom_minimum_size = Vector2(300, 22)
	tl.add_child(hp_bar)
	weapon_label = _label("", 20)
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tl.add_child(weapon_label)

	time_label = _label("", 32)
	hud.add_child(time_label)
	time_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	time_label.offset_top = 22
	time_label.offset_bottom = 100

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
	boss_box.add_child(_label("ROT KING", 24, Color(1.0, 0.55, 0.55)))
	boss_bar = _bar(Color(0.85, 0.2, 0.3))
	boss_bar.custom_minimum_size = Vector2(0, 20)
	boss_box.add_child(boss_bar)
	boss_box.visible = false

	msg_label = _label("", 40, GOLD, 12)
	hud.add_child(msg_label)
	msg_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	msg_label.offset_bottom = -260
	msg_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	msg_label.modulate.a = 0.0


func _update_hud() -> void:
	if world == null or hud == null or world.player == null:
		return
	var p = world.player
	hp_bar.max_value = p.max_hp
	hp_bar.value = p.hp
	hp_label.text = "%s   HP %d / %d" % [world.char_data["name"], int(ceil(p.hp)), int(p.max_hp)]
	weapon_label.text = "%s  (Lv %d)" % [world.weapon.display_name(), world.weapon.level]
	xp_bar.max_value = world.xp_next
	xp_bar.value = world.xp
	var t: float = world.time_alive
	var line := "%02d:%02d" % [int(t) / 60, int(t) % 60]
	if not world.boss_spawned:
		var left := maxf(world.boss_time - t, 0.0)
		line += "\nRot King in %02d:%02d" % [int(left) / 60, int(left) % 60]
	time_label.text = line
	info_label.text = "Level %d\nBlight cleared: %d" % [world.level, world.kills]
	var b = world.boss
	if b != null and is_instance_valid(b) and not b.dead:
		boss_box.visible = true
		boss_bar.max_value = b.max_hp
		boss_bar.value = b.hp
	else:
		boss_box.visible = false


func _show_message(text: String) -> void:
	if msg_label == null:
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
	var s := _new_screen(0.55)
	var v := _center_column(s)
	v.add_child(_label("LEVEL UP!", 64, GOLD, 14))
	v.add_child(_label("Choose a blessing  (1 / 2 / 3)", 24))
	var r := _row(v, 20)
	var first: Button = null
	for i in options.size():
		var o: Dictionary = options[i]
		var b := Button.new()
		b.text = "%s\n\n%s" % [o["title"], o["desc"]]
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(290, 190)
		b.pressed.connect(_choose.bind(String(o["id"])))
		r.add_child(b)
		if first == null:
			first = b
	first.grab_focus()
	if autotest:
		auto_choice = String(options[0]["id"])
		auto_choice_timer = 0.3


func _choose(id: String) -> void:
	_clear_screen()
	get_tree().paused = false
	if world:
		world.apply_upgrade(id)


func _toggle_pause() -> void:
	if paused_overlay:
		_clear_screen()
		get_tree().paused = false
		return
	get_tree().paused = true
	var s := _new_screen(0.5)
	paused_overlay = true
	var v := _center_column(s)
	v.add_child(_label("PAUSED", 72, GOLD, 14))
	var resume := _button("RESUME", _toggle_pause)
	v.add_child(resume)
	v.add_child(_button("RESTART", func() -> void: _start_game(selected)))
	v.add_child(_button("MAIN MENU", _show_title))
	resume.grab_focus()


func _on_game_over(victory: bool) -> void:
	if autotest:
		_print_report("AUTOTEST_RESULT victory=%s" % victory)
		if not auto_ui:
			get_tree().quit()
			return
		auto_quit_timer = 1.0
	get_tree().paused = true
	var s := _new_screen(0.6)
	var v := _center_column(s)
	if victory:
		v.add_child(_label("VICTORY!", 84, GOLD, 16))
		v.add_child(_label("The garden is safe - for now.", 28))
	else:
		v.add_child(_label("THE GARDEN HAS FALLEN", 64, Color(1.0, 0.45, 0.45), 14))
	var t: float = world.time_alive
	v.add_child(_label("Survived %02d:%02d     Level %d     Blight cleared: %d" % [int(t) / 60, int(t) % 60, world.level, world.kills], 26))
	var r := _row(v)
	var again := _button("PLAY AGAIN", func() -> void: _start_game(selected))
	r.add_child(again)
	r.add_child(_button("NEW GUARDIAN", _show_select))
	r.add_child(_button("MAIN MENU", _show_title))
	again.grab_focus()
	if autotest:
		_shot("6_gameover")


func _unhandled_input(event: InputEvent) -> void:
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
	if menu_world:
		_animate_menu(delta)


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
			_show_select()
		elif menu_mode == "select" and auto_t > 1.3:
			_shot("2_select")
		if menu_mode == "select" and auto_t > 1.8:
			_select_char(auto_char)
			_start_game(auto_char)
		return
	if world == null or world.player == null:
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
	_heart_test(delta)
	if auto_t > 3.0:
		var fps := Engine.get_frames_per_second()
		fps_min = minf(fps_min, fps)
		fps_sum += fps
		fps_n += 1
	if auto_t > 14.0:
		_shot("3_gameplay")
	if auto_t > 45.0:
		_shot("5_boss")
	auto_report += delta
	if auto_report >= 10.0:
		auto_report = 0.0
		_print_report("AUTOTEST t=%.0f" % auto_t)
	if auto_t >= auto_seconds:
		_print_report("AUTOTEST_RESULT timeout")
		if auto_ui:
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


func _print_report(prefix: String) -> void:
	if world == null:
		return
	var p = world.player
	var fps_txt := ""
	if fps_n > 0:
		fps_txt = " | fps avg=%.0f min=%.0f" % [fps_sum / fps_n, fps_min]
	prefix += " | survived=%ds hp=%d/%d%s" % [int(world.time_alive), int(p.hp), int(p.max_hp), fps_txt]
	var b = world.boss
	var boss_txt := "none"
	if b != null and is_instance_valid(b):
		boss_txt = "%d/%d" % [int(b.hp), int(b.max_hp)]
	elif world.boss_spawned:
		boss_txt = "defeated"
	print("%s | level=%d kills=%d enemies=%d gems=%d weapon=%s Lv%d | stomps=%d dmg_taken=%d levelups=%d | boss=%s" % [
		prefix, world.level, world.kills, world.enemies_cache.size(), get_tree().get_node_count_in_group("gems"),
		world.weapon.display_name(), world.weapon.level, p.stomps, int(p.damage_taken), auto_levelups, boss_txt])
