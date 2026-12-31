extends RefCounted

const Collection = preload("res://collection.gd")

const COLS = 7
const ROWS = 9
const CAPACITY = COLS * ROWS
const START_POCKET = [23, 24, 25, 30, 31, 32, 37, 38, 39]
const START_GENERATORS = [25, 30, 32, 37, 39]
const START_FLOUR = [23, 24]
const START_WEB = 22
const ENERGY_MAX = 100
const ENERGY_INTERVAL = 120
const STORAGE_MAX = 18
const LEGACY_STORAGE_MAX = 16
const STORAGE_START = 6
const GENERATOR_TAPS = 15
const GENERATOR_COOLDOWN = 180
const GENERATOR_BOOST_GEMS = 5
const BUBBLE_SECONDS = 60
const CHAINS = [
	["Flour", "Dough", "Bread roll", "Croissant", "Berry tart", "Celebration cake"],
	["Coffee beans", "Ground coffee", "Espresso", "Latte", "Iced mocha", "Coffee service"],
	["Seeds", "Seedling", "Houseplant", "Tulip", "Bouquet", "Rose planter"],
	["Thread", "Fabric", "Pincushion", "Patchwork", "Embroidered pouch", "Quilt"],
	["Yarn ball", "Yarn skein", "Felt mouse", "Toy fish", "Kitten bed", "Cat tower"],
]
const GENERATORS = ["Bakery oven", "Espresso machine", "Garden kit", "Sewing machine", "Mochi"]
const ROOMS = ["Front steps", "Pantry", "Kitchen", "Garden", "Craft room", "Guest room", "Veranda", "Lighthouse"]
const COSTS = [10, 25, 45, 75, 110, 150, 210, 275]
const GOALS = [10, 75, 300]
const PERIOD_REWARDS = [3, 12, 35]
const FESTIVAL_SECONDS = 2 * 86400
const FESTIVAL_CELLS = 42
const FESTIVAL_THEMES = ["Snowberry Bakery", "Starlight Workshop", "Seaglass Regatta", "January Kite Festival", "Ganesh Celebration", "Dussehra Garland Fair"]
const FESTIVAL_ART = ["bakery", "sky", "harbour", "kites", "modaks", "garlands"]
const SEASONAL_FIRST_THEME = 3
const SEASONAL_ITEMS = [
	["Kite-string spool", "Kite-making supplies", "Paper kite", "Decorated kite", "Festival kite", "Kite trophy"],
	["Modak", "Pair of modaks", "Modak plate", "Festive modak tray", "Offering basket", "Golden offering tray"],
	["Marigold bloom", "Marigold pair", "Marigold strand", "Flower toran", "Decorated floral arch", "Victory flower arch"],
]
const FROSTY_TARGETS = [10, 25, 50]
const FROSTY_REWARDS = [3, 6, 12]
const FESTIVAL_CHAINS = [0, 2, 3, 3, 0, 2]
const EVENT_DAYS = 5
const EVENT_GOAL = 10
const EVENT_GEMS = 3
const DELUXE_GEMS = 5
const AD_GEMS = 2
const ACHIEVEMENTS = [10, 50, 150, 500, 1500, 5000]
const SAVE = "user://estate-v1.json"

var state: Dictionary
var persistent: bool
var held_bubble := -1
# Session-only undo: layout changes only. No economic action can be reversed.
var last_layout_move: Dictionary = {}
var pack_random := RandomNumberGenerator.new()

func _init(save_to_disk := true):
	persistent = save_to_disk
	state = fresh()
	if persistent:
		for path in [SAVE, SAVE + ".bak"]:
			var recovered := read_save(path)
			if not recovered.is_empty():
				state = recovered
				break
	if not state.has("snow_stars"):
		var spent := 0
		for index in range(int(state.restored)):
			spent += COSTS[index]
		state.snow_stars = maxi(0, int(state.delivered) * 10 - spent)
	if not state.has("collection"):
		state.collection = Collection.fresh()
	if not state.has("storage_slots"):
		state.storage_slots = LEGACY_STORAGE_MAX
	if not state.has("event_energy"):
		state.event_energy = 0
	if not state.has("smileys"):
		state.smileys = 0
	tick(now())

