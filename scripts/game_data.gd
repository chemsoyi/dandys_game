class_name GameData
extends RefCounted
## Static game data: title, the four playable guardians and their weapons.

const GAME_TITLE := "GARDEN GUARD"

const MAX_WEAPON_LEVEL := 5

const CHARACTERS := [
	{
		"id": "thistle",
		"name": "Thistle",
		"role": "Bruiser",
		"desc": "A prickly thistle bud. Whirling thorns shred anything that gets close.",
		"color": Color(0.62, 0.36, 0.85),
		"max_hp": 110.0,
		"speed": 7.0,
		"jump": 10.5,
		"stomp": 25.0,
		"weapon": "orbit",
	},
	{
		"id": "glim",
		"name": "Glim",
		"role": "Sharpshooter",
		"desc": "A cheerful firefly. Fires homing sparks at the nearest foe.",
		"color": Color(1.0, 0.82, 0.25),
		"max_hp": 80.0,
		"speed": 8.0,
		"jump": 10.5,
		"stomp": 20.0,
		"weapon": "bolt",
	},
	{
		"id": "cobble",
		"name": "Cobble",
		"role": "Tank",
		"desc": "A mossy pebble golem. Slow and sturdy; sends out quake pulses.",
		"color": Color(0.6, 0.62, 0.66),
		"max_hp": 160.0,
		"speed": 5.6,
		"jump": 9.6,
		"stomp": 35.0,
		"weapon": "pulse",
	},
	{
		"id": "lilypip",
		"name": "Lilypip",
		"role": "Jumper",
		"desc": "A springy tree frog. Huge jumps, crushing stomps, and lily-pad discs.",
		"color": Color(0.36, 0.8, 0.42),
		"max_hp": 95.0,
		"speed": 7.0,
		"jump": 13.0,
		"stomp": 50.0,
		"weapon": "disc",
	},
]

const WEAPONS := {
	"orbit": {"name": "Thorn Whirl", "evolved": "Bramble Storm"},
	"bolt": {"name": "Spark Shot", "evolved": "Starfall"},
	"pulse": {"name": "Quake Pulse", "evolved": "Earthshaker"},
	"disc": {"name": "Lily Disc", "evolved": "Lotus Cyclone"},
}
