extends RefCounted
## Round modifiers. The rules live in sim.gd (look for has("...")); this is the list players vote on.
const LIST := {
	"statues": ["Statues", "When the whistle blows, the crowd freezes. So should you."],
	"props": ["Actual Props", "Press Q to become a barrel, a plant or a crate. Once per life."],
	"theft": ["Identity Theft", "Bonk someone and you're wearing their clothes."],
	"heads": ["Big Heads", "Huge heads, longer reach."],
	"feet": ["Two Left Feet", "Nobody here can walk in a straight line, you included."],
	"onebonk": ["One Bonk", "One swing each. Miss, and you need a present to get another. Hits pay 100 extra."],
}
static func title(id: String) -> String: return LIST[id][0]
static func rule(id: String) -> String: return LIST[id][1]
static func names(ids: Array) -> String: return " + ".join(ids.map(title))