static func read_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var decoded = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not decoded is Dictionary or decoded.get("version") != 1:
		return {}
	var defaults := fresh()
	for key in defaults:
		if key in ["snow_stars", "storage_slots", "collection", "guided_start", "event_energy", "smileys"] and not decoded.has(key):
			continue
		if not decoded.has(key):
			return {}
		var value = decoded[key]
		var expected = defaults[key]
		if expected is int:
			if not (value is int or value is float) or value < -1 or value != floor(value):
				return {}
			decoded[key] = int(value)
		elif typeof(value) != typeof(expected):
			return {}
	if decoded.board.size() != CAPACITY or decoded.storage.size() > STORAGE_MAX:
		return {}
	if decoded.get("snow_stars", 0) < 0 or int(decoded.get("storage_slots", LEGACY_STORAGE_MAX)) not in [6, 8, 10, 12, 14, 16, 18]:
		return {}
	if decoded.storage.size() > decoded.get("storage_slots", LEGACY_STORAGE_MAX):
		return {}
	if decoded.periods.size() != GOALS.size() or decoded.order_ids.size() != 3:
		return {}
	if decoded.energy < 0 or decoded.energy > ENERGY_MAX or decoded.coins < 0 or decoded.gems < 0:
		return {}
	if decoded.restored < 0 or decoded.restored > ROOMS.size() or decoded.achievements < 0 or decoded.achievements > ACHIEVEMENTS.size():
		return {}
	for container in ["board", "storage"]:
		for piece in decoded[container]:
			if piece == null and container == "board":
				continue
			if not piece is Dictionary or piece.get("kind") not in ["item", "generator", "bubble"]:
				return {}
			for key in ["chain", "level", "lock"]:
				var value = piece.get(key)
				if not (value is int or value is float) or value < 0 or value != floor(value):
					return {}
				piece[key] = int(value)
			if piece.chain >= CHAINS.size() or piece.lock > 2:
				return {}
			if piece.kind == "generator":
				if piece.level > 2 or piece.lock != 0 or container == "storage":
					return {}
				for key in ["charges", "ready_at"]:
					var value = piece.get(key, 0)
					if not (value is int or value is float) or value < 0 or value != floor(value):
						return {}
					if piece.has(key):
						piece[key] = int(value)
				if piece.get("charges", 0) > GENERATOR_TAPS:
					return {}
			elif piece.level >= CHAINS[piece.chain].size():
				return {}
			elif piece.kind == "bubble":
				var expires = piece.get("expires")
				if container != "board" or piece.lock != 0 or not (expires is int or expires is float) or expires <= 0 or expires != floor(expires):
					return {}
				piece.expires = int(expires)
	for period in decoded.periods:
		if not period is Dictionary or not period.get("claimed") is bool:
			return {}
		if not (period.get("key") is int or period.get("key") is float):
			return {}
		if not (period.get("count") is int or period.get("count") is float) or period.count < 0:
			return {}
	for id in decoded.order_ids:
		if not (id is int or id is float) or id < 0 or id != floor(id):
			return {}
	if decoded.has("merge_event"):
		var event = decoded.merge_event
		if not event is Dictionary or not event.get("counts") is Array or event.counts.size() != EVENT_DAYS:
			return {}
		for key in ["start_day", "claimed", "deluxe_claimed"]:
			if not (event.get(key) is int or event.get(key) is float) or event[key] < 0 or event[key] != floor(event[key]):
				return {}
			event[key] = int(event[key])
		for count in event.counts:
			if not (count is int or count is float) or count < 0 or count > EVENT_GOAL or count != floor(count):
				return {}
	for currency in ["event_energy", "smileys"]:
		if decoded.get(currency, 0) < 0:
			return {}
	for mode in ["festival", "frosty", "trail_board", "sanctuary"]:
		if not decoded.has(mode):
			continue
		var run = decoded[mode]
		if not run is Dictionary or not run.get("board") is Array or run.board.size() != FESTIVAL_CELLS:
			return {}
		for key in ["cycle", "discovered", "claimed", "draws", "credits"]:
			var value = run.get(key)
			if not (value is int or value is float) or value != floor(value) or value < 0:
				return {}
			run[key] = int(value)
		if mode in ["frosty", "sanctuary"]:
			for key in ["score", "tiers"]:
				var value = run.get(key)
				if not (value is int or value is float) or value != floor(value) or value < 0:
					return {}
				run[key] = int(value)
			if run.tiers > 7:
				return {}
		if run.discovered > 31 or run.claimed > 31 or (run.claimed & run.discovered) != run.claimed:
			return {}
		for index in range(FESTIVAL_CELLS):
			var level = run.board[index]
			if not (level is int or level is float) or level != floor(level) or (index == 0 and level != -2) or (index != 0 and (level < -1 or level > 5)):
				return {}
			run.board[index] = int(level)
	if decoded.has("collection"):
		if not Collection.valid(decoded.collection):
			return {}
		Collection.compact(decoded.collection)
	return decoded

