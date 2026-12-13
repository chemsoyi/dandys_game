class_name GameData
extends RefCounted
## Static game data: title, guardians, weapons, difficulties, maps and bosses.

const GAME_TITLE := "GARDEN GUARD"

const MAX_WEAPON_LEVEL := 5

const CHARACTERS := [
	{
		"id": "thistle", "name": "Thistle", "role": "Bruiser",
		"desc": "A prickly thistle bud. Whirling thorns shred anything that gets close.",
		"color": Color(0.62, 0.36, 0.85), "max_hp": 110.0, "speed": 7.0, "jump": 10.5, "stomp": 25.0,
		"weapon": "orbit", "skill": "", "skill_desc": "",
	},
	{
		"id": "glim", "name": "Glim", "role": "Sharpshooter",
		"desc": "A cheerful firefly. Fires homing sparks at the nearest foe.",
		"color": Color(1.0, 0.82, 0.25), "max_hp": 80.0, "speed": 9.5, "jump": 10.5, "stomp": 20.0,
		"weapon": "bolt", "skill": "fly", "skill_desc": "Flight: hold Jump in mid-air to fly (up to 10 seconds); let go to drop. Tap Jump in mid-air to ground-pound.",
	},
	{
		"id": "cobble", "name": "Cobble", "role": "Tank",
		"desc": "A smooth river pebble wrapped in moss. Slow and sturdy; sends out quake pulses.",
		"color": Color(0.6, 0.62, 0.66), "max_hp": 160.0, "speed": 5.6, "jump": 9.6, "stomp": 35.0,
		"weapon": "pulse", "skill": "", "skill_desc": "",
	},
	{
		"id": "lilypip", "name": "Lilypip", "role": "Jumper",
		"desc": "A springy tree frog. Huge jumps, crushing stomps, and lily-pad discs.",
		"color": Color(0.36, 0.8, 0.42), "max_hp": 95.0, "speed": 7.0, "jump": 13.0, "stomp": 50.0,
		"weapon": "disc", "skill": "", "abilities": ["eat"],
		"skill_desc": "Gobble: every 10 s, snaps up the nearest enemy with its long tongue and swallows it whole, healing 10 HP (not bosses).",
	},
	{
		"id": "puffcap", "name": "Puffcap", "role": "Alchemist",
		"desc": "A sleepy spotted toadstool. Drops lingering toxic clouds on groups of enemies.",
		"color": Color(0.9, 0.25, 0.2), "max_hp": 100.0, "speed": 6.6, "jump": 10.5, "stomp": 25.0,
		"weapon": "cloud", "skill": "regen", "skill_desc": "Regrowth: slowly regenerates health.",
	},
	{
		"id": "zephyr", "name": "Zephyr", "role": "Skyrunner",
		"desc": "A dandelion puff riding the wind. Summons tornadoes that drag enemies in.",
		"color": Color(0.7, 0.85, 1.0), "max_hp": 85.0, "speed": 7.8, "jump": 10.5, "stomp": 22.0,
		"weapon": "tornado", "skill": "double_jump", "skill_desc": "Updraft: press Jump in mid-air to jump again.",
	},
	{
		"id": "prickle", "name": "Prickle", "role": "Defender",
		"desc": "A stubborn little potted cactus. Fires bursts of needles in every direction.",
		"color": Color(0.5, 0.7, 0.3), "max_hp": 140.0, "speed": 6.0, "jump": 10.0, "stomp": 28.0,
		"weapon": "needles", "skill": "thorns", "skill_desc": "Spiny: enemies that touch it get pricked; takes 25% less contact damage.",
	},
	{
		"id": "buzzby", "name": "Buzzby", "role": "Pollinator",
		"desc": "A fuzzy bumblebee. Pollen zaps leap from enemy to enemy.",
		"color": Color(1.0, 0.7, 0.15), "max_hp": 90.0, "speed": 8.2, "jump": 10.5, "stomp": 22.0,
		"weapon": "chain", "skill": "nectar", "abilities": ["fly", "sting"],
		"skill_desc": "Nectar Sense: picks up crystals from much farther away and gains 25% more XP.
Flight: hold Jump in mid-air to fly (up to 10 s).   Sting: when an enemy comes inside the yellow ring, stings it, defeating it at once (recharges in 15 s; not bosses).",
	},
	{
		"id": "sprig", "name": "Sprig", "role": "Skirmisher",
		"desc": "A nimble living maple leaf. Throws spinning maple keys that fly out and come back.",
		"color": Color(0.95, 0.42, 0.18), "max_hp": 90.0, "speed": 7.6, "jump": 11.0, "stomp": 22.0,
		"weapon": "boomerang", "skill": "quickstep", "skill_desc": "Quickstep: dash recharges twice as fast and slices a wider path.",
	},
	{
		"id": "gourdon", "name": "Gourdon", "role": "Bombardier",
		"desc": "A grumpy pumpkin. Lobs exploding seed bombs into the thick of the Blight.",
		"color": Color(0.95, 0.55, 0.15), "max_hp": 130.0, "speed": 6.0, "jump": 10.0, "stomp": 32.0,
		"weapon": "seedbomb", "skill": "revive", "skill_desc": "Second Bloom: once per run, bounces back with half health and a blast instead of falling.",
	},
]

