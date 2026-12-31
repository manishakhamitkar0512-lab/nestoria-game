extends SceneTree

const Estate = preload("res://estate.gd")
var failed := false

func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)

func _initialize() -> void:
	var estate := Estate.new(false)
	var time := Estate.now()
	check(estate.state.board.size() == 63, "Board must contain exactly 63 cells")
	for i in range(63):
		var piece = estate.state.board[i]
		check((piece == null or piece.lock == 0) == (i in Estate.START_POCKET), "Exactly central 3x3 cells start unlocked")
	check(estate.move(22, 23) == "", "Locked source must remain in place")
	check(estate.move(23, 24) == "merge", "Matching flour should merge")
	check(estate.state.board[17].lock == 0, "Adjacent snow should clear")
	check(not estate.deliver(0), "A bread roll order must reject dough")
	check(estate.move(24, 22) == "merge", "Matching dough should clear a cobweb")
	check(estate.state.board[22].level == 2, "Cobweb merge should produce a bread roll")
	check(estate.deliver(0), "The first bread roll must complete the opening order")
	check(estate.state.coins == 91, "Delivery coins must be awarded exactly once")
	check(estate.state.board[22] == null, "Delivered item must be consumed")
	check(not estate.opening_order_pending(), "Opening ends after the first delivery")
	check(estate.state.order_ids[0] == 3, "Delivery must rotate its slot")
	for index in Estate.START_GENERATORS:
		check(estate.spawn(index, time), "Each generator must produce an item")
	check(estate.state.energy == 95, "Generator charge must consume energy")
	estate.tick(time + 241)
	check(estate.state.energy == 97, "Offline regeneration must count complete intervals")
	check(estate.manage(17, "store"), "Unlocked items should enter storage")
	check(estate.withdraw(0), "Stored items should return to the board")
	check(not estate.manage(25, "discard"), "Generator must survive discarding")
	estate.state.coins = 1000
	check(estate.manage(25, "upgrade"), "Generator should upgrade")
	check(estate.manage(17, "sell"), "Free space for the upgraded generator")
	check(estate.spawn(25, time + 242) and estate.state.energy == 96, "Tier-two generator must consume one energy")
	check(estate.restore(), "Restoration should consume Snow Stars")
	check(estate.state.restored == 1 and estate.state.snow_stars == 0, "First repair must consume ten stars")
	var undo := Estate.new(false)
	var before_layout: Array = undo.state.board.duplicate(true)
	var empty := undo.empty_near(23)
	check(undo.move(23, empty) == "move" and undo.can_undo_move(), "Move is eligible for one-step undo")
	check(undo.undo_move() and undo.state.board == before_layout, "Undo restores the exact layout")
	check(not undo.undo_move(), "Undo cannot be repeated")
	undo.state.board[23] = Estate.item(1)
	before_layout = undo.state.board.duplicate(true)
	check(undo.move(23, 24) == "swap" and undo.undo_move() and undo.state.board == before_layout, "Undo restores both swapped items")
	check(undo.move(23, empty) == "move" and undo.spawn(25, time), "Generator tap after move succeeds")
	check(not undo.can_undo_move(), "Generator tap invalidates undo without refunding spent energy")
	var merge_undo := Estate.new(false)
	check(merge_undo.move(23, 24) == "merge" and not merge_undo.undo_move(), "Merge rewards cannot be duplicated by undo")
	var blueprint := Estate.new(false)
	blueprint.state.board[17] = Estate.item(0)
	blueprint.state.board[0] = Estate.item(0)
	blueprint.state.board[0].lock = 1
	check(blueprint.move(17, 0) == "merge" and blueprint.state.board[0].lock == 0, "Matching frost must unlock directly")
	blueprint.state.board[17] = Estate.item(1)
	check(blueprint.move(17, 0) == "swap" and blueprint.state.board[0].chain == 1, "Unfrozen different items can swap")
	for tap in range(Estate.GENERATOR_TAPS):
		var free := blueprint.empty_near(25)
		check(free >= 0 and blueprint.spawn(25, time), "Generator must allow its full set of charges")
		if free >= 0:
			blueprint.state.board[free] = null
	check(not blueprint.spawn(25, time) and blueprint.generator_wait(blueprint.state.board[25], time) == 180, "Generator must stop for three minutes")
	check(blueprint.boost_generator(25, time) and blueprint.state.gems == 5, "Gems must recharge a cooling generator")
	for tap in range(Estate.GENERATOR_TAPS):
		var free := blueprint.empty_near(25)
		check(free >= 0 and blueprint.spawn(25, time), "A refreshed generator must allow all charges")
		if free >= 0:
			blueprint.state.board[free] = null
	check(blueprint.spawn(25, time + 180), "Generator must resume after cooldown")
	blueprint.state.board[31] = Estate.item(0, 3)
	blueprint.state.board[40] = null
	blueprint.state.board[41] = null
	var bubble_index := blueprint.empty_near(31)
	check(blueprint.spawn_bubble(31, time), "Bubble must occupy an empty space")
	check(not blueprint.claim_bubble(bubble_index, time + 60), "Expired bubbles cannot be claimed")
	blueprint.tick(time + 60)
	check(blueprint.state.board[bubble_index] == null, "Expired bubbles must leave the board")
	blueprint.state.coins = 100
	bubble_index = blueprint.empty_near(31)
	check(blueprint.spawn_bubble(31, time) and blueprint.claim_bubble(bubble_index, time), "A live bubble can be opened with coins")
	check(blueprint.state.board[bubble_index].kind == "item" and blueprint.state.coins == 68, "Bubble reward and cost must apply once")
	bubble_index = blueprint.empty_near(31)
	check(blueprint.spawn_bubble(31, time) and blueprint.hold_bubble_for_ad(bubble_index, time), "A live bubble can be reserved during an ad")
	blueprint.tick(time + 60)
	check(blueprint.claim_bubble(bubble_index, time + 60, true) and blueprint.state.coins == 68, "A completed ad can unlock its reserved bubble even if the countdown elapsed")
	check(blueprint.expand_storage() and blueprint.state.storage_slots == 8, "Storage starts at six and can grow with coins")
	var storage_test := Estate.new(false)
	storage_test.state.coins = 100000
	while storage_test.state.storage_slots < Estate.STORAGE_MAX:
		check(storage_test.expand_storage(), "Storage should grow to the approved 18-slot limit")
	check(storage_test.state.storage_slots == 18 and not storage_test.expand_storage(), "Storage must stop at 18")
	blueprint.state.order_ids[0] = 12
	var mixed := blueprint.order(0)
	check(mixed.required.size() == 2, "A mixed order must request two distinct items")
	blueprint.state.board[32] = Estate.item(mixed.chain, mixed.level)
	for index in range(Estate.CAPACITY):
		if index != 32 and blueprint.state.board[index] != null and blueprint.state.board[index].kind == "item" and blueprint.state.board[index].lock == 0:
			blueprint.state.board[index] = null
	check(not blueprint.deliver(0) and blueprint.state.board[32] != null, "Partial orders must leave items on the board")
	var other: Dictionary = mixed.required[1]
	blueprint.state.board[33] = Estate.item(other.chain, other.level)
	check(blueprint.deliver(0) and blueprint.state.snow_stars == mixed.stars, "Mixed orders must pay Snow Stars after both items")
	check(estate.claim_login(time) and not estate.claim_login(time), "Login rewards must be idempotent")
	estate.state.periods[0].count = 10
	check(estate.claim_period(0) and not estate.claim_period(0), "Challenge reward must be idempotent")
	estate.state.merges = 10
	check(estate.claim_achievement() and not estate.claim_achievement(), "Achievements must advance one threshold at a time")
	var original_slot = estate.state.board[25]
	for index in range(Estate.CAPACITY):
		estate.state.board[index] = Estate.item(0)
	estate.state.board[25] = original_slot
	var before = estate.state.energy
	check(not estate.spawn(25, time), "Full board should reject taps")
	check(estate.state.energy == before, "Full board should not waste energy")
	var festival := Estate.new(false)
	check(festival.order(-1).is_empty() and not festival.deliver(3), "Invalid orders cannot consume items")
	check(not festival.claim_period(-1) and not festival.claim_period(3), "Invalid challenge periods are rejected")
	check(festival.move(23, 24) == "merge" and festival.move(24, 22) == "merge", "Main merges succeed")
	check(festival.deliver(0), "Opening order serves")
	check(festival.state.sanctuary.score == 3, "Opening order awards sanctuary points directly")
	check(festival.state.event_energy == 6 and festival.state.smileys == 1, "Orders and merges fund event energy; orders earn Smileys")
	var main_board = festival.state.board.duplicate(true)
	var run := festival.festival(time)
	check(run.board.size() == 42 and run.board[0] == -2, "Separate 42-cell event board")
	check(festival.festival_move(1, 2, time) == "merge" and festival.state.event_energy == 5, "Event merge consumes only event energy")
	check(festival.state.board == main_board and festival.state.energy == 100, "Main board and normal energy unaffected")
	check(festival.festival_claim(time) == 1 and festival.festival_claim(time) == 0, "Discovery reward is issued once")
	check(festival.festival_move(3, 4, time) == "merge", "Next discovery")
	var next_time := (festival.festival_cycle(time) + 1) * Estate.FESTIVAL_SECONDS
	var next := festival.festival(next_time)
	check(next.cycle == run.cycle + 1 and next.credits == 2, "48-hour rotation preserves unclaimed reward")
	check(festival.festival(time).cycle == next.cycle, "Clock rollback cannot restart prior event")
	check(festival.festival_claim(next_time) == 2 and festival.festival_claim(next_time) == 0, "Carryover is issued once")
	festival.state.event_energy = 0
	check(festival.festival_move(1, 2, next_time) == "needs-energy", "Energy shortage prevents mutation")
	check(festival.festival_move(0, 1, next_time) == "" and festival.festival_move(-1, 2, next_time) == "", "Invalid and generator moves are rejected")
	check(festival.festival_generate(next_time), "Event generator produces items")
	festival.state.smileys = 5
	check(festival.exchange_smileys(2) and festival.state.smileys == 0, "Smileys exchange for a main board item")
	check(not festival.exchange_smileys(2), "Cannot overdraw Smileys")
	var sanctuary := Estate.new(false)
	sanctuary.state.event_energy = 2
	var sanct := sanctuary.festival(time, "sanctuary")
	var main_snapshot: Array = sanctuary.state.board.duplicate(true)
	check(sanctuary.festival_move(1, 2, time, "sanctuary") == "merge" and sanct.score == 1, "Animal board earns points")
	check(sanctuary.state.board == main_snapshot and sanctuary.state.event_energy == 1, "Sanctuary stays separate from main board")
	sanct.score = 25
	check(sanctuary.festival_claim(time, "sanctuary") == 9 and sanctuary.festival_claim(time, "sanctuary") == 0, "Sanctuary milestone rewards are idempotent")
	var separate := Estate.new(false)
	separate.state.event_energy = 20
	check(separate.festival(time, "trail_board").is_empty(), "Unstarted trail cannot be played")
	check(separate.start_event(time), "Five-day challenge starts")
	var trail := separate.festival(time, "trail_board")
	var frost := separate.festival(time, "frosty")
	check(trail.board.size() == 42 and frost.board.size() == 42, "Both new challenge boards have 42 cells")
	check(separate.festival_move(1, 2, time, "trail_board") == "merge", "Trail board merges")
	check(separate.event_data().counts[0] == 1 and frost.board[1] == 0, "Trail progress counts separately")
	check(separate.festival_move(1, 2, time, "frosty") == "merge" and frost.score == 1, "Frosty earns points")
	check(separate.event_data().counts[0] == 1, "Frosty does not inflate trail")
	frost.score = 25
	check(separate.festival_claim(time, "frosty") == 9, "Frosty milestones award gems")
	check(separate.festival_claim(time, "frosty") == 0, "Frosty claims cannot repeat")
	frost.score = 50
	var rollover := separate.festival(next_time, "frosty")
	check(rollover.credits == 12 and rollover.score == 0, "Frosty rollover retains unclaimed rewards")
	check(separate.festival_claim(next_time, "frosty") == 12, "Frosty rollover claims once")
	check(separate.festival(time + 5 * 86400, "trail_board").is_empty(), "Expired trail cannot be played")
	separate.state.energy = 80
	separate.state.energy_clock = time
	check(separate.grant_energy_ad_reward(time) == 20 and separate.state.energy == 100, "Earned ad energy capped at maximum")
	check(separate.grant_energy_ad_reward(time) == 0, "No energy overflow")
	# Check fixed seasonal windows without depending on the machine's actual date.
	var seasons := [[1, 3], [8, 4], [9, 4], [10, 5]]
	for season in seasons:
		var stamp := int(Time.get_unix_time_from_datetime_dict({"year": 2027, "month": season[0], "day": 10, "hour": 12}))
		var seasonal_cycle := separate.festival_cycle(stamp)
		seasonal_cycle -= seasonal_cycle % 2
		check(Estate.festival_theme(seasonal_cycle) == season[1], "Seasonal theme matches its window")
		check(Estate.festival_theme(seasonal_cycle + 1) < Estate.SEASONAL_FIRST_THEME, "Seasonal boards alternate with ordinary events")
		check(Estate.festival_theme(seasonal_cycle, "frosty") == 0, "Frosty keeps its own theme")
		for level in range(6):
			check(not Estate.festival_item_name(season[1], level).is_empty(), "Every seasonal item has a unique display chain")
	var winter_time := int(Time.get_unix_time_from_datetime_dict({"year": 2027, "month": 1, "day": 10, "hour": 12}))
	var winter_cycle := separate.festival_cycle(winter_time)
	winter_cycle -= winter_cycle % 2
	var winter_start := winter_cycle * Estate.FESTIVAL_SECONDS
	var seasonal := Estate.new(false)
	seasonal.state.event_energy = 8
	var january_board := seasonal.festival(winter_start)
	check(Estate.festival_theme(january_board.cycle) == 3, "January kite board is selected")
	check(seasonal.festival_generate(winter_start), "New themed board generator works")
	check(seasonal.festival_move(1, 2, winter_start) == "merge" and seasonal.state.event_energy == 7, "Seasonal merge spends one event energy")
	check(seasonal.festival(winter_start + Estate.FESTIVAL_SECONDS - 1).board == january_board.board, "Theme and pieces persist until rollover")
	var ordinary_board := seasonal.festival(winter_start + Estate.FESTIVAL_SECONDS)
	check(ordinary_board.credits == 1 and Estate.festival_theme(ordinary_board.cycle) < 3, "Next edition carries unclaimed seasonal gems")
	check(seasonal.festival_claim(winter_start + Estate.FESTIVAL_SECONDS) == 1, "Seasonal rollover pays rewards exactly once")
	if not failed:
		print("Nestoria economy, board, orders, restoration and reward checks passed.")
	quit(int(failed))