static func now() -> int:
	return int(Time.get_unix_time_from_system())

static func item(chain: int, level := 0) -> Dictionary:
	return {"chain": chain, "level": level, "kind": "item", "lock": 0}

static func fresh() -> Dictionary:
	var board: Array = []
	board.resize(CAPACITY)
	for index in range(CAPACITY):
		if index not in START_POCKET:
			board[index] = item((index + index / COLS) % CHAINS.size())
			board[index].lock = 1
	for chain in range(GENERATORS.size()):
		board[START_GENERATORS[chain]] = {"chain": chain, "level": 0, "kind": "generator", "lock": 0}
	for index in START_FLOUR:
		board[index] = item(0)
	board[START_WEB] = item(0, 1)
	board[START_WEB].lock = 2
	return {"snow_stars": 0, "storage_slots": STORAGE_START, "version": 1, "board": board, "storage": [], "energy": ENERGY_MAX, "energy_clock": now(),
		"coins": 25, "gems": 10, "event_energy": 0, "smileys": 0, "merges": 0, "delivered": 0, "restored": 0, "seen": 0,
		"tutorial": 0, "guided_start": true, "periods": [{}, {}, {}], "login_day": -1, "streak": 0, "achievements": 0,
		"collection": Collection.fresh(), "sound": true, "order_ids": [0, 1, 2], "next_order": 3}

func save() -> void:
	last_layout_move.clear()
	if not persistent:
		return
	var temp = SAVE + ".tmp"
	var file = FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_error("Nestoria save could not open temporary file.")
		return
	file.store_string(JSON.stringify(state))
	file.close()
	var absolute = ProjectSettings.globalize_path(SAVE)
	if not read_save(SAVE).is_empty():
		DirAccess.copy_absolute(absolute, absolute + ".bak")
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), absolute) != OK:
		push_error("Nestoria save could not replace live file.")

func tick(time: int) -> bool:
	var changed := false
	for index in range(CAPACITY):
		var piece = state.board[index]
		if piece != null and piece.kind == "bubble" and index != held_bubble and int(piece.expires) <= time:
			state.board[index] = null
			changed = true
	if state.energy < ENERGY_MAX:
		var gained := maxi(0, time - int(state.energy_clock)) / ENERGY_INTERVAL
		if gained > 0:
			state.energy = mini(ENERGY_MAX, int(state.energy) + gained)
			state.energy_clock = time if state.energy == ENERGY_MAX else int(state.energy_clock) + gained * ENERGY_INTERVAL
			changed = true
	var day := time / 86400
	var date := Time.get_date_dict_from_unix_time(time)
	var keys := [day, (day + 3) / 7, date.year * 12 + date.month]
	for period in range(keys.size()):
		if state.periods[period].get("key", -1) < keys[period]:
			state.periods[period] = {"key": keys[period], "count": 0, "claimed": false}
			changed = true
	if changed:
		save()
	return changed

func generator_wait(piece: Dictionary, time: int) -> int:
	return maxi(0, int(piece.get("ready_at", 0)) - time)

func generator_charges(piece: Dictionary, time: int) -> int:
	var ready_at: int = piece.get("ready_at", 0)
	if ready_at > 0:
		return GENERATOR_TAPS if time >= ready_at else 0
	return GENERATOR_TAPS - int(piece.get("charges", 0))

func spawn(index: int, time: int) -> bool:
	if not valid(index):
		return false
	var source = state.board[index]
	if source == null or source.kind != "generator" or source.lock != 0 or generator_wait(source, time) > 0:
		return false
	tick(time)
	var free := empty_near(index)
	if free == -1 or state.energy < 1:
		return false
	if state.energy == ENERGY_MAX:
		state.energy_clock = time
	state.energy -= 1
	source.charges = GENERATOR_TAPS - generator_charges(source, time) + 1
	source.ready_at = time + GENERATOR_COOLDOWN if source.charges == GENERATOR_TAPS else 0
	state.board[free] = item(source.chain, randi_range(0, int(source.level)))
	save()
	return true

