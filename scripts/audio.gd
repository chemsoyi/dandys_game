class_name Sfx
extends Node
## Plays sound effects (pooled, rate-limited) and looping music with crossfades.
## Call from anywhere: Sfx.play("jump"), Sfx.music("battle"), Sfx.toggle_music().

const SOUNDS := ["jump", "stomp", "hit", "pop", "gem", "heart", "levelup", "hurt", "zap", "whoosh",
	"boom", "slam", "roar", "warn", "horn", "click", "spawn", "victory", "defeat",
	"dash", "boing", "combo", "chest", "powerup", "spit", "splat"]
const TRACKS := ["menu", "battle", "boss"]
const MUSIC_DB := -9.0
const POOL_SIZE := 16
## Minimum seconds between two plays of the same sound, so crowds don't turn into noise.
## Routine action sounds that get quieter while a warning plays, so the warning stands out.
const DUCKED := ["jump", "stomp", "hit", "pop", "gem", "zap", "whoosh", "dash", "boing", "splat", "spit"]
const DUCK_DB := -9.0
## Routine sounds always sit a little under threats and rewards.
const ROUTINE_DB := -4.0
const MUSIC_BUS := "Music"
const MIN_GAP := {"hit": 0.09, "pop": 0.07, "gem": 0.05, "zap": 0.1, "spawn": 0.15, "whoosh": 0.1, "splat": 0.08}

static var inst: Sfx

var streams := {}
var tracks := {}
var pool: Array[AudioStreamPlayer] = []
var next_player := 0
var last_play := {}
var music_a: AudioStreamPlayer
var music_b: AudioStreamPlayer
var current_track := ""
var music_enabled := true
var effects_level := 100
var music_level := 100
var duck_db := 0.0
var waiting_for_input := false
var duck_until := -1.0
var music_duck: Tween
## In headless runs (automated tests) there is no audio device; the dummy driver never
## finishes playbacks, which shows up as leaks at exit. So stay silent there.
var silent := false


func _ready() -> void:
	inst = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	silent = DisplayServer.get_name() == "headless"
	waiting_for_input = OS.has_feature("web")
	set_process_input(waiting_for_input)
	if waiting_for_input:
		# Request media playback on mobile Safari. Keep Godot's normal Web Audio
		# handling in browsers without audio sessions or in restricted embeds.
		# verify: allow fixed script text, no outside input
		JavaScriptBridge.eval("""
			document.addEventListener('touchend', () => {
				try {
					const session = navigator.audioSession;
					if (session && session.type !== 'playback') session.type = 'playback';
				} catch (_) { /* The host may disallow audio session changes. */ }
			}, {capture: true, passive: true});
		""", true)
	for n: String in SOUNDS:
		streams[n] = load("res://audio/sfx_%s.wav" % n)
	for t: String in TRACKS:
		var s: AudioStreamWAV = load("res://audio/music_%s.wav" % t)
		if s:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = s.data.size() / 2  # 16-bit mono: 2 bytes per sample
		tracks[t] = s
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)
	if AudioServer.get_bus_index(MUSIC_BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, MUSIC_BUS)
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	music_a = AudioStreamPlayer.new()
	music_b = AudioStreamPlayer.new()
	music_a.bus = MUSIC_BUS
	music_b.bus = MUSIC_BUS
	add_child(music_a)
	add_child(music_b)


func _input(event: InputEvent) -> void:
	# A touch becomes a browser activation on release. Start the requested
	# track then, so a blocked autoplay attempt cannot count as playing.
	if event is InputEventScreenTouch:
		if event.pressed:
			return
	elif not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		return
	elif not event.pressed or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	waiting_for_input = false
	set_process_input(false)
	var requested := current_track
	current_track = ""
	_music(requested)


static func play(sound: String, volume_db: float = 0.0, pitch_jitter: float = 0.06, pitch: float = 1.0) -> void:
	if inst:
		inst._play(sound, volume_db, pitch_jitter, pitch)


