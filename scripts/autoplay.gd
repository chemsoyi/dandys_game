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
	check.call("two starters", Progress.unlocked_count() == 2 and unlocked.call("wriggle") and unlocked.call("munch"))
	check.call("below thresholds", Progress.record_run("wriggle", 59, 99, 19).is_empty())
	check.call("loss milestones", Progress.record_run("munch", 60, 1, 1) == ["Thistle", "Cobble", "Lilypip"])
	check.call("no map clear on loss", Progress.clears(0, "any") == 0)
	check.call("first clear", Progress.record_run("munch", 200, 5, 1, 0) == ["Glim"])
	check.call("short Glim run", Progress.record_run("glim", 59, 1, 0).is_empty())
	check.call("repeat map", Progress.record_run("glim", 180, 1, 0, 0, "hard").is_empty())
	check.call("Glim loss counts", Progress.record_run("glim", 60, 1, 0) == ["Buzzby"])
	for i in range(1, 6):
		var expected: Array = [["Zephyr"], ["Prickle", "Sprig"], ["Puffcap"], ["Gourdon"], ["Plume"]][i - 1]
		check.call("map %d" % i, Progress.record_run("munch", 200, 5, 1, i) == expected)
	check.call("all unlocked", Progress.unlocked_count() == GameData.CHARACTERS.size())
	check.call("no duplicate rewards", Progress.record_run("glim", 90, 5, 5).is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
	print("AUTOTEST_RESULT unlocks %d/%d passed" % [results.count(true), results.size()])
	print("AUTOTEST_DONE")