func boost_generator(index: int, time: int, rewarded := false) -> bool:
	if not valid(index) or (not rewarded and state.gems < GENERATOR_BOOST_GEMS):
		return false
	var source = state.board[index]
	if source == null or source.kind != "generator" or source.lock != 0 or generator_wait(source, time) == 0:
		return false
	if not rewarded:
		state.gems -= GENERATOR_BOOST_GEMS
	source.charges = 0
	source.ready_at = 0
	save()
	return true

func empty_near(index: int) -> int:
	var best := -1
	var distance := CAPACITY
	for other in range(CAPACITY):
		if state.board[other] == null:
			var steps := absi(other % COLS - index % COLS) + absi(other / COLS - index / COLS)
			if steps < distance:
				best = other
				distance = steps
	return best

func valid(index: int) -> bool:
	return index >= 0 and index < CAPACITY

func move(from: int, to: int) -> String:
	if not valid(from) or not valid(to) or from == to:
		return ""
	var time := now()
	tick(time)
	var source = state.board[from]
	var target = state.board[to]
	if source == null or source.lock != 0 or source.kind == "bubble":
		return ""
	if target == null:
		record_layout_move(from, to)
		return "move"
	if source.kind != "item" or target.kind != "item":
		return ""
	var matching: bool = source.chain == target.chain and source.level == target.level
	if not matching or source.level >= CHAINS[source.chain].size() - 1:
		if matching or target.lock != 0:
			return ""
		record_layout_move(from, to)
		return "swap"
	state.board[to] = item(source.chain, int(source.level) + 1)
	state.board[from] = null
	state.merges += 1
	state.event_energy += 1
	if int(state.merges) % 20 == 0:
		Collection.award(state.collection, "Common")
	record_event_merge(time)
	state.tutorial = maxi(state.tutorial, 1)
	for period in state.periods:
		period.count += 1
	for neighbor in [to - COLS, to + COLS, to - 1 if to % COLS else -1, to + 1 if to % COLS < COLS - 1 else -1]:
		if valid(neighbor) and state.board[neighbor] != null and state.board[neighbor].lock == 1:
			state.board[neighbor].lock = 0
	if source.level >= 3 and randf() < 0.2:
		spawn_bubble(to, time)
	save()
	return "merge"

# A one-step move/swap undo deliberately excludes merges, orders, spending,
# generator taps and any later saved mutation. It never recreates rewards.
func record_layout_move(source: int, target: int) -> void:
	var previous_source = state.board[source]
	var previous_target = state.board[target]
	state.board[source] = previous_target
	state.board[target] = previous_source
	save()
	last_layout_move = {"source": source, "target": target, "at_source": previous_target.duplicate(true) if previous_target != null else null, "at_target": previous_source.duplicate(true)}

func can_undo_move() -> bool:
	if last_layout_move.is_empty():
		return false
	return state.board[last_layout_move.source] == last_layout_move.at_source and state.board[last_layout_move.target] == last_layout_move.at_target

func undo_move() -> bool:
	if not can_undo_move():
		return false
	var source: int = last_layout_move.source
	var target: int = last_layout_move.target
	var piece = state.board[source]
	state.board[source] = state.board[target]
	state.board[target] = piece
	save()
	return true

func spawn_bubble(index: int, time: int) -> bool:
	var free := empty_near(index)
	if free < 0:
		return false
	var merged: Dictionary = state.board[index]
	var bubble := item(merged.chain, merged.level)
	bubble.kind = "bubble"
	bubble.expires = time + BUBBLE_SECONDS
	state.board[free] = bubble
	return true

func bubble_cost(piece: Dictionary) -> int:
	return 8 * (int(piece.level) + 1)

func hold_bubble_for_ad(index: int, time: int) -> bool:
	if held_bubble >= 0 or not valid(index):
		return false
	var piece = state.board[index]
	if piece == null or piece.kind != "bubble" or int(piece.expires) <= time:
		return false
	held_bubble = index
	return true

