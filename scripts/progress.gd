## Loaded with preload() as Progress by main.gd.
extends RefCounted
## Saved progress: how many times each map was cleared on each difficulty (in total and per
## guardian), which starter was picked, and which guardians are unlocked.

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


static func record_clear(level: int, diff: String, char_id: String) -> void:
	var cfg := _load()
	var key := "%d_%s" % [level, diff]
	cfg.set_value("clears", key, clears(level, diff, "", cfg) + 1)
	cfg.set_value("clears", key + "_" + char_id, clears(level, diff, char_id, cfg) + 1)
	cfg.save(path)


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


static func starter(cfg: ConfigFile = null) -> String:
	if cfg == null:
		cfg = _load()
	return String(cfg.get_value("meta", "starter", ""))


static func choose_starter(char_id: String) -> void:
	var cfg := _load()
	cfg.set_value("meta", "starter", char_id)
	cfg.set_value("unlocked", char_id, true)
	cfg.save(path)


static func is_unlocked(c: Dictionary, cfg: ConfigFile = null) -> bool:
	if cfg == null:
		cfg = _load()
	var id := String(c["id"])
	if bool(cfg.get_value("unlocked", id, false)):
		return true
	return _requirement_met(c, cfg)


static func _requirement_met(c: Dictionary, cfg: ConfigFile) -> bool:
	var u: Dictionary = c.get("unlock", {})
	if u.is_empty():
		return true
	if u.get("all_hard", false):
		for i in GameData.LEVELS.size():
			if clears(i, "hard", "", cfg) < 1:
				return false
	if u.get("all_guardians", false):
		for o: Dictionary in GameData.CHARACTERS:
			if o["id"] != c["id"] and not is_unlocked(o, cfg):
				return false
	if u.has("level"):
		return _done(u, cfg) >= int(u["count"])
	return true


## Clears that meet a rule: a harder difficulty than the one named counts too.
static func _done(u: Dictionary, cfg: ConfigFile) -> int:
	var d := String(u["difficulty"])
	if d == "any":
		return clears(int(u["level"]), d, String(u.get("as", "")), cfg)
	var total := 0
	for harder: String in GameData.DIFFICULTY_ORDER.slice(GameData.DIFFICULTY_ORDER.find(d)):
		total += clears(int(u["level"]), harder, String(u.get("as", "")), cfg)
	return total


## Unlocks every guardian whose requirement is now met and returns their names.
## Guardians stay unlocked for good once earned.
static func update_unlocks() -> Array[String]:
	var cfg := _load()
	var fresh: Array[String] = []
	# Repeat so a guardian that needs the others (Plume) is caught in the same pass.
	for pass_i in 2:
		for c: Dictionary in GameData.CHARACTERS:
			var id := String(c["id"])
			if not bool(cfg.get_value("unlocked", id, false)) and _requirement_met(c, cfg):
				cfg.set_value("unlocked", id, true)
				fresh.append(String(c["name"]))
	if not fresh.is_empty():
		cfg.save(path)
	return fresh


static func unlocked_count() -> int:
	var cfg := _load()
	var n := 0
	for c: Dictionary in GameData.CHARACTERS:
		if is_unlocked(c, cfg):
			n += 1
	return n


## "Clear Sunny Garden on Medium 3 times (1/3)" and so on.
static func requirement_text(c: Dictionary) -> String:
	var cfg := _load()
	var u: Dictionary = c.get("unlock", {})
	var parts: Array[String] = []
	if u.has("level"):
		var lv := String(GameData.LEVELS[int(u["level"])]["name"])
		var d := String(u["difficulty"])
		var n := int(u["count"])
		var times := "once" if n == 1 else ("twice" if n == 2 else "%d times" % n)
		var on := "on any difficulty"
		if d == "hard":
			on = "on Hard"
		elif d != "any":
			on = "on %s or harder" % GameData.DIFFICULTIES[d]["name"]
		var t := "Clear %s %s %s" % [lv, on, times]
		if u.has("as"):
			t += " playing as " + _name_of(String(u["as"]))
		parts.append("%s (%d/%d)" % [t, mini(_done(u, cfg), n), n])
	if u.get("all_hard", false):
		var done := 0
		for i in GameData.LEVELS.size():
			if clears(i, "hard", "", cfg) > 0:
				done += 1
		parts.append("Clear every map on Hard (%d/%d)" % [done, GameData.LEVELS.size()])
	if u.get("all_guardians", false):
		var have := 0
		for o: Dictionary in GameData.CHARACTERS:
			if o["id"] != c["id"] and is_unlocked(o, cfg):
				have += 1
		parts.append("Unlock every other guardian (%d/%d)" % [have, GameData.CHARACTERS.size() - 1])
	if parts.size() > 1:
		return ", ".join(parts.slice(0, parts.size() - 1)) + " and " + parts[parts.size() - 1]
	return " and ".join(parts)


static func _name_of(id: String) -> String:
	for c: Dictionary in GameData.CHARACTERS:
		if c["id"] == id:
			return String(c["name"])
	return id