const WEAPONS := {
	"orbit": {"name": "Thorn Whirl", "evolved": "Bramble Storm"},
	"bolt": {"name": "Spark Shot", "evolved": "Starfall"},
	"pulse": {"name": "Quake Pulse", "evolved": "Earthshaker"},
	"disc": {"name": "Lily Disc", "evolved": "Lotus Cyclone"},
	"cloud": {"name": "Toxic Cloud", "evolved": "Plague Garden"},
	"tornado": {"name": "Gust Twister", "evolved": "Hurricane"},
	"needles": {"name": "Needle Burst", "evolved": "Cactus Bloom"},
	"chain": {"name": "Pollen Zap", "evolved": "Hive Storm"},
	"boomerang": {"name": "Maple Key", "evolved": "Autumn Gale"},
	"seedbomb": {"name": "Seed Bomb", "evolved": "Pumpkin Barrage"},
}

const DIFFICULTY_ORDER := ["easy", "medium", "hard"]
const DIFFICULTIES := {
	"easy": {"name": "Easy", "enemy_hp": 0.65, "enemy_dmg": 0.5, "spawn": 0.65, "player_hp": 1.5, "boss_hp": 0.65,
		"color": Color(0.45, 0.85, 0.45)},
	"medium": {"name": "Medium", "enemy_hp": 1.0, "enemy_dmg": 1.0, "spawn": 1.0, "player_hp": 1.0, "boss_hp": 1.0,
		"color": Color(1.0, 0.8, 0.3)},
	"hard": {"name": "Hard", "enemy_hp": 1.35, "enemy_dmg": 1.4, "spawn": 1.3, "player_hp": 0.85, "boss_hp": 1.4,
		"color": Color(1.0, 0.4, 0.4)},
}

const BOSS_NAMES := {"boss": "ROT KING", "golem": "FROST GOLEM", "beetle": "MAGMA BEETLE"}

const ENEMY_NAMES := {
	"slime": "Blightling", "runner": "Thorn Beetle", "spitter": "Spore Spitter", "brute": "Bramble Ogre",
	"bomber": "Puffbomb", "shielder": "Barkback", "wisp": "Gloomwisp", "splitter": "Gloop",
}

## Each map: look (theme), hazard, obstacles, enemy pool [kind, appears_at_seconds, weight],
## boss schedule, and an overall toughness scale.
const LEVELS := [
	{
		"name": "Sunny Garden", "theme": "garden", "hazard": "",
		"desc": "Where it all began. A gentle meadow overrun by the Blight.",
		"pillars": 6, "mushrooms": 3, "scale": 1.0,
		"enemies": [["slime", 0, 10.0], ["runner", 15, 4.0], ["spitter", 40, 2.0], ["brute", 45, 1.5]],
		"bosses": [{"kind": "boss", "time": 180.0, "power": 1.0}],
	},
	{
		"name": "Frosty Peaks", "theme": "frost", "hazard": "ice",
		"desc": "Slippery ice everywhere - you slide when you change direction.",
		"pillars": 6, "mushrooms": 1, "scale": 1.12,
		"enemies": [["slime", 0, 10.0], ["runner", 15, 4.0], ["wisp", 25, 3.0], ["shielder", 45, 2.0], ["brute", 60, 1.0]],
		"bosses": [{"kind": "golem", "time": 180.0, "power": 1.0}],
	},
	{
		"name": "Sunset Dunes", "theme": "desert", "hazard": "quicksand",
		"desc": "Quicksand pits slow you down. Watch out for Puffbombs!",
		"pillars": 5, "mushrooms": 2, "scale": 1.24,
		"enemies": [["slime", 0, 10.0], ["runner", 10, 4.0], ["bomber", 20, 3.0], ["spitter", 35, 2.0], ["splitter", 50, 2.0]],
		"bosses": [{"kind": "beetle", "time": 180.0, "power": 1.0}],
	},
	{
		"name": "Moonlit Grove", "theme": "night", "hazard": "",
		"desc": "A glowing night forest full of bounce mushrooms - and ghosts.",
		"pillars": 4, "mushrooms": 7, "scale": 1.36,
		"enemies": [["slime", 0, 10.0], ["wisp", 10, 4.0], ["splitter", 30, 2.0], ["spitter", 40, 2.0], ["shielder", 50, 2.0], ["brute", 70, 1.0]],
		"bosses": [{"kind": "boss", "time": 180.0, "power": 1.5}],
	},
	{
		"name": "Ember Volcano", "theme": "volcano", "hazard": "volcano",
		"desc": "Lava pools burn and meteors rain from the sky. Lure enemies under them!",
		"pillars": 6, "mushrooms": 2, "scale": 1.5,
		"enemies": [["slime", 0, 10.0], ["runner", 10, 4.0], ["bomber", 15, 3.0], ["shielder", 35, 2.0], ["brute", 45, 2.0], ["wisp", 55, 2.0]],
		"bosses": [{"kind": "beetle", "time": 180.0, "power": 1.5}],
	},
	{
		"name": "Blight Core", "theme": "core", "hazard": "meteor",
		"desc": "The heart of the Blight. Every enemy, falling meteors, and all three bosses.",
		"pillars": 6, "mushrooms": 3, "scale": 1.6,
		"enemies": [["slime", 0, 10.0], ["runner", 10, 4.0], ["wisp", 20, 3.0], ["bomber", 30, 3.0], ["spitter", 40, 2.0],
			["splitter", 50, 2.0], ["shielder", 60, 2.0], ["brute", 70, 1.5]],
		"bosses": [{"kind": "golem", "time": 150.0, "power": 1.3}, {"kind": "beetle", "time": 210.0, "power": 1.3},
			{"kind": "boss", "time": 270.0, "power": 1.6}],
	},
]

const HAZARD_NAMES := {"": "None", "ice": "Slippery ice", "quicksand": "Quicksand", "volcano": "Lava pools & meteors", "meteor": "Meteors"}