func release_held_bubble() -> void:
	held_bubble = -1
	tick(now())

func claim_bubble(index: int, time: int, rewarded := false) -> bool:
	if not valid(index) or (rewarded and held_bubble != index):
		return false
	var piece = state.board[index]
	if piece == null or piece.kind != "bubble" or (not rewarded and int(piece.expires) <= time):
		return false
	if not rewarded:
		var cost: int = bubble_cost(piece)
		if state.coins < cost:
			return false
		state.coins -= cost
	held_bubble = -1
	state.board[index] = item(piece.chain, piece.level)
	save()
	return true

func opening_order_pending() -> bool:
	return state.get("guided_start", false) and int(state.delivered) == 0

func order(slot: int) -> Dictionary:
	if slot < 0 or slot >= state.order_ids.size():
		return {}
	var id := int(state.order_ids[slot])
	var chain := id % CHAINS.size()
	var level := 2 if id == 0 and opening_order_pending() else mini(CHAINS[chain].size() - 1, 1 + id / 9)
	var quantity := mini(3, 1 + id / 45)
	var requirements := [{"chain": chain, "level": level, "quantity": quantity}]
	var coins := (18 + 12 * (1 << level)) * quantity
	var stars := 10 if id == 0 and opening_order_pending() else 10 + (level - 1) * 5 + (quantity - 1) * 7
	if id >= 12 and id % 3 == 0:
		requirements.append({"chain": (chain + 1) % CHAINS.size(), "level": maxi(0, level - 2), "quantity": 1})
		stars += 5
		coins += 15
	return {"chain": chain, "level": level, "quantity": quantity, "required": requirements, "coins": coins, "stars": stars, "event_energy": 2 + level, "smileys": quantity, "sanctuary_points": quantity + level}

func order_matches(request: Dictionary) -> Array[int]:
	var matches: Array[int] = []
	for index in range(CAPACITY):
		var piece = state.board[index]
		if piece != null and piece.kind == "item" and piece.lock == 0 and piece.chain == request.chain and piece.level == request.level:
			matches.append(index)
	return matches

func deliver(slot: int) -> bool:
	var request := order(slot)
	if request.is_empty():
		return false
	var removal: Array[int] = []
	for requirement in request.required:
		var matches := order_matches(requirement)
		if matches.size() < requirement.quantity:
			return false
		removal.append_array(matches.slice(0, requirement.quantity))
	var sanctuary := festival(now(), "sanctuary")
	for index in removal:
		state.board[index] = null
	state.coins += request.coins
	state.snow_stars += request.stars
	state.event_energy += request.event_energy
	state.smileys += request.smileys
	sanctuary.score += request.sanctuary_points
	state.delivered += 1
	unlock_order_border()
	if int(state.delivered) % 3 == 0:
		var cycle := ["Common", "Great", "Rare", "XL Great", "XL Rare", "Advanced"]
		Collection.award(state.collection, cycle[(int(state.delivered) / 3 - 1) % cycle.size()])
	state.tutorial = maxi(state.tutorial, 2)
	state.order_ids[slot] = state.next_order
	state.next_order += 1
	save()
	return true

# Orders open up to two edge crates, preventing a small starting pocket
# from permanently trapping players. Their existing contents are retained.
func unlock_order_border() -> void:
	var frontier: Array[int] = []
	for index in range(CAPACITY):
		var piece = state.board[index]
		if piece == null or piece.lock != 1:
			continue
		for neighbor in [index - COLS, index + COLS, index - 1 if index % COLS else -1, index + 1 if index % COLS < COLS - 1 else -1]:
			if valid(neighbor) and (state.board[neighbor] == null or state.board[neighbor].lock == 0):
				frontier.append(index)
				break
	for index in frontier.slice(0, 2):
		state.board[index].lock = 0

func manage(index: int, action: String) -> bool:
	if not valid(index):
		return false
	var piece = state.board[index]
	if piece == null or piece.lock != 0:
		return false
	if action == "upgrade" and piece.kind == "generator" and piece.level < 2:
		var cost := 160 * (1 + int(piece.level))
		if state.coins < cost:
			return false
		state.coins -= cost
		piece.level += 1
	elif piece.kind == "item" and action in ["store", "sell", "discard"]:
		if action == "store":
			if state.storage.size() >= state.storage_slots:
				return false
			state.storage.append(piece)
		if action == "sell":
			state.coins += 2 * (1 << int(piece.level))
		state.board[index] = null
	else:
		return false
	save()
	return true

