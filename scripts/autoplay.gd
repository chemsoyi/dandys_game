class_name Autoplay
extends RefCounted
## Test-mode helpers kept out of main.gd.
## --review: the bot plays more like a person for the review recordings. It can be hurt, picks up
##   crystals, stomps an enemy that comes close, keeps away from crowds and bosses, and steps out of
##   marked danger.
## --fullsave: a scratch save with every guardian unlocked, so the player's own save is untouched.
## --evolve: the weapon starts one level below its evolution.

const Progress := preload("res://scripts/progress.gd")
const REVIEW_SAVE := "user://progress_review.cfg"

static var on := false
static var evolve := false
static var started := false
static var wander := Vector3.ZERO
static var wander_t := 0.0


static func apply_args(args: PackedStringArray) -> void:
	on = args.has("--review")
	evolve = args.has("--evolve")
	if args.has("--fullsave"):
		Progress.path = REVIEW_SAVE
		var cfg := ConfigFile.new()
		cfg.set_value("meta", "starter", "wriggle")
		for c: Dictionary in GameData.CHARACTERS:
			cfg.set_value("unlocked", String(c["id"]), true)
		cfg.save(Progress.path)


## Removes enemies, bosses and scenery, for tests that need open ground.
static func empty_arena(world) -> void:
	world.disable_bosses()
	world.spawn_timer = INF
	for e in world.get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	for o: Dictionary in world.obstacles:
		(o["body"] as Node).queue_free()
	world.obstacles.clear()


## How close the bot lets a boss come, and the ring it fights from: outside the 7 m slam, inside weapon reach.
const BOSS_KEEP := 7.5
const BOSS_RING := 8.5


## Sets the bot's inputs for this physics tick (after the default test inputs).
static func drive(world, p, delta: float) -> void:
	if not started:
		started = true
		p.god_mode = false
		if evolve:
			world.weapon.level = GameData.MAX_WEAPON_LEVEL - 1
	var pos: Vector3 = p.global_position
	p.ai_jump = false
	p.ai_dash = false
	var move := _goal(world, pos, delta) - pos
	move.y = 0.0
	move = move.normalized() if move.length() > 0.5 else Vector3.ZERO
	for e in world.enemies_cache:
		if not is_instance_valid(e) or e.dead:
			continue
		var off: Vector3 = e.global_position - pos
		off.y = 0.0
		var d := off.length()
		var keep: float = BOSS_KEEP if e.is_boss else 3.5
		if d < 2.0 and not e.is_boss and p.is_on_floor():
			# Hop onto a small enemy that got close: a stomp.
			p.ai_jump = true
			move = off.normalized()
		elif d < keep:
			move -= off.normalized() * (keep - d) / keep * 1.5
	if world.in_danger(pos):
		move = escape(world, pos) * 2.0
		p.ai_dash = p.dash_cd <= 0.0
	p.ai_input = Vector2(move.x, move.z).normalized() if move.length() > 0.05 else Vector2.ZERO


## The nearest crystal within reach, or a wandering point that changes every few seconds.
static func _goal(world, pos: Vector3, delta: float) -> Vector3:
	var best: Node3D = null
	var best_d := 9.0
	for g in world.get_tree().get_nodes_in_group("gems"):
		var d: float = (g as Node3D).global_position.distance_to(pos)
		if d < best_d:
			best = g
			best_d = d
	if best != null:
		return best.global_position
	# No crystal close by: fight the boss from just outside its reach, as a player would.
	for e in world.enemies_cache:
		if is_instance_valid(e) and not e.dead and e.is_boss:
			return ring_point(pos, e.global_position)
	wander_t -= delta
	if wander_t <= 0.0 or pos.distance_to(wander) < 1.5:
		wander_t = 4.0
		wander = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(4.0, 14.0)
	return wander


## The point on the fighting ring around a boss that is nearest to the bot.
static func ring_point(pos: Vector3, boss: Vector3) -> Vector3:
	var from := pos - boss
	from.y = 0.0
	return boss + (from.normalized() if from.length() > 0.1 else Vector3.BACK) * BOSS_RING


## A flat direction that leads out of marked danger, or straight away from the centre.
static func escape(world, pos: Vector3) -> Vector3:
	for step: float in [2.5, 4.5]:
		for i in 12:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0)
			if not world.in_danger(pos + dir * step):
				return dir
	var away := Vector3(pos.x, 0.0, pos.z)
	return away.normalized() if away.length() > 0.1 else Vector3.FORWARD


## --unlocktest: plays through the unlock rules on a scratch save file and checks each step.
static func unlock_test() -> void:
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
