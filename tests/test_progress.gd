extends SceneTree

const Progress := preload("res://scripts/progress.gd")
const Guardian := preload("res://scripts/player.gd")


func _initialize() -> void:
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
