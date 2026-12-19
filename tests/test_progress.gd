extends SceneTree

const RunUI := preload("res://scripts/run_ui.gd")

const Progress := preload("res://scripts/progress.gd")
const Guardian := preload("res://scripts/player.gd")
const Arena := preload("res://scripts/game_world.gd")
const TouchControls := preload("res://scripts/touch_controls.gd")


func _initialize() -> void:
	var foe := Arena.EnemyScript.new()
	foe.max_hp = 100
	for remaining in [100, 71, 70, 36, 35, 1]:
		foe.hp = remaining
		assert(foe.phase() == (1 if remaining > 70 else (2 if remaining > 35 else 3)), "Boss phase threshold")
	foe.free()
	for pair: Array in Arena.PAIRS:
		var picks := {}
		picks[pair[0]] = 1
		assert(Arena.pair_hint(pair[1], picks).contains(pair[2]), "Offer previews the pair")
		picks[pair[1]] = 1
		assert(Arena.pair_hint(pair[0], picks) == "", "Cannot activate a pair twice")
	var plots := ConfigFile.new()
	plots.set_value("cleared", "0_easy", true)
	plots.set_value("clears", "0_hard", 10)
	plots.set_value("clears", "2_medium", 1)
	assert(Progress.garden(plots) == [2, 0, 1, 0, 0, 0], "One bloom per difficulty including legacy saves")
	assert(Scenery.ground_tint(0) != Color.WHITE and Scenery.ground_tint(100) == Color.WHITE, "Blight fades")
	var roster := {}
	for i in GameData.LEVELS.size():
		var kind: String = GameData.LEVELS[i].bosses[0].kind
		assert(GameData.LEVELS[i].bosses.size() == 1 and not roster.has(kind))
		roster[kind] = true
		assert(Arena.BOSS_HINTS.has(kind) and GameData.BOSS_NAMES.has(kind))
		assert(GameData.challenger(0, 8.0, i).kind == kind and GameData.challenger(i + 6, 99.0).kind == kind)
	var line := Arena.EnemyScript.strike_pattern("scorpion", 3, 0, Vector3.RIGHT)
	assert(line.size() == 5 and line.has(Vector3.ZERO))
	for spot in line:
		assert(spot.z == 0.0, "A sidestep avoids the stinger")
	for spot in Arena.EnemyScript.strike_pattern("moth", 3, 0, Vector3.RIGHT):
		assert(spot.length() > Arena.EnemyScript.STRIKE_RADIUS, "Moth leaves a safe centre")
	var cross := Arena.EnemyScript.strike_pattern("eye", 1, 0, Vector3.RIGHT)
	var rotated := Arena.EnemyScript.strike_pattern("eye", 3, 1, Vector3.RIGHT)
	assert(cross.size() == 5 and rotated.size() == 9 and not rotated.has(cross[1]))
	assert(GameData.challenger(2, 30.0)["time"] == 30.0, "Respect the recovery interval")
	Progress.path = "user://mode_test_%s.cfg" % Time.get_ticks_usec()
	var coach := RunUI.new()
	assert(coach.hint(1, true, 0, 0, 0, 0).contains("Drag"))
	assert(coach.hint(2, true, 0, 0, 1, 0) == "")
	assert(coach.hint(5, false, 1, 0, 10, 0) == "")
	assert(coach.hint(10, false, 1, 0, 20, 0).contains("Shift"))
	assert(coach.hint(20, true, 1, 1, 100, 0).contains("CAST"))
	assert(Progress.reward(5, 1, true) == 40)
	assert(Progress.mastery("glim", 39).points == 39)
	assert(Progress.mastery("glim", 1).promoted)
	assert(Progress.mastery("glim").summary.contains("Sprout"))
	assert(Progress.mastery("glim", 460).summary.contains("Champion"))
	assert(Progress.mastery("munch").points == 0)
	assert(Progress.record_run("wriggle", 12, 75, 10).is_empty())
	var closest := Progress.next_goals()
	assert(closest.size() == 2 and closest[0].name == "Cobble" and closest[1].name == "Lilypip")
	assert(closest[0].label.contains("enemies") and closest[0].fraction == 0.75)
	assert(closest[1].label.contains("Stomp") and closest[1].progress == "10/20")
	assert(Progress.best_time("Boss Rush", 0, "easy", 60) == 60)
	assert(Progress.best_time("Boss Rush", 0, "easy", 80) == 60, "Faster wins rush")
	assert(Progress.best_time("Endless", 0, "easy", 90) == 90)
	assert(Progress.best_time("Endless", 0, "easy", 95) == 95, "Longer wins endless")
	assert(Progress.best_time("Endless", 0, "hard") == -1 and Progress.clears(0, "any") == 0, "Records isolated")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
	Progress.path = Progress.DEFAULT_PATH
	assert(is_zero_approx(Sfx.level_db(100)), "Full volume keeps the original mix")
	assert(is_equal_approx(db_to_linear(Sfx.level_db(50)), 0.5), "Half volume halves amplitude")
	var power := Guardian.Power.new()
	for guardian in GameData.CHARACTERS:
		assert(Guardian.Power.MOVES.has(guardian.id), "Every guardian has a charged ability")
	assert(not power.perfect(), "No reward outside a dash")
	power.dodge_available = true
	assert(power.perfect() and not power.perfect() and power.charge == 25.0, "Only one perfect per dash")
	power.gain(95)
	assert(power.charge == 100.0 and power.perfects == 1)
	var chooser := Arena.new()
	chooser.weapon = Arena.WeaponScript.new()
	chooser.weapon.kind = "mud"
	chooser.player = Guardian.new()
	chooser.char_data = GameData.CHARACTERS[0]
	chooser._reroll()
	assert(not chooser.reroll_used)
	chooser.awaiting_choice = true
	chooser.pending_levels = 1
	chooser._make_options()
	var previous_cards: Array = chooser.last_offer.duplicate()
	chooser._reroll()
	var replacements: Array = chooser.last_offer.duplicate()
	assert(replacements.size() == 3 and chooser.reroll_used)
	for id in replacements:
		assert(not previous_cards.has(id))
	for id in Arena.BLESSINGS:
		assert(RunUI.TONES.has(id))
	chooser._reroll()
	assert(chooser.last_offer == replacements and chooser.pending_levels == 1)
	chooser.weapon.free()
	chooser.player.free()
	chooser.free()
	var arena := Arena.new()
	var dummy := {"is_dead": false, "world": arena, "global_position": Vector3.ZERO, "data": {"id": "wriggle"}}
	assert(not power.activate(dummy) and power.charge == 100.0 and power.uses == 0, "No target costs nothing")
	var charging := Arena.EnemyScript.new()
	charging.is_boss = true
	charging.charge_state = "aim"
	arena.boss_spawned = true
	arena.enemies_cache = [charging]
	arena.add_xp(arena.xp_next)
	assert(arena.pending_levels == 1 and not arena.awaiting_choice, "Never interrupt a charge warning")
	charging.charge_state = ""
	charging.dazed = 1.0
	assert(arena._boss_attacking(), "Preserve the damage window")
	charging.dazed = 0.0
	assert(not arena._boss_attacking(), "Release the queued level after recovery")
	charging.free()
	arena.enemies_cache.clear()
	arena.pending_levels = 0
	arena.boss_spawned = false
	var flowers := Scenery.flower_bed(arena)
	for i in 80:
		Scenery.plant(flowers, i, Vector3.ZERO, i % 6, 1.0)
	assert(flowers.visible_instance_count == flowers.instance_count, "Long runs reuse the same flower bed")
	for back in [Vector3.BACK, Vector3.LEFT, Vector3.BACK.rotated(Vector3.UP, PI / 4)]:
		var focus := Arena.safe_focus(-back * 10, Vector3.ZERO, back, 1.0)
		assert(is_equal_approx(focus.dot(back), -2.1), "Keep the guardian clear of the lower HUD")
		assert(is_equal_approx(Arena.safe_focus(back, Vector3.ZERO, back, 1.0).dot(back), 1.0), "Leave small shifts alone")
		# A landing cross far away is followed a little each frame, not all at once.
		var far := Vector3.UP.cross(back) * 12.0
		var step := Arena._glide_landing(Vector3.ZERO, far, 1.0 / 60.0)
		assert(step.length() > 0.0 and step.length() < 2.0, "Glide toward the landing cross")
		var tracked := Vector3.ZERO
		for i in 60:
			tracked = Arena._glide_landing(tracked, far, 1.0 / 60.0)
		assert(tracked.distance_to(far) < 0.05, "Reach the landing cross within a second")
		var kept := Arena.safe_focus(Vector3.ZERO, tracked, back, 1.0)
		assert(Arena.safe_focus(kept, tracked, back, 1.0).is_equal_approx(kept), "Keep the landing cross on screen")
	var protected := Guardian.new()
	protected.world = arena
	arena.finished = true
	protected.hurt(10, "late projectile")
	assert(protected.damage_taken == 0 and protected.last_hit == "", "No hits after victory")
	protected.free()
	arena.finished = false
	assert(Arena.encounter_fov(-1) == 50.0, "Normal camera without a boss")
	assert(Arena.encounter_fov(0) > 50.0, "Keep close-range attacks visible")
	assert(Arena.encounter_fov(12) == Arena.encounter_fov(40), "Limit zoom at long range")
	assert(Arena.boss_pullback(-1) == 0.0 and Arena.boss_pullback(7) < 0.05, "Little pullback at middle range")
	assert(Arena.boss_pullback(1) > 0.1, "Pull back when a boss is right next to the guardian")
	assert(Arena.boss_pullback(20) > 0.0 and Arena.boss_pullback(20) <= 0.25, "Limited pullback")
	var far := Arena.boss_framing(Vector3(30, 0, 0))
	assert(far.x > 4.0 and far.x < 6.0, "Frame a distant boss but keep the guardian in view")
	assert(Arena.boss_framing(Vector3(2, 0, 0)).x < 1.0, "Barely move for a close boss")
	var toward := Vector3(0, 0, 10)
	assert(Arena.boss_framing(toward, Vector3.BACK).length() > Arena.boss_framing(toward, Vector3.FORWARD).length() + 0.5,
		"A boss on the camera side gets a stronger shift so it stays on screen")
	assert(Arena.boss_framing(Vector3(30, 0, 0)) == Arena.boss_framing(Vector3(30, 0, 0), Vector3.ZERO), "Old framing without a camera side")
	assert(Arena._rim_bias(Vector3(5, 0, 0)) == Vector3.ZERO, "No rim shift in the middle")
	var rim := Arena._rim_bias(Vector3(21, 3, 0))
	assert(rim.x < -3.0 and is_zero_approx(rim.y) and is_zero_approx(rim.z), "At the rim the camera looks back over the arena")
	assert(Arena._spread(Vector3(3, 0, 0), 1.5) == Vector3.ZERO, "Neighbours out of reach don't push")
	assert(Arena._spread(Vector3(0.5, 2, 0), 1.5).x > 0.6 and Arena._spread(Vector3(0.5, 0, 0), 1.5).y == 0.0, "Close neighbours push apart, flat")
	assert(Arena._spread(Vector3.ZERO, 1.5).length() == 1.0, "Two Blight on the same spot still separate")
	assert(Arena._hold_radius(0) == 0.0 and Arena._hold_radius(Arena.CLOSE_LIMIT - 1) == 0.0, "The nearest few may attack")
	assert(Arena._hold_radius(Arena.CLOSE_LIMIT) > 3.0, "The next one waits outside touching range")
	assert(Arena._hold_radius(60) > Arena._hold_radius(20) and Arena._hold_radius(60) < 12.0, "A big crowd spreads over a disc, not the arena")
	var tips := Arena._lane_chevrons(16.0, 2.0)
	assert(tips.size() >= 4, "Chevrons along the whole lane")
	for tip in tips:
		assert(absf(tip.z) < 8.0, "Chevrons stay on the lane")
	var pool := [{"id": "a"}, {"id": "b"}, {"id": "c"}, {"id": "d"}, {"id": "e"}]
	var order := Arena._fresh_first(pool, ["weapon", "a", "b"]).map(func(o: Dictionary) -> String: return o["id"])
	assert(order == ["c", "d", "e", "a", "b"], "Offer new blessings first")
	assert(Arena._fresh_first(pool.slice(0, 2), ["a", "b"]).size() == 2, "Repeat when nothing else is left")
	assert(Sfx.ducked_db("jump", -2.0, 1.0, 2.0) == -2.0 + Sfx.ROUTINE_DB + Sfx.DUCK_DB, "Quieter jumps during a warning")
	assert(Sfx.ducked_db("jump", -2.0, 3.0, 2.0) == -2.0 + Sfx.ROUTINE_DB, "Routine jumps sit under threats afterwards")
	assert(Sfx.ducked_db("roar", 0.0, 1.0, 2.0) == 0.0, "Warnings keep their volume")
	var sound: Sfx = load("res://scripts/audio.gd").new()
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, Sfx.MUSIC_BUS)
	sound._set_music_db(-6.0)
	assert(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Sfx.MUSIC_BUS)) == -6.0, "Music dips on its own bus")
	AudioServer.remove_bus(AudioServer.get_bus_index(Sfx.MUSIC_BUS))
	sound.free()
	var dirs := Arena._burst_directions(10)
	assert(dirs.size() == 10 and absf(dirs[0].angle_to(dirs[1]) - TAU / 10) < 0.001, "Evenly spaced impact dashes")
	assert(Arena.build_summary("Mud Burst", 3, {}) == "Mud Burst Lv 3", "Weapon only")
	assert(Arena.build_summary("Silk Shot", 2, {"speed": 1, "stomp": 2}) == "Silk Shot Lv 2   ·   Heavy Landing x2   ·   Swift Breeze",
		"Most picked blessings first")
	assert(Arena._blocks_view(Vector2.ZERO, Vector2(0, 10), Vector2(0.5, 4), 2.0), "Boss in front of the guardian")
	assert(not Arena._blocks_view(Vector2.ZERO, Vector2(0, 10), Vector2(0, 12), 2.0), "Boss behind the guardian")
	assert(not Arena._blocks_view(Vector2.ZERO, Vector2(0, 10), Vector2(5, 4), 2.0), "Boss off to the side")
	var Weapon := load("res://scripts/weapon.gd")
	var mud: Node3D = Weapon.new()
	mud.kind = "mud"
	mud.level = GameData.MAX_WEAPON_LEVEL - 1
	var evolve: String = mud.evolve_desc()
	assert(evolve.begins_with("Damage") and evolve.contains("→") and evolve.count("\n") == 1, "The evolution card lists two changes, so it fits its card")
	assert(mud.level == GameData.MAX_WEAPON_LEVEL - 1, "Describing the evolution leaves the weapon as it was")
	mud.free()
	var soon := Arena.new()
	soon.boss_schedule = [{"kind": "boss", "time": 180.0}, {"kind": "golem", "time": 30.0}]
	soon.compress_bosses(20.0)
	assert(is_equal_approx(float(soon.boss_schedule[0]["hp_scale"]), 1.0 / 3.0) and soon.boss_schedule[0]["time"] == 20.0,
		"A boss nine times early has a third of its health")
	assert(soon.boss_schedule[1]["hp_scale"] == 1.0, "A boss that comes later than planned is not made stronger")
	soon.free()
	assert(Guardian.short_cause("Rot King's slam") == "slam" and Guardian.short_cause("Blightling") == "Blightling", "Short hit causes")
	assert(Guardian.short_cause("") == "", "No cause, no word")
	assert(Guardian.footprint_color(false, 0.0).is_equal_approx(Color(Guardian.FOOT_SAFE, 0.9)), "Gold footprint when safe")
	for t: float in [0.0, 0.3, 1.1]:
		var warned := Guardian.footprint_color(true, t)
		assert(warned.r > 0.9 and warned.g < 0.2 and warned.a >= 0.75, "Red footprint inside a warned attack")
	var Nav := load("res://scripts/crowd_nav.gd")
	var pillar := [{"pos": Vector3.ZERO, "r": 2.0}]
	var straight := Vector3.RIGHT
	assert(Nav.detour(Vector3(-20, 0, 0), Vector3(20, 0, 0), straight, pillar, 0.5, 1.0) == straight, "Far platforms do not bend the path")
	var bent: Vector3 = Nav.detour(Vector3(-4, 0, 0.3), Vector3(6, 0, 0), straight, pillar, 0.5, 1.0)
	assert(bent.z > 0.3 and bent.x > 0.0 and is_equal_approx(bent.length(), 1.0), "Pass a platform on the near side, still moving on")
	assert(Nav.detour(Vector3(-4, 0, 6), Vector3(6, 0, 0), straight, pillar, 0.5, 1.0) == straight, "A clear path stays straight")
	var circling: Vector3 = Nav.detour(Vector3(-3, 0, 0), Vector3(0.5, 1.5, 0), straight, pillar, 0.5, 1.0)
	assert(absf(circling.x) < 0.6 and absf(circling.z) > 0.7, "Circle a platform the guardian stands on")
	assert(Nav.detour(Vector3(-3, 0, 0), Vector3(0.5, 1.5, 0), straight, pillar, 0.5, -1.0).z * circling.z < 0.0, "Each Blight circles its own way")
	var Queue := load("res://scripts/message_queue.gd")
	var banner := Label.new()
	var queue = Queue.new(banner)
	queue.push("Swarm incoming!")
	queue.push("A treasure chest!")
	queue.push("A treasure chest!")
	queue.push("Swarm incoming!")
	assert(banner.text == "Swarm incoming!" and queue.waiting == ["A treasure chest!"], "Messages wait their turn, without repeats")
	for extra: String in ["One", "Two", "Three"]:
		queue.push(extra)
	assert(queue.waiting.size() == Queue.MAX_WAITING and queue.waiting[-1] == "Three", "A long queue keeps the newest")
	queue._next()
	assert(banner.text == "Two" and queue.waiting == ["Three"], "The next message follows")
	banner.free()
	assert(TouchControls.scroll_room(0.0, 1000.0, 400.0) == Vector2i(0, 1), "More cards to the right at the start")
	assert(TouchControls.scroll_room(600.0, 1000.0, 400.0) == Vector2i(1, 0), "More cards to the left at the end")
	assert(TouchControls.scroll_room(0.0, 300.0, 400.0) == Vector2i(0, 0), "A strip that fits needs no arrows")
	var Ground := load("res://scripts/ground_detail.gd")
	for level: Dictionary in GameData.LEVELS:
		var th := Scenery.theme(level["theme"])
		var lip: Color = Ground.lip_color(level["theme"], th["pillar_top"])
		var floor_tone := (th["ground_light"] as Color).lerp(th["ground_dark"], 0.5)
		assert(absf(lip.get_luminance() - floor_tone.get_luminance()) > 0.2, "%s platform lips stand out from the ground" % level["theme"])
	assert(Arena.EnemyScript.can_touch("") and Arena.EnemyScript.can_touch("up"), "Surfaced Blight hurts on touch")
	assert(not Arena.EnemyScript.can_touch("under") and not Arena.EnemyScript.can_touch("rise"),
		"A Burrower underground or rising only hurts through its warned eruption")
	var Events := load("res://scripts/map_events.gd")
	var openings := {}
	for level: Dictionary in GameData.LEVELS:
		var wave: Array = Events.opening(level["theme"])
		assert(wave.size() == 5, "Five Blight open every map")
		openings[str(wave)] = true
		for kind: String in wave:
			assert(GameData.ENEMY_NAMES.has(kind), "Opening Blight have names")
	assert(openings.size() >= 4, "Maps open with different Blight")
	assert(Events.opening("desert").has("burrower"), "Sand Burrowers open the dunes")
	var rock := [{"pos": Vector3(0, 0, -3), "r": 1.2}]
	assert(Events.sheltered(Vector3.ZERO, Vector3.BACK, rock), "A pillar upwind blocks the gust")
	assert(not Events.sheltered(Vector3.ZERO, Vector3.FORWARD, rock), "A pillar downwind gives no shelter")
	assert(not Events.sheltered(Vector3(4, 0, 0), Vector3.BACK, rock), "A pillar off to the side gives no shelter")
	assert(GameData.ENEMY_NAMES.has("burrower") and GameData.ENEMY_NAMES.has("pylon"), "New Blight have names")
	var Shot := load("res://scripts/enemy_shot.gd")
	assert(is_equal_approx(Shot.reticle_scale(0.0, 1.2), 1.0), "The reticle meets the landing ring on impact")
	assert(Shot.reticle_scale(1.2, 1.2) > Shot.reticle_scale(0.6, 1.2) and Shot.reticle_scale(9.0, 1.2) <= 2.2, "The reticle closes in")
	var Zone := load("res://scripts/zone.gd")
	assert(Zone.decay_scale(2.0) == 1.0 and Zone.decay_scale(0.5) < 1.0 and Zone.decay_scale(-1.0) >= 0.35, "Fire dies down")
	var warned_world := Arena.new()
	var mover := Node3D.new()
	warned_world.dangers.append([Vector3.ZERO, Vector2(2, 2), 0.0, 5.0, 2.0, mover])
	assert(warned_world.in_danger(Vector3(1.5, 0, 0)), "Inside a slam warning")
	mover.position = Vector3(10, 0, 0)
	assert(not warned_world.in_danger(Vector3(1.5, 0, 0)) and warned_world.in_danger(Vector3(9, 0, 0)),
		"A warning that follows its owner is tested where the owner is now")
	warned_world.time_alive = 6.0
	assert(not warned_world.in_danger(Vector3(9, 0, 0)), "Expired warnings are safe")
	mover.free()
	warned_world.free()
	var Layout := load("res://scripts/arena_layout.gd")
	assert(Layout.plan("garden").is_empty(), "Sunny Garden keeps its random scatter")
	for theme: String in ["frost", "desert", "night", "volcano", "core"]:
		var plan: Array = Layout.plan(theme)
		assert(plan.size() >= 4, "%s has its own layout" % theme)
		for i in plan.size():
			var a: Dictionary = plan[i]
			var outer: float = float(a["r"]) + (1.3 if a["terrace"] else 0.0)
			var at: Vector3 = a["pos"]
			assert(at.length() + outer < Arena.ARENA_RADIUS - 1.0, "%s: every piece is inside the arena" % theme)
			assert(at.length() > outer + 3.0, "%s: the start stays clear" % theme)
			for j in range(i + 1, plan.size()):
				var b: Dictionary = plan[j]
				var gap: float = at.distance_to(b["pos"]) - outer - float(b["r"]) - (1.3 if b["terrace"] else 0.0)
				assert(gap > 1.5, "%s: room to run between pieces" % theme)
			for lava: Vector3 in Layout.pools(theme):
				assert(at.distance_to(lava) > outer + 2.6, "%s: rocks stand clear of the lava" % theme)
	var stairs: Array = Layout.plan("frost")
	for i in range(1, stairs.size()):
		assert(float(stairs[i]["h"]) > float(stairs[i - 1]["h"]) and float(stairs[i]["h"]) - float(stairs[i - 1]["h"]) < 0.8,
			"Frosty Peaks climbs in small steps")
	assert(Layout.LANDMARK_DISTANCE - 5.0 > Arena.ARENA_RADIUS, "Landmarks stay outside the play area")
	var Enemy := load("res://scripts/enemy.gd")
	var night: StandardMaterial3D = Enemy.outline_for("night")
	var frost: StandardMaterial3D = Enemy.outline_for("frost")
	assert(night.albedo_color.v > 0.8 and frost.albedo_color.v < 0.2, "Light outlines on dark maps, dark ink on pale ones")
	assert(night.cull_mode == BaseMaterial3D.CULL_FRONT and night.grow and Enemy.outline_for("night") == night, "Outline shells are shared")
	assert(is_equal_approx(Arena.EnemyScript.outline_for("night", 0.5).grow_amount, night.grow_amount * 0.5),
		"A baked body sized in world units gets the same outline width as its unit-sized parts did")
	var lines: Array[String] = Weapon.compare_stats({"damage": 15.0, "cooldown": 2.0, "count": 3}, {"damage": 20.0, "cooldown": 1.8, "count": 3})
	assert(lines == ["Damage 15 → 20", "Every 2 s → 1.8 s"], "Upgrade cards show the numbers that change")
	var area := Rect2(0, 0, 200, 100)
	assert(BossMarker.edge_point(area, Vector2(1, 0)) == Vector2(200, 50), "Boss to the right")
	assert(BossMarker.edge_point(area, Vector2(0, -3)) == Vector2(100, 0), "Boss ahead")
	assert(BossMarker.edge_point(area, Vector2(1, 1)) == Vector2(150, 100), "Boss behind and to the right")
	var reach := Arena.new()
	assert(reach.charge_reach(Vector3.ZERO, Vector3.RIGHT, 14.0, 1.0) == 14.0, "Open ground")
	assert(reach.charge_reach(Vector3(20, 0, 0), Vector3.RIGHT, 14.0, 1.0) <= 3.0, "Stop at the arena edge")
	reach.obstacles.append({"pos": Vector3(6, 0, 0), "r": 2.0})
	assert(reach.charge_reach(Vector3.ZERO, Vector3.RIGHT, 14.0, 1.0) <= 3.5, "Stop at a pillar")
	reach.free()
	var bless := [{"id": "speed"}, {"id": "dash"}, {"id": "jump"}, {"id": "stomp"}]
	assert(Arena._suited_first(bless, ["stomp"]).map(func(o: Dictionary) -> String: return o["id"]) == ["speed", "stomp", "dash", "jump"],
		"A suited blessing takes the second slot")
	assert(Arena._suited_first(bless, ["heal"]) == bless, "Nothing suits: keep the order")
	assert(GameData.returning_note(GameData.LEVELS[0]) == "", "First visit: no note")
	assert(GameData.returning_note(GameData.LEVELS[4]).contains("charges twice"), "Ember Volcano warns of the double charge")
	for c: Dictionary in GameData.CHARACTERS:
		for id: String in c["suits"]:
			assert(Arena.BLESSINGS.has(id), "Suited blessings exist")
	for lv: Dictionary in GameData.LEVELS.slice(1, 5):
		var early: Array = lv["enemies"].filter(func(e: Array) -> bool: return not e[0] in ["slime", "runner"] and e[1] <= 10)
		assert(not early.is_empty(), "%s shows its own kind of enemy early" % lv["name"])
	var danger := Arena.new()
	danger.dangers.append([Vector3.ZERO, Vector2(7, 7), 0.0, 1.0, 7.0])
	assert(danger.in_danger(Vector3(6.9, 0, 0)), "Outer edge of a slam")
	assert(not danger.in_danger(Vector3(5, 0, 5)), "Safe outside the circle")
	danger.dangers.clear()
	danger.dangers.append([Vector3.ZERO, Vector2(1, 8), 0.0, 5.0])
	assert(danger._covers_danger({"pos": Vector3(0, 0, 7), "r": 1.0}), "Scenery on a lane")
	assert(not danger._covers_danger({"pos": Vector3(5, 0, 0), "r": 1.0}), "Scenery beside a lane")
	assert(danger.in_danger(Vector3(0.5, 0, 3)) and not danger.in_danger(Vector3(3, 0, 3)), "Landing inside a lane")
	var out := Autoplay.escape(danger, Vector3(0.5, 0, 3))
	assert(not danger.in_danger(Vector3(0.5, 0, 3) + out * 2.5), "The review bot steps out of a lane")
	var ring := Autoplay.ring_point(Vector3(20, 3, 0), Vector3(2, 0, 0))
	assert(ring.is_equal_approx(Vector3(2 + Autoplay.BOSS_RING, 0, 0)), "The review bot closes in on a boss from its side")
	assert(Autoplay.BOSS_RING > Autoplay.BOSS_KEEP, "The fighting ring is outside the distance it keeps")
	assert(Autoplay.ring_point(Vector3(2, 0, 0), Vector3(2, 0, 0)).distance_to(Vector3(2, 0, 0)) == Autoplay.BOSS_RING,
		"Standing on the boss still gives a ring point")
	danger.time_alive = 6.0
	assert(not danger._covers_danger({"pos": Vector3(0, 0, 7), "r": 1.0}), "Expired marker")
	danger.free()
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
	cfg.set_value("unlocked", "plume", true)
	assert(Progress.is_unlocked(GameData.CHARACTERS.back(), cfg), "Already earned guardians stay unlocked")
	assert(Progress.goal(GameData.CHARACTERS[3], cfg).complete, "Legacy Sunny Garden win unlocks Glim")
	assert(Progress.goal(GameData.CHARACTERS[10], cfg).progress == "2/3", "Count each distinct map once")
	assert(Progress.goal(GameData.CHARACTERS[4], cfg).progress == "0/100")
	Autoplay.apply_args(PackedStringArray(["--fullsave"]))
	assert(Progress.path == Autoplay.REVIEW_SAVE and Progress.unlocked_count() == GameData.CHARACTERS.size(),
		"Review recordings use a scratch save with every guardian")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
	Progress.path = Progress.DEFAULT_PATH
	_test_merged_enemy_parts()
	print("UNIT_TESTS_PASSED")
	quit()


