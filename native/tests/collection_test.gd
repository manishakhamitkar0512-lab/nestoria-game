extends SceneTree

const Collection = preload("res://collection.gd")
const Estate = preload("res://estate.gd")

func _initialize() -> void:
	var estate := Estate.new(false)
	var book: Dictionary = estate.state.collection
	var now := Estate.now()
	for pack in Collection.PACKS:
		var definition: Dictionary = Collection.PACKS[pack]
		for key in ["cards", "puzzles"]:
			for row in definition.get(key, []):
				assert(row.size() == Collection.RARITIES)
				var total := 0
				for weight in row:
					assert(weight >= 0)
					total += weight
				assert(total == 100, "%s has incomplete pack odds" % pack)
	var common := estate.open_pack("Common", now)
	assert(common.cards.size() == 2 and common.puzzles.is_empty())
	assert(common.cards[0].id % Collection.RARITIES == 0)
	assert(estate.open_pack("Common", now).is_empty())
	Collection.award(book, "Diamond Puzzle")
	assert(estate.open_pack("Diamond Puzzle", now).is_empty())
	assert(book.packs["Diamond Puzzle"] == 1)
	assert(estate.start_event(now))
	var puzzle := estate.open_pack("Diamond Puzzle", now)
	assert(puzzle.puzzles.size() == 4 and puzzle.puzzles[3].id == Collection.DIAMOND_PIECE)
	assert(not estate.puzzle_event_active(now + Estate.EVENT_DAYS * 86400))
	Collection.award(book, "Super Joker")
	var special := estate.open_pack("Super Joker", now)
	assert(special.joker and book.jokers == 1)
	var missing := 0
	while book.cards.has(missing):
		missing += 1
	assert(estate.use_joker(missing))
	assert(not estate.use_joker(missing))
	assert(book.jokers == 0 and book.cards.has(missing))
	Collection.award(book, "Premium")
	var power := estate.open_pack("Premium", now)
	assert(power.energy in [50, 60] and book.energy == power.energy)
	assert(estate.collect_pack_energy(now) == 0)
	estate.state.energy = 95
	estate.state.energy_clock = now
	assert(estate.collect_pack_energy(now) == 5 and book.energy == power.energy - 5)
	assert(estate.state.energy == Estate.ENERGY_MAX)
	assert(not estate.claim_collection_set(0))
	for rarity in range(Collection.RARITIES):
		if not book.cards.has(rarity):
			book.cards.append(rarity)
	assert(estate.claim_collection_set(0) and not estate.claim_collection_set(0))
	for index in range(Collection.PUZZLE_COUNT):
		if not book.puzzles.has(index):
			book.puzzles.append(index)
	assert(estate.claim_puzzle_collection() and not estate.claim_puzzle_collection())
	assert(Collection.valid(JSON.parse_string(JSON.stringify(book))))
	book.cards.append(0)
	assert(not Collection.valid(book))

	var previous := Estate.new()
	previous.state.erase("collection")
	previous.save()
	var migrated := Estate.new()
	assert(migrated.state.collection.packs.Common == 1)
	assert(not migrated.open_pack("Common", now).is_empty())
	assert(Estate.new().state.collection.packs.Common == 0)
	print("Nestoria pack odds, timed puzzle drops, migration, Joker, Energy bank and claim checks passed.")
	quit()