## Keep routine sounds quieter for the next few seconds.
static func duck(seconds: float) -> void:
	if inst:
		inst.duck_until = Time.get_ticks_msec() / 1000.0 + seconds
		inst._duck_music(seconds)


## Music dips too, on its own bus so crossfades between tracks are unaffected.
func _duck_music(seconds: float) -> void:
	var bus := AudioServer.get_bus_index(MUSIC_BUS)
	if bus < 0:
		return
	if music_duck:
		music_duck.kill()
	music_duck = create_tween()
	music_duck.tween_method(_set_music_db, duck_db, DUCK_DB * 0.7, 0.2)
	music_duck.tween_interval(seconds)
	music_duck.tween_method(_set_music_db, DUCK_DB * 0.7, 0.0, 0.8)


func _set_music_db(db: float) -> void:
	duck_db = db
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(MUSIC_BUS), db + level_db(music_level))


static func level_db(percent: int) -> float:
	return linear_to_db(clampf(percent / 100.0, 0.001, 1.0))


func set_levels(music_percent: int, effects_percent: int) -> void:
	music_level = clampi(music_percent, 0, 100)
	effects_level = clampi(effects_percent, 0, 100)
	_set_music_db(duck_db)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(MUSIC_BUS), music_level == 0)
	if effects_level == 0:
		for p in pool:
			p.stop()


static func ducked_db(sound: String, volume_db: float, now: float, until: float) -> float:
	if not DUCKED.has(sound):
		return volume_db
	return volume_db + ROUTINE_DB + (DUCK_DB if now < until else 0.0)


static func music(track: String) -> void:
	if inst:
		inst._music(track)


static func toggle_music() -> bool:
	if inst == null:
		return false
	inst.music_enabled = not inst.music_enabled
	var t := inst.current_track
	inst.current_track = ""
	if inst.music_enabled:
		inst._music(t)
	else:
		inst.music_a.stop()
		inst.music_b.stop()
		inst.current_track = t
	return inst.music_enabled


func _play(sound: String, volume_db: float, pitch_jitter: float, pitch: float = 1.0) -> void:
	if silent or effects_level == 0:
		return
	var stream: AudioStream = streams.get(sound)
	if stream == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var gap: float = MIN_GAP.get(sound, 0.0)
	if now - float(last_play.get(sound, -10.0)) < gap:
		return
	last_play[sound] = now
	# Every attack warning briefly lowers routine sounds, so it is heard over the fight.
	if sound == "warn":
		duck_until = maxf(duck_until, now + 0.8)
	var p := pool[next_player]
	next_player = (next_player + 1) % pool.size()
	p.stream = stream
	p.volume_db = ducked_db(sound, volume_db, now, duck_until) + level_db(effects_level)
	p.pitch_scale = pitch * (1.0 + randf_range(-pitch_jitter, pitch_jitter))
	p.play()


func _music(track: String) -> void:
	if track == current_track:
		return
	current_track = track
	if not music_enabled or silent or waiting_for_input:
		return
	# Crossfade: the old track fades out on one player while the new one fades in on the other.
	var old := music_a
	var new := music_b
	music_a = new
	music_b = old
	if old.playing:
		var out := create_tween()
		out.tween_property(old, "volume_db", -40.0, 0.8)
		out.tween_callback(old.stop)
	var stream: AudioStream = tracks.get(track)
	if stream == null:
		new.stop()
		return
	new.stream = stream
	new.volume_db = -40.0
	new.play()
	var fade := create_tween()
	fade.tween_property(new, "volume_db", MUSIC_DB, 0.8)


func _exit_tree() -> void:
	# Stop everything so no playback objects outlive the game at shutdown.
	for p in pool:
		p.stop()
		p.stream = null
	for p in [music_a, music_b]:
		p.stop()
		p.stream = null
	streams.clear()
	tracks.clear()


func stop_music() -> void:
	current_track = ""
	for p in [music_a, music_b]:
		if p.playing:
			var out := create_tween()
			out.tween_property(p, "volume_db", -40.0, 0.5)
			out.tween_callback(p.stop)