## Enemy bodies are baked into a few meshes so big crowds stay cheap to draw.
func _test_merged_enemy_parts() -> void:
	var bosses := ["boss", "golem", "scorpion", "moth", "eye", "beetle"]
	for kind: String in ["slime", "runner", "spitter", "brute", "wisp", "shielder", "bomber", "splitter",
			"burrower", "pylon"] + bosses:
		var m: Node3D = CharacterModel.build_enemy(kind, 0.6)
		var body := m.get_node("Body")
		var see_through := 0
		var opaque_loose := 0
		for c in body.get_children():
			if c is MeshInstance3D and String(c.name).begins_with("@"):
				if CharacterModel._mergeable((c as MeshInstance3D).material_override):
					opaque_loose += 1
				else:
					see_through += 1
		if kind in bosses:
			# A boss fades when it blocks the view, so its parts must stay separately sortable.
			assert(body.get_node_or_null("MergedParts") == null, "The %s boss keeps separate parts" % kind)
		else:
			assert(opaque_loose == 0 and body.get_node_or_null("MergedParts") != null, "Every solid %s part is merged" % kind)
			var again: Node3D = CharacterModel.build_enemy(kind, 0.6)
			assert((again.get_node("Body/MergedParts") as MeshInstance3D).mesh == (body.get_node("MergedParts") as MeshInstance3D).mesh,
				"Enemies of one kind share their merged mesh")
			again.free()
		if kind == "wisp":
			assert(see_through > 0, "See-through wisp parts stay separate so they still sort back to front")
		m.free()
	var plain: Node3D = CharacterModel.build_enemy("slime", 0.6, false)
	assert(plain.get_node_or_null("Body/MergedParts") == null, "The cover render can still build enemies from parts")
	plain.free()
	var bomber: Node3D = CharacterModel.build_enemy("bomber", 0.6)
	assert(bomber.get_node_or_null("Body/Spark") != null, "Named parts stay separate")
	bomber.free()
	# Placement, colour, glow and shadows survive the merge.
	var b := Node3D.new()
	CharacterModel.sphere(b, 0.5, Color.RED, Vector3(2, 0, 0))
	CharacterModel.sphere(b, 0.5, Color.BLUE, Vector3(-2, 0, 0), Vector3(-1, 1, 1))
	CharacterModel.sphere(b, 0.1, Color.YELLOW, Vector3(0, 1, 0), Vector3.ONE, 3.0)
	CharacterModel._merge_parts(b, "unit-test")
	var big := b.get_node("MergedParts") as MeshInstance3D
	var small := b.get_node("MergedDetails") as MeshInstance3D
	assert(b.get_child_count() == 2, "Three parts become a shadow mesh and a detail mesh")
	assert(big.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and small.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var box := big.mesh.get_aabb()
	assert(box.position.distance_to(Vector3(-2.5, -0.5, -0.5)) < 0.05 and box.end.distance_to(Vector3(2.5, 0.5, 0.5)) < 0.05,
		"Merged parts keep their positions")
	var colors: PackedColorArray = big.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert(colors.has(Color.RED) and colors.has(Color.BLUE), "Plain parts keep their colours as vertex colours")
	var glow := small.mesh.surface_get_material(0) as StandardMaterial3D
	assert(glow.emission_enabled and glow.emission == Color.YELLOW, "Glowing parts keep their glowing material")
	# The mirrored sphere still faces outward: its first triangle's normal points away from its centre.
	var arrays := big.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var outward := 0
	var inward := 0
	for t in range(0, idx.size(), 3):
		var a := verts[idx[t]]
		var n := (verts[idx[t + 2]] - a).cross(verts[idx[t + 1]] - a)
		var centre := Vector3(2, 0, 0) if a.x > 0.0 else Vector3(-2, 0, 0)
		if n.length() > 0.0001:
			if n.dot(a - centre) > 0.0:
				outward += 1
			else:
				inward += 1
	assert(inward == 0 and outward > 0, "Merged triangles, mirrored ones too, keep facing outward")
	b.free()
	# Map scenery: static parts merge; fading props (in a group) and meshes without normals stay.
	var deco := Node3D.new()
	for i in 5:
		CharacterModel.cone(deco, 0.05, 0.3, Color.GREEN, Vector3(i, 0, 0))
	var mill := Node3D.new()
	mill.add_to_group("tall_props")
	deco.add_child(mill)
	CharacterModel.cylinder(mill, 0.5, 3.0, Color.GRAY, Vector3.ZERO)
	var flat := ArrayMesh.new()
	var flat_arrays := []
	flat_arrays.resize(Mesh.ARRAY_MAX)
	flat_arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.FORWARD])
	flat.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, flat_arrays)
	var skyline := MeshInstance3D.new()
	skyline.mesh = flat
	skyline.material_override = CharacterModel.shared_mat(Color.BLUE, 0.0, 1.0)
	deco.add_child(skyline)
	var custom := CharacterModel.cone(deco, 0.05, 0.3, Color.GREEN, Vector3(1, 0, 1))
	var unshaded := CharacterModel.mat(Color.GREEN)
	unshaded.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	custom.material_override = unshaded
	CharacterModel.cone(deco, 0.05, 0.3, Color.GREEN, Vector3(40, 0, 0))
	CharacterModel.cone(deco, 0.05, 0.3, Color.GREEN, Vector3(41, 0, 0))
	var cached := CharacterModel._merged_cache.size()
	CharacterModel.merge_scenery(deco)
	assert(mill.get_parent() == deco and mill.get_child_count() == 1, "Fading props keep their own parts")
	assert(skyline.get_parent() == deco, "Meshes without normals are left alone")
	assert(custom.get_parent() == deco, "Parts with their own material settings are left alone")
	var merged_meshes := 0
	for c in deco.get_children():
		if String(c.name).begins_with("MergedDetails"):
			merged_meshes += 1
	assert(deco.get_child_count() == 5 and merged_meshes == 2, "Tufts merge per map square, so far squares can be skipped off screen")
	assert(CharacterModel._merged_cache.size() == cached, "One-off scenery is not cached")
	deco.free()
