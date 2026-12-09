extends RefCounted

const COMMON = "Common"
const BASIC = [100, 0, 0, 0, 0]
const GREAT = [75, 25, 0, 0, 0]
const RARE = [68, 23, 9, 0, 0]
const BLOOM = [0, 71, 29, 0, 0]
const XL = [0, 66, 27, 7, 0]
const TWO = [0, 100, 0, 0, 0]
const THREE = [0, 0, 100, 0, 0]
const FOUR = [0, 0, 0, 100, 0]
const FIVE = [0, 0, 0, 0, 100]
const PEARL = [0, 0, 80, 20, 0]

const STANDARD_CARDS = [
	[BASIC, BASIC], [BASIC, GREAT, TWO], [BASIC, GREAT, THREE],
	[GREAT, RARE, BLOOM, FOUR], [RARE, BLOOM, FOUR, FIVE],
]
const STANDARD_PUZZLES = [
	[BASIC], [TWO], [GREAT, THREE], [GREAT, BLOOM, FOUR], [GREAT, XL, PEARL, FIVE],
]
const PACKS = {
	"Common": {"cards": STANDARD_CARDS[0], "puzzles": STANDARD_PUZZLES[0]},
	"Great": {"cards": STANDARD_CARDS[1], "puzzles": STANDARD_PUZZLES[1]},
	"Rare": {"cards": STANDARD_CARDS[2], "puzzles": STANDARD_PUZZLES[2]},
	"Epic": {"cards": STANDARD_CARDS[3], "puzzles": STANDARD_PUZZLES[3]},
	"Legendary": {"cards": STANDARD_CARDS[4], "puzzles": STANDARD_PUZZLES[4]},
	"XL Great": {"cards": [BASIC, GREAT, TWO, GREAT, GREAT], "puzzles": STANDARD_PUZZLES[1]},
	"XL Rare": {"cards": [BASIC, RARE, THREE, BASIC, BLOOM], "puzzles": STANDARD_PUZZLES[2]},
	"XL Epic": {"cards": [GREAT, RARE, BLOOM, FOUR, TWO, XL], "puzzles": STANDARD_PUZZLES[3]},
	"XL Legendary": {"cards": [RARE, BLOOM, FOUR, FIVE, TWO, PEARL], "puzzles": STANDARD_PUZZLES[4]},
	"Advanced": {"cards": STANDARD_CARDS[2], "energy": [25, 30]},
	"Premium": {"cards": STANDARD_CARDS[3], "energy": [50, 60]},
	"Diamond": {"cards": STANDARD_CARDS[4], "energy": [100, 120]},
	"Golden Joker": {"cards": STANDARD_CARDS[4], "puzzles": STANDARD_PUZZLES[4], "joker": 20},
	"Super": {"cards": [RARE, BLOOM, BASIC, TWO, FOUR, FIVE, FIVE], "puzzles": STANDARD_PUZZLES[4]},
	"Super Joker": {"cards": STANDARD_CARDS[3], "puzzles": STANDARD_PUZZLES[3], "joker": 100},
	"Advanced Puzzle": {"puzzles": [BASIC, GREAT, THREE], "energy": [10, 20]},
	"Premium Puzzle": {"puzzles": [GREAT, [0, 68, 32, 0, 0], FOUR], "energy": [30, 40]},
	"Superb Puzzle": {"puzzles": [GREAT, XL, FOUR, FIVE], "energy": [50, 75]},
	"Diamond Puzzle": {"puzzles": [BLOOM, [0, 0, 68, 32, 0], FIVE], "diamond": true},
}
const GROUPS = [
	["Common", "Great", "Rare", "Epic", "Legendary"],
	["XL Great", "XL Rare", "XL Epic", "XL Legendary"],
	["Advanced", "Premium", "Diamond"],
	["Golden Joker", "Super", "Super Joker"],
	["Advanced Puzzle", "Premium Puzzle", "Superb Puzzle", "Diamond Puzzle"],
]
const SET_NAMES = ["Cottage Pantry", "Island Blooms", "Mochi’s Corner"]
const CARD_CHAINS = [0, 2, 4]
const RARITIES = 5
const CARD_COUNT = 15
const PUZZLE_COUNT = 16
const DIAMOND_PIECE = PUZZLE_COUNT - 1
const SET_REWARD = 8
const PUZZLE_REWARD = 15