func withdraw(index: int) -> bool:
	var free := empty_near(31)
	if free == -1 or index < 0 or index >= state.storage.size():
		return false
	state.board[free] = state.storage.pop_at(index)
	save()
	return true

func storage_upgrade_cost() -> int:
	return 60 + (int(state.storage_slots) - STORAGE_START) * 20

func expand_storage() -> bool:
	var cost := storage_upgrade_cost()
	if state.storage_slots >= STORAGE_MAX or state.coins < cost:
		return false
	state.coins -= cost
	state.storage_slots += 2
	save()
	return true

func restore() -> bool:
	var index := int(state.restored)
	if index >= COSTS.size() or state.snow_stars < COSTS[index]:
		return false
	state.snow_stars -= COSTS[index]
	state.restored += 1
	if index == 1:
		state.energy = ENERGY_MAX
		state.energy_clock = now()
	elif index == 2:
		for piece in state.board:
			if piece != null and piece.kind == "generator" and piece.chain == 2:
				piece.level = maxi(1, int(piece.level))
				break
	save()
	return true

func claim_period(index: int) -> bool:
	if index < 0 or index >= GOALS.size():
		return false
	tick(now())
	var period: Dictionary = state.periods[index]
	if period.claimed or period.count < GOALS[index]:
		return false
	period.claimed = true
	state.gems += PERIOD_REWARDS[index]
	Collection.award(state.collection, ["Great", "XL Epic", "XL Legendary"][index])
	save()
	return true

func login_streak_for_day(day: int) -> int:
	if day <= state.login_day:
		return int(state.streak)
	return mini(7, int(state.streak) + 1) if state.login_day == day - 1 else 1

func claim_login(time: int) -> bool:
	var day := time / 86400
	if day <= state.login_day:
		return false
	state.streak = login_streak_for_day(day)
	state.login_day = day
	state.coins += 20 + 10 * state.streak
	state.gems += state.streak
	save()
	return true

func claim_achievement() -> bool:
	var index := int(state.achievements)
	if index >= ACHIEVEMENTS.size() or state.merges < ACHIEVEMENTS[index]:
		return false
	state.achievements += 1
	state.gems += 5 * int(state.achievements)
	Collection.award(state.collection, ["Rare", "Epic", "Legendary", "Golden Joker", "Super", "Super Joker"][index])
	save()
	return true

func refill(time: int) -> bool:
	if state.gems < 10 or state.energy >= ENERGY_MAX:
		return false
	state.gems -= 10
	state.energy = ENERGY_MAX
	state.energy_clock = time
	save()
	return true

func event_data() -> Dictionary:
	return state.get("merge_event", {"start_day": -1, "counts": [0, 0, 0, 0, 0], "claimed": 0, "deluxe_claimed": 0})

func event_day(time: int) -> int:
	var start_day: int = event_data().start_day
	return int(time / 86400) - start_day if start_day >= 0 else -1

func start_event(time: int) -> bool:
	var day := event_day(time)
	if day >= 0 and day < EVENT_DAYS:
		return false
	var today := int(time / 86400)
	if today < event_data().start_day:
		return false
	# Do not destroy earned free rewards; settle them before the next run.
	for index in range(EVENT_DAYS):
		claim_event_reward(index)
	state.merge_event = {"start_day": today, "counts": [0, 0, 0, 0, 0], "claimed": 0, "deluxe_claimed": 0}
	state.erase("trail_board")
	save()
	return true

func record_event_merge(time: int) -> void:
	var day := event_day(time)
	if day >= 0 and day < EVENT_DAYS:
		state.merge_event.counts[day] = mini(EVENT_GOAL, int(state.merge_event.counts[day]) + 1)

func claim_event_reward(day: int, deluxe := false) -> bool:
	var event := event_data()
	var key := "deluxe_claimed" if deluxe else "claimed"
	if day < 0 or day >= EVENT_DAYS or event.counts[day] < EVENT_GOAL or int(event[key]) & (1 << day):
		return false
	event[key] = int(event[key]) | (1 << day)
	state.gems += DELUXE_GEMS if deluxe else EVENT_GEMS
	if not deluxe:
		Collection.award(state.collection, ["Advanced Puzzle", "Premium Puzzle", "Superb Puzzle", "Premium", "Diamond Puzzle"][day])
	elif day == EVENT_DAYS - 1:
		Collection.award(state.collection, "Diamond")
	save()
	return true

