extends SceneTree

const Progress := preload("res://scripts/progress.gd")
const Guardian := preload("res://scripts/player.gd")
const Arena := preload("res://scripts/game_world.gd")


func _initialize() -> void:
	var arena := Arena.new()
	assert(Arena.encounter_fov(-1) == 50.0, "Normal camera without a boss")
	assert(Arena.encounter_fov(0) > 50.0, "Keep close-range attacks visible")
	assert(Arena.encounter_fov(12) == Arena.encounter_fov(40), "Limit zoom at long range")
	assert(Arena.boss_pullback(-1) == 0.0 and Arena.boss_pullback(3) == 0.0, "No pullback without a distant boss")
	assert(Arena.boss_pullback(20) > 0.0 and Arena.boss_pullback(20) <= 0.25, "Limited pullback")
	var far := Arena.boss_framing(Vector3(30, 0, 0))
	assert(far.x > 4.0 and far.x < 6.0, "Frame a distant boss but keep the guardian in view")
	assert(Arena.boss_framing(Vector3(2, 0, 0)).x < 1.0, "Barely move for a close boss")
	var tips := Arena.lane_chevrons(16.0, 2.0)
	assert(tips.size() >= 4, "Chevrons along the whole lane")
	for tip in tips:
		assert(absf(tip.z) < 8.0, "Chevrons stay on the lane")
	var pool := [{"id": "a"}, {"id": "b"}, {"id": "c"}, {"id": "d"}, {"id": "e"}]
	var order := Arena.fresh_first(pool, ["weapon", "a", "b"]).map(func(o: Dictionary) -> String: return o["id"])
	assert(order == ["c", "d", "e", "a", "b"], "Offer new blessings first")
	assert(Arena.fresh_first(pool.slice(0, 2), ["a", "b"]).size() == 2, "Repeat when nothing else is left")
	assert(Sfx.ducked_db("jump", -2.0, 1.0, 2.0) == -2.0 + Sfx.DUCK_DB, "Quieter jumps during a warning")
	assert(Sfx.ducked_db("jump", -2.0, 3.0, 2.0) == -2.0, "Normal jumps afterwards")
	assert(Sfx.ducked_db("roar", 0.0, 1.0, 2.0) == 0.0, "Warnings keep their volume")
	var dirs := Arena.burst_directions(10)
	assert(dirs.size() == 10 and absf(dirs[0].angle_to(dirs[1]) - TAU / 10) < 0.001, "Evenly spaced impact dashes")
	assert(Arena.build_summary("Mud Burst", 3, {}) == "Mud Burst Lv 3", "Weapon only")
	assert(Arena.build_summary("Silk Shot", 2, {"speed": 1, "stomp": 2}) == "Silk Shot Lv 2   ·   Heavy Landing x2   ·   Swift Breeze",
		"Most picked blessings first")
	assert(Arena.blocks_view(Vector2.ZERO, Vector2(0, 10), Vector2(0.5, 4), 2.0), "Boss in front of the guardian")
	assert(not Arena.blocks_view(Vector2.ZERO, Vector2(0, 10), Vector2(0, 12), 2.0), "Boss behind the guardian")
	assert(not Arena.blocks_view(Vector2.ZERO, Vector2(0, 10), Vector2(5, 4), 2.0), "Boss off to the side")
	arena.obstacles.append({"pos": Vector3.ZERO, "r": 3.0, "top_r": 1.7, "h": 2.0})
	assert(arena.ground_height_at(Vector3.ZERO) == 2.0, "Pillar summit")
	assert(is_equal_approx(arena.ground_height_at(Vector3(2, 0, 0)), 0.8), "Terrace landing")
	assert(arena.ground_height_at(Vector3(4, 0, 0)) == 0.0, "Arena floor")
	var lift := AnimatableBody3D.new()
	arena.add_child(lift)
	arena.obstacles[0]["lift"] = lift
	arena.obstacles[0]["phase"] = 0.0
	for direction in [-1.0, 1.0]:
		arena.time_alive = direction * PI / 3.2
		arena._move_lifts()
		assert(is_equal_approx(arena.ground_height_at(Vector3.ZERO), 2.0 + direction * 0.7), "Lift travel")
		assert(is_equal_approx(arena.ground_height_at(Vector3(2, 0, 0)), 0.8), "Landing stays fixed")
	var number := Label3D.new()
	arena.time_alive = 0.1
	arena.hit_groups.append({"start": 0.0, "origin": Vector3.ZERO, "total": 5.0, "count": 1, "big": false, "label": number})
	assert(arena._group_hit(Vector3.RIGHT, 10, false) and number.text.begins_with("15"), "Sum nearby hits")
	assert(not arena._group_hit(Vector3.ZERO, 10, true), "Separate heavy hits")
	assert(not arena._group_hit(Vector3.RIGHT * 3, 10, false), "Separate distant hits")
	arena.time_alive = 0.3
	assert(not arena._group_hit(Vector3.ZERO, 10, false), "Separate delayed hits")
	number.free()
	arena.free()
	# A predicted stomp must descend through the head before the floor.
	var hit := Guardian._time_to_height(0, 10, 1.5, 20)
	assert(is_equal_approx(hit, 0.81622777), "Use the descending crossing")
	assert(Guardian._time_to_height(0, 10, 3, 20) < 0, "Head is above jump apex")
	assert(Guardian._time_to_height(1, -5, 1.2, 20) < 0, "Already below the head")
	assert(is_equal_approx(Guardian._time_to_height(4, -30, 1, 0), 0.1), "Constant-speed pound")
	var cfg := ConfigFile.new()
	cfg.set_value("cleared", "0_easy", true)
	assert(Progress.clears(0, "easy", "", cfg) == 1, "Legacy clear counts once")
	assert(Progress.clears(0, "easy", "munch", cfg) == 0, "Legacy clear has no guardian")
	cfg.set_value("clears", "0_easy", 3)
	cfg.set_value("clears", "0_hard", 2)
	cfg.set_value("clears", "1_easy", 8)
	cfg.set_value("clears", "0_easy_munch", 2)
	assert(Progress.clears(0, "any", "", cfg) == 5, "Only count this map, without legacy duplicates")
	assert(Progress.clears(0, "any", "munch", cfg) == 2, "Filter by guardian")
	print("UNIT_TESTS_PASSED")
	quit()
