class_name Courses
extends RefCounted
## Timed challenge routes. Checkpoints sit on real surfaces of the city (y = the floor they stand on).
## The last checkpoint is the finish. Medal times: gold, silver, bronze (seconds), from route-bot runs
## (see tests/route_bot.gd and SPEC.md).

const LIST := [
	{
		"id": "rooftop_run", "name": "Rooftop Run",
		"blurb": "West to east along the main-street rooftops, over the skybridge, along the billboard.",
		"teaches": "Gaps, vaults, a slide, a ledge grab, a wall run and a roll.",
		"start": Vector3(-68.5, 9.6, -14.0), "yaw": PI * 0.5,
		"cps": [Vector3(-49.0, 10.2, -15.0), Vector3(-34.0, 9.0, -13.0), Vector3(-17.0, 11.4, -14.5),
			Vector3(0.0, 11.4, -18.0), Vector3(34.0, 11.0, -22.5), Vector3(52.0, 6.0, -16.0), Vector3(78.0, 7.6, -14.0)],
		"medals": [25.0, 31.5, 43.0],  # bot 22.53 s
	},
	{
		"id": "alley_cat", "name": "Alley Cat",
		"blurb": "Street level to the south rooftops: barriers, the footbridge, three roofs, then the big drop.",
		"teaches": "Street vaults, a slide, climbing, a ledge grab and a high roll.",
		"start": Vector3(-66.0, 0.12, -8.5), "yaw": PI * 0.5,
		"cps": [Vector3(-46.0, 0.12, -8.5), Vector3(-44.5, 6.6, 2.0), Vector3(-44.0, 8.0, 15.0),
			Vector3(-27.0, 6.8, 14.0), Vector3(-12.5, 9.6, 13.0), Vector3(-1.0, 0.0, 2.0)],
		"medals": [21.5, 27.0, 36.5],  # bot 19.22 s
	},
	{
		"id": "skyline_dash", "name": "Skyline Dash",
		"blurb": "Drop to F2, ride the billboard into the construction site, take the ramp to the top and walk the crane home.",
		"teaches": "A rolling drop, a wall run, ramps and a long balance on the crane jib.",
		"start": Vector3(14.0, 12.8, 14.0), "yaw": PI * 0.5,
		"cps": [Vector3(37.5, 9.0, 13.0), Vector3(57.0, 9.6, 22.0), Vector3(76.5, 12.8, 30.0),
			Vector3(48.0, 12.8, 26.0), Vector3(19.0, 12.8, 22.0)],
		"medals": [33.0, 41.0, 56.0],  # bot 29.32 s
	},
]


static func get_course(id: String) -> Dictionary:
	for c in LIST:
		if c.id == id:
			return c
	return {}


static func medal_for(c: Dictionary, t: float) -> int:
	var m: Array = c.medals
	if t <= m[0]:
		return 3
	if t <= m[1]:
		return 2
	if t <= m[2]:
		return 1
	return 0


static func fmt_time(t: float) -> String:
	if t <= 0.0:
		return "--:--.--"
	var m := int(t / 60.0)
	var s := t - m * 60.0
	return "%d:%05.2f" % [m, s]
