extends SceneTree
## Plays Garden Guard from a list of commands. Started by driver.py, which documents them.
## Runs the real main scene and sends real key, mouse and touch events through the engine.

var main: Node
var shot_dir := ""
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	shot_dir = args[0]
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.auto_phone = args[1] == "phone"
	root.add_child(main)
	await _wait(0.5)
	for line in args.slice(2):
		print("> ", line)
		var ok: bool = await _command(line.get_slice(" ", 0), line.substr(line.find(" ") + 1) if " " in line else "")
		if not ok:
			failures += 1
			print("FAILED: ", line)
			_state()
			break
	# Take the game down before quitting, or Godot may report its resources as leaked.
	paused = false
	main.queue_free()
	await _wait(0.5)
	print("DRIVER_DONE" if failures == 0 else "DRIVER_FAILED")
	quit(failures)


func _command(verb: String, rest: String) -> bool:
	match verb:
		"click", "tap":
			return await _press_button(rest, verb == "tap")
		"key":
			return await _key(rest.get_slice(" ", 0), float(rest.get_slice(" ", 1)) if " " in rest else 0.05)
		"down", "up":
			return _send_key(rest, verb == "down")
		"finger":
			return await _finger(rest.split(" ", false))
		"wait":
			await _wait(float(rest))
		"until":
			return await _until(rest)
		"start":
			return await _start(rest.split(" ", false))
		"eval":
			var result := _eval(rest)
			print("= ", result[1])
			return result[0]
		"check":
			var result := _eval(rest)
			print("CHECK %s" % ("ok" if result[1] else "failed"))
			return result[0] and result[1]
		"state":
			_state()
		"ss":
			return await _screenshot(rest)
		_:
			print("Unknown command: ", verb)
			return false
	return true


## Game time, so a command list plays the same at any speed. It keeps counting during a pause.
func _wait(seconds: float) -> void:
	for i in maxi(1, roundi(seconds * 60.0)):
		await physics_frame
	await process_frame


func _buttons() -> Array:
	return main.ui.find_children("*", "Button", true, false).filter(
		func(b: Button) -> bool: return b.is_visible_in_tree() and not b.is_queued_for_deletion())


func _press_button(text: String, touch: bool) -> bool:
	for b: Button in _buttons():
		if not text.to_lower() in b.text.to_lower() or b.disabled:
			continue
		var strip := b.get_parent().get_parent() as ScrollContainer
		if strip:
			strip.ensure_control_visible(b)
			await _wait(0.1)
		var pos := root.get_final_transform() * b.get_global_rect().get_center()
		for pressed: bool in [true, false]:
			var ev: InputEvent
			if touch:
				ev = InputEventScreenTouch.new()
			else:
				var move := InputEventMouseMotion.new()
				move.position = pos
				Input.parse_input_event(move)
				ev = InputEventMouseButton.new()
				ev.button_index = MOUSE_BUTTON_LEFT
			ev.position = pos
			ev.pressed = pressed
			Input.parse_input_event(ev)
			await _wait(0.05)
		await _wait(0.2)
		return true
	print("No enabled button contains '%s'" % text)
	return false


func _send_key(key: String, pressed: bool) -> bool:
	var code := OS.find_keycode_from_string(key)
	if code == KEY_NONE:
		print("Unknown key: ", key)
		return false
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	return true


func _key(key: String, seconds: float) -> bool:
	if not _send_key(key, true):
		return false
	await _wait(seconds)
	return _send_key(key, false)


## finger ID down|move|up X Y, or finger ID down stick|jump|dash|pause. X and Y are in game units.
func _finger(a: PackedStringArray) -> bool:
	if a.size() < 2:
		return false
	var pos := Vector2.ZERO
	if a.size() == 4:
		pos = Vector2(float(a[2]), float(a[3]))
	elif a.size() == 3 and main.world:
		match a[2]:
			"stick": pos = Vector2(150.0, main.touch.size.y - 150.0)
			"jump": pos = main.touch.jump_center()
			"dash": pos = main.touch.dash_center()
			"pause": pos = main.touch.pause_center()
	var ev: InputEvent = InputEventScreenDrag.new() if a[1] == "move" else InputEventScreenTouch.new()
	ev.index = int(a[0])
	ev.position = root.get_final_transform() * pos
	if a[1] != "move":
		ev.pressed = a[1] == "down"
	Input.parse_input_event(ev)
	await _wait(0.05)
	return true


## start GUARDIAN [MAP 1-6] [easy|medium|hard]: skips the menus and any locks.
func _start(a: PackedStringArray) -> bool:
	for i in GameData.CHARACTERS.size():
		if a.size() > 0 and GameData.CHARACTERS[i]["id"] == a[0].to_lower():
			main.selected_level = clampi(int(a[1]) - 1, 0, GameData.LEVELS.size() - 1) if a.size() > 1 else 0
			main.selected_difficulty = a[2] if a.size() > 2 else "medium"
			main._start_game(i)
			await _wait(0.3)
			return true
	print("Guardians: ", GameData.CHARACTERS.map(func(c: Dictionary) -> String: return c["id"]))
	return false


## Returns [worked, value]. `main`, `world` and `player` can be used in the expression.
func _eval(code: String) -> Array:
	var world = main.world if is_instance_valid(main.world) else null
	var e := Expression.new()  # verify: allow test driver for agents, never in the game
	if e.parse(code, ["main", "world", "player"]) != OK:
		return [false, e.get_error_text()]
	var value = e.execute([main, world, world.player if world else null], main)
	return [not e.has_execute_failed(), value]


func _until(rest: String) -> bool:
	var limit := float(rest.get_slice(" ", 0))
	var code := rest.substr(rest.find(" ") + 1)
	for i in int(limit * 10.0):
		var result := _eval(code)
		if not result[0]:
			print(result[1])
			return false
		if result[1]:
			return true
		await _wait(0.1)
	print("Still false after %s s" % limit)
	return false


func _state() -> void:
	var s := {"screen": main.canvas_name, "paused": paused,
		"buttons": _buttons().map(func(b: Button) -> String: return b.text.replace("\n", " | ") + (" (disabled)" if b.disabled else ""))}
	if is_instance_valid(main.world) and main.world and main.world.player:
		var p = main.world.player
		s["run"] = {"guardian": main.world.char_data["name"], "time": snappedf(main.world.time_alive, 0.1),
			"hp": roundi(p.hp), "max_hp": roundi(p.max_hp), "pos": str(p.global_position.snappedf(0.1)), "on_floor": p.is_on_floor(),
			"flying": p.flying, "level": main.world.level, "kills": main.world.kills, "awaiting_choice": main.world.awaiting_choice,
			"finished": main.world.finished, "enemies": main.world.enemies_cache.size()}
	print("STATE ", JSON.stringify(s))


func _screenshot(shot: String) -> bool:
	if DisplayServer.get_name() == "headless":
		print("Screenshots need a window: drop --headless")
		return false
	await RenderingServer.frame_post_draw
	var path := shot_dir.path_join(shot + ".png")
	var err := root.get_texture().get_image().save_png(path)
	print("SCREENSHOT ", path)
	return err == OK
