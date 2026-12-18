## Loaded with preload() as Progress by main.gd.
extends RefCounted
## Saved progress: how many times each map was cleared on each difficulty (in total and per
## guardian), lifetime milestones, and which guardians are unlocked.

const DEFAULT_PATH := "user://progress.cfg"

const MILESTONES := [0, 40, 120, 260, 500]
const TITLES := ["Seedling", "Sprout", "Bud", "Bloom", "Garden Champion"]

static var path := DEFAULT_PATH


static func mastery(id: String, earned := 0) -> Dictionary:
	var cfg := _load()
	var points := int(cfg.get_value("mastery", id, 0))
	var old_rank := MILESTONES.bsearch(points, false) - 1
	if earned > 0:
		points += earned
		cfg.set_value("mastery", id, points)
		if cfg.save(path) != OK:
			points -= earned
	var rank := MILESTONES.bsearch(points, false) - 1
	var summary := "%s  %d" % [TITLES[rank], points]
	if rank + 1 < TITLES.size():
		summary += "/%d to %s" % [MILESTONES[rank + 1], TITLES[rank + 1]]
	return {"points": points, "summary": summary, "promoted": rank > old_rank}


static func reward(kills: int, perfects: int, victory: bool) -> int:
	return kills + 5 * perfects + (30 if victory else 0)


static func _load() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(path)
	return cfg


## Clears of map `level` on `diff` ("any" = all difficulties), optionally only as guardian `char_id`.
static func clears(level: int, diff: String, char_id: String = "", cfg: ConfigFile = null) -> int:
	if cfg == null:
		cfg = _load()
	if diff == "any":
		var total := 0
		for d: String in GameData.DIFFICULTY_ORDER:
			total += clears(level, d, char_id, cfg)
		return total
	var key := "%d_%s" % [level, diff]
	if char_id != "":
		key += "_" + char_id
	var n := int(cfg.get_value("clears", key, 0))
	# Saves from before clear counting only remembered "cleared once".
	if n == 0 and char_id == "" and bool(cfg.get_value("cleared", key, false)):
		n = 1
	return n


## Each difficulty cleared earns a bloom. Existing saves grow their garden immediately.
static func garden(cfg: ConfigFile = null) -> Array[int]:
	if cfg == null:
		cfg = _load()
	var plots: Array[int] = []
	for i in GameData.LEVELS.size():
		var count := 0
		for difficulty: String in GameData.DIFFICULTY_ORDER:
			if clears(i, difficulty, "", cfg) > 0:
				count += 1
		plots.append(count)
	return plots


static func best_time(mode: String, level: int, diff: String, seconds := -1) -> int:
	var cfg := _load()
	var key := "%s_%d_%s" % [mode.replace(" ", "_"), level, diff]
	var best := int(cfg.get_value("records", key, -1))
	if seconds >= 0 and (best < 0 or (seconds < best if mode == "Boss Rush" else seconds > best)):
		cfg.set_value("records", key, seconds)
		cfg.save(path)
		return seconds
	return best


static func is_unlocked(c: Dictionary, cfg: ConfigFile = null) -> bool:
	if cfg == null:
		cfg = _load()
	var id := String(c["id"])
	if bool(cfg.get_value("unlocked", id, false)):
		return true
	return goal(c, cfg).complete


## Only finished runs are recorded. Survival victories also earn map clears.
static func record_run(id: String, seconds: int, kills: int, stomps: int, level := -1, diff := "easy") -> Array[String]:
	var cfg := _load()
	var fresh: Array[String] = []
	var before := {}
	for c in GameData.CHARACTERS:
		before[c.id] = is_unlocked(c, cfg)
	for stat in ["kills", "stomps"]:
		var amount := kills if stat == "kills" else stomps
		cfg.set_value("lifetime", stat, int(cfg.get_value("lifetime", stat, 0)) + amount)
	cfg.set_value("lifetime", "seconds", maxi(seconds, int(cfg.get_value("lifetime", "seconds", 0))))
	if id == "glim" and seconds >= 60:
		cfg.set_value("lifetime", "glim", int(cfg.get_value("lifetime", "glim", 0)) + 1)
	if level >= 0:
		var key := "%d_%s" % [level, diff]
		cfg.set_value("clears", key, clears(level, diff, "", cfg) + 1)
		cfg.set_value("clears", key + "_" + id, clears(level, diff, id, cfg) + 1)
	for c in GameData.CHARACTERS:
		if is_unlocked(c, cfg):
			cfg.set_value("unlocked", c.id, true)
			if not before[c.id]:
				fresh.append(c.name)
	if cfg.save(path) != OK:
		fresh.clear()
		fresh.append("Progress could not be saved")
	return fresh


static func goal(c: Dictionary, cfg: ConfigFile = null) -> Dictionary:
	if cfg == null:
		cfg = _load()
	var u: Dictionary = c.unlock
	var target := int(u.get("count", 1))
	var count := 1
	var text := "Available"
	if u.has("level"):
		count = clears(u.level, "any", "", cfg)
		text = "Clear %s on any difficulty" % GameData.LEVELS[u.level].name
	elif u.has("stat"):
		count = int(cfg.get_value("lifetime", u.stat, 0))
		match u.stat:
			"maps":
				count = 0
				for i in GameData.LEVELS.size():
					if clears(i, "any", "", cfg) > 0:
						count += 1
				text = "Clear %d different maps" % target
			"seconds":
				text = "Survive 60 seconds in one run"
			"kills":
				text = "Defeat 100 enemies across runs"
			"stomps":
				text = "Stomp 20 enemies across runs"
			"glim":
				text = "Survive 60 seconds twice as Glim"
	return {"complete": count >= target, "fraction": minf(1.0, float(count) / target),
		"label": text, "progress": "%d/%d" % [mini(count, target), target]}


static func unlocked_count() -> int:
	var cfg := _load()
	var n := 0
	for c in GameData.CHARACTERS:
		if is_unlocked(c, cfg):
			n += 1
	return n


static func next_goals() -> Array:
	var cfg := _load()
	var pending := []
	for c in GameData.CHARACTERS:
		if not is_unlocked(c, cfg):
			var item := goal(c, cfg)
			item.name = c.name
			pending.append(item)
	pending.sort_custom(func(a, b): return a.fraction > b.fraction)
	return pending.slice(0, 2)
