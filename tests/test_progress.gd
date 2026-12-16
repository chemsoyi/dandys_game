extends SceneTree

const Progress := preload("res://scripts/progress.gd")


func _initialize() -> void:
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