static func fresh() -> Dictionary:
	return {"packs": {COMMON: 1}, "cards": [], "puzzles": [], "sets_claimed": 0, "puzzle_claimed": false, "jokers": 0, "energy": 0}

static func valid(data: Dictionary) -> bool:
	if not data.get("packs") is Dictionary or not data.get("puzzle_claimed") is bool:
		return false
	for pack in data.packs:
		if not PACKS.has(pack) or not whole(data.packs[pack]):
			return false
	for key in ["cards", "puzzles"]:
		var ids = data.get(key)
		var limit := CARD_COUNT if key == "cards" else PUZZLE_COUNT
		if not ids is Array or ids.size() > limit:
			return false
		for id in ids:
			if not whole(id) or id >= limit or ids.count(id) != 1:
				return false
	for key in ["sets_claimed", "jokers", "energy"]:
		if not whole(data.get(key)):
			return false
	return data.sets_claimed < (1 << SET_NAMES.size())

static func whole(x: Variant) -> bool:
	return (x is int or x is float) and x >= 0 and x == floor(x)

static func compact(data: Dictionary) -> void:
	for key in ["cards", "puzzles"]:
		for index in range(data[key].size()):
			data[key][index] = int(data[key][index])

static func award(data: Dictionary, pack: String) -> void:
	data.packs[pack] = int(data.packs.get(pack, 0)) + 1

static func puzzle_only(pack: String) -> bool:
	return not PACKS[pack].has("cards")

static func open(data: Dictionary, pack: String, puzzle_active: bool, rng: RandomNumberGenerator) -> Dictionary:
	if not PACKS.has(pack) or int(data.packs.get(pack, 0)) < 1:
		return {}
	if puzzle_only(pack) and not puzzle_active:
		return {}
	var definition: Dictionary = PACKS[pack]
	var result := {"cards": [], "puzzles": [], "duplicates": 0, "energy": 0, "joker": false, "pack": pack}
	data.packs[pack] -= 1
	for weights in definition.get("cards", []):
		store_draw(data.cards, result.cards, draw_id(weights, rng), result)
	if puzzle_active:
		for weights in definition.get("puzzles", []):
			store_draw(data.puzzles, result.puzzles, draw_id(weights, rng), result)
		if definition.get("diamond", false):
			store_draw(data.puzzles, result.puzzles, DIAMOND_PIECE, result)
	if definition.has("energy"):
		result.energy = definition.energy[0 if rng.randi_range(1, 100) <= 70 else 1]
		data.energy += result.energy
	if definition.has("joker") and rng.randi_range(1, 100) <= int(definition.joker):
		result.joker = true
		data.jokers += 1
	return result

static func draw_id(weights: Array, rng: RandomNumberGenerator) -> int:
	var roll := rng.randi_range(1, 100)
	for rarity in range(weights.size()):
		roll -= weights[rarity]
		if roll <= 0:
			return rng.randi_range(0, SET_NAMES.size() - 1) * RARITIES + rarity
	assert(false, "Pack odds must total 100%")
	return 0

static func store_draw(ids: Array, draws: Array, id: int, result: Dictionary) -> void:
	var is_new := not ids.has(id)
	draws.append({"id": id, "new": is_new})
	if is_new:
		ids.append(id)
	else:
		result.duplicates += 1

static func set_count(data: Dictionary, set_index: int) -> int:
	var count := 0
	for rarity in range(RARITIES):
		count += int(data.cards.has(set_index * RARITIES + rarity))
	return count

static func odds_text(weights: Array) -> String:
	var outcome := PackedStringArray()
	for rarity in range(weights.size()):
		if weights[rarity] > 0:
			outcome.append("%d-star %d%%" % [rarity + 1, weights[rarity]])
	return "  ·  ".join(outcome)