func next_ad_reward_order() -> int:
	return 3 + 5 * int(state.get("last_ad_reward", 0))

func can_offer_ad_reward() -> bool:
	return state.delivered >= next_ad_reward_order()

func grant_ad_reward() -> bool:
	if not can_offer_ad_reward():
		return false
	state.last_ad_reward = 1 + (int(state.delivered) - 3) / 5
	state.gems += AD_GEMS
	save()
	return true

func puzzle_event_active(time: int) -> bool:
	var day := event_day(time)
	return day >= 0 and day < EVENT_DAYS

func open_pack(pack: String, time: int) -> Dictionary:
	var result := Collection.open(state.collection, pack, puzzle_event_active(time), pack_random)
	if not result.is_empty():
		save()
	return result

func use_joker(id: int) -> bool:
	var book: Dictionary = state.collection
	if id < 0 or id >= Collection.CARD_COUNT or book.cards.has(id) or book.jokers < 1:
		return false
	book.jokers -= 1
	book.cards.append(id)
	save()
	return true

func claim_collection_set(index: int) -> bool:
	var book: Dictionary = state.collection
	if index < 0 or index >= Collection.SET_NAMES.size():
		return false
	var flag := 1 << index
	if (int(book.sets_claimed) & flag) != 0 or Collection.set_count(book, index) != Collection.RARITIES:
		return false
	book.sets_claimed = int(book.sets_claimed) | flag
	state.gems += Collection.SET_REWARD
	save()
	return true

func claim_puzzle_collection() -> bool:
	var book: Dictionary = state.collection
	if book.puzzle_claimed or book.puzzles.size() != Collection.PUZZLE_COUNT:
		return false
	book.puzzle_claimed = true
	state.gems += Collection.PUZZLE_REWARD
	save()
	return true

func collect_pack_energy(time: int) -> int:
	tick(time)
	var amount := mini(int(state.collection.energy), ENERGY_MAX - int(state.energy))
	if amount > 0:
		state.collection.energy -= amount
		state.energy += amount
		if state.energy == ENERGY_MAX:
			state.energy_clock = time
		save()
	return amount


# Separate event board; main board and its five-day trail remain unchanged.
func festival_cycle(time: int) -> int:
	return maxi(0, time / FESTIVAL_SECONDS)

# Seasonal editions alternate with the regular 48-hour rotation. Dates are
# seasonal windows, not assertions about the exact movable religious holidays.
# The cycle start (India standard time) keeps a board's theme stable across
# midnight, month boundaries, device time zones, and a save/reopen.
static func festival_theme(cycle: int, mode := "festival") -> int:
	if mode != "festival":
		return 0
	var ordinary := posmod(cycle, SEASONAL_FIRST_THEME)
	if cycle < 0 or cycle % 2 != 0:
		return ordinary
	var date := Time.get_date_dict_from_unix_time(cycle * FESTIVAL_SECONDS + 19800)
	match int(date.month):
		1: return 3
		8, 9: return 4
		10: return 5
	return ordinary

static func festival_item_name(theme: int, level: int) -> String:
	if theme >= SEASONAL_FIRST_THEME and theme < FESTIVAL_THEMES.size() and level >= 0 and level < 6:
		return SEASONAL_ITEMS[theme - SEASONAL_FIRST_THEME][level]
	return ""

