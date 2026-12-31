extends RefCounted
## The game shelf. To add a game: make a folder in games/, extend Node with a
## begin(options) function, and add an entry here with its script path.
const GAMES := [
	{"id": "hitlist", "name": "Hitlist", "script": "res://games/hitlist/hitlist.gd", "art": "res://art/hitlist.png",
		"line": "Blend into the crowd. Find your target. Don't get bonked first."},
	{"id": "repo", "name": "Repo Night", "script": "", "line": "Four burglars, one mansion, one getaway van."},
	{"id": "lastcall", "name": "Last Call", "script": "", "line": "The ship is sinking and the lifeboat is too small."},
	{"id": "king", "name": "King Thief", "script": "", "line": "One crown. Only the person wearing it scores."},
]
static func find(id: String) -> Dictionary:
	for g in GAMES:
		if g.id == id: return g
	return {}