func festival(time: int, mode := "festival") -> Dictionary:
	if mode not in ["festival", "frosty", "trail_board", "sanctuary"]:
		return {}
	var cycle := festival_cycle(time)
	if mode == "trail_board":
		var day := event_day(time)
		if day < 0 or day >= EVENT_DAYS:
			return {}
		cycle = int(event_data().start_day)
	var old: Dictionary = state.get(mode, {})
	# A backward clock cannot reset the event or duplicate rewards.
	if not old.is_empty() and int(old.cycle) >= cycle:
		return old
	var credits := int(old.get("credits", 0))
	if mode == "festival":
		for i in range(5):
			if int(old.get("discovered", 0)) & (1 << i) and not int(old.get("claimed", 0)) & (1 << i):
				credits += i + 1
	elif mode in ["frosty", "sanctuary"]:
		for i in range(FROSTY_TARGETS.size()):
			if int(old.get("score", 0)) >= FROSTY_TARGETS[i] and not int(old.get("tiers", 0)) & (1 << i):
				credits += FROSTY_REWARDS[i]
	var cells: Array = []
	cells.resize(FESTIVAL_CELLS)
	cells.fill(-1)
	cells[0] = -2
	cells[1] = 0
	cells[2] = 0
	cells[3] = 1
	cells[4] = 1
	state[mode] = {"cycle": cycle, "board": cells, "discovered": 0, "claimed": 0, "draws": 0, "credits": credits}
	if mode in ["frosty", "sanctuary"]:
		state[mode].score = 0
		state[mode].tiers = 0
	save()
	return state[mode]

func festival_generate(time: int, mode := "festival") -> bool:
	var run := festival(time, mode)
	if run.is_empty():
		return false
	var free: int = run.board.find(-1)
	if free < 0:
		return false
	run.board[free] = 1 if int(run.draws) % 4 == 3 else 0
	run.draws += 1
	save()
	return true

func festival_move(source: int, target: int, time: int, mode := "festival") -> String:
	var run := festival(time, mode)
	if run.is_empty() or source <= 0 or target <= 0 or source >= FESTIVAL_CELLS or target >= FESTIVAL_CELLS or source == target:
		return ""
	var level: int = run.board[source]
	var other: int = run.board[target]
	if level < 0:
		return ""
	if other == -1:
		run.board[target] = level
		run.board[source] = -1
		save()
		return "move"
	if other != level or level >= 5:
		return ""
	if state.event_energy < 1:
		return "needs-energy"
	state.event_energy -= 1
	run.board[source] = -1
	run.board[target] = level + 1
	run.discovered = int(run.discovered) | (1 << level)
	if mode in ["frosty", "sanctuary"]:
		run.score += level + 1
	elif mode == "trail_board":
		record_event_merge(time)
	save()
	return "merge"

func festival_discard(index: int, time: int, mode := "festival") -> bool:
	var run := festival(time, mode)
	if run.is_empty() or index <= 0 or index >= FESTIVAL_CELLS or run.board[index] < 0:
		return false
	run.board[index] = -1
	save()
	return true

func festival_claim_ready(run: Dictionary, mode := "festival") -> bool:
	if run.is_empty() or mode == "trail_board":
		return false
	if int(run.credits) > 0:
		return true
	if mode in ["frosty", "sanctuary"]:
		for i in range(FROSTY_TARGETS.size()):
			if int(run.score) >= FROSTY_TARGETS[i] and not int(run.tiers) & (1 << i):
				return true
		return false
	return run.discovered != run.claimed

func festival_claim(time: int, mode := "festival") -> int:
	var run := festival(time, mode)
	if run.is_empty() or mode == "trail_board":
		return 0
	var amount: int = run.credits
	if mode in ["frosty", "sanctuary"]:
		for i in range(FROSTY_TARGETS.size()):
			if int(run.score) >= FROSTY_TARGETS[i] and not int(run.tiers) & (1 << i):
				amount += FROSTY_REWARDS[i]
				run.tiers = int(run.tiers) | (1 << i)
	else:
		for i in range(5):
			if int(run.discovered) & (1 << i) and not int(run.claimed) & (1 << i):
				amount += i + 1
		run.claimed = run.discovered
	run.credits = 0
	state.gems += amount
	if amount > 0:
		save()
	return amount

func exchange_smileys(chain: int) -> bool:
	if chain < 0 or chain >= CHAINS.size() or state.smileys < 5:
		return false
	var free := empty_near(31)
	if free < 0:
		return false
	state.smileys -= 5
	state.board[free] = item(chain, 1)
	save()
	return true

# Called only from the earned-reward callback of a real rewarded ad.
func grant_energy_ad_reward(time: int) -> int:
	tick(time)
	var amount := mini(25, ENERGY_MAX - int(state.energy))
	if amount <= 0:
		return 0
	state.energy += amount
	if state.energy == ENERGY_MAX:
		state.energy_clock = time
	save()
	return amount

