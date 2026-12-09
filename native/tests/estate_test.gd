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
	check(estate.move(24, 22) == "", "Locked source must remain in place")
	check(estate.move(22, 23) == "merge", "Matching flour should merge")
	check(estate.state.board[30].lock == 0, "Adjacent snow should clear")
	check(not estate.deliver(0), "A bread roll order must reject dough")
	check(estate.move(23, 24) == "merge", "Matching dough should clear a cobweb")
	check(estate.state.board[24].level == 2, "Cobweb merge should produce a bread roll")
	check(estate.deliver(0), "The first bread roll must complete the opening order")
	check(estate.state.coins == 91, "Delivery coins must be awarded exactly once")
	check(estate.state.board[24] == null, "Delivered item must be consumed")
	check(not estate.opening_order_pending(), "Opening ends after the first delivery")
	check(estate.state.order_ids[0] == 3, "Delivery must rotate its slot")
	for index in range(1, 6):
		check(estate.spawn(index, time), "Each generator must produce an item")
	check(estate.state.energy == 95, "Generator charge must consume energy")
	estate.tick(time + 241)
	check(estate.state.energy == 97, "Offline regeneration must count complete intervals")
	check(estate.manage(30, "store"), "Unlocked items should enter storage")
	check(estate.withdraw(0), "Stored items should return to the board")
	check(not estate.manage(1, "discard"), "Generator must survive discarding")
	estate.state.coins = 1000
	check(estate.manage(1, "upgrade"), "Generator should upgrade")
	check(estate.spawn(1, time + 242) and estate.state.energy == 96, "Tier-two generator must consume one energy")
	check(estate.restore(), "Restoration should consume Snow Stars")
	check(estate.state.restored == 1 and estate.state.snow_stars == 0, "First repair must consume ten stars")
	var blueprint := Estate.new(false)
	blueprint.state.board[17] = Estate.item(0)
	blueprint.state.board[0] = Estate.item(0)
	blueprint.state.board[0].lock = 1
	check(blueprint.move(17, 0) == "merge" and blueprint.state.board[0].lock == 0, "Matching frost must unlock directly")
	blueprint.state.board[17] = Estate.item(1)
	check(blueprint.move(17, 0) == "swap" and blueprint.state.board[0].chain == 1, "Unfrozen different items can swap")
	for tap in range(Estate.GENERATOR_TAPS):
		var free := blueprint.empty_near(1)
		check(free >= 0 and blueprint.spawn(1, time), "Generator must allow its full set of charges")
		if free >= 0:
			blueprint.state.board[free] = null
	check(not blueprint.spawn(1, time) and blueprint.generator_wait(blueprint.state.board[1], time) == 180, "Generator must stop for three minutes")
	check(blueprint.boost_generator(1, time) and blueprint.state.gems == 5, "Gems must recharge a cooling generator")
	for tap in range(Estate.GENERATOR_TAPS):
		var free := blueprint.empty_near(1)
		check(free >= 0 and blueprint.spawn(1, time), "A refreshed generator must allow all charges")
		if free >= 0:
			blueprint.state.board[free] = null
	check(blueprint.spawn(1, time + 180), "Generator must resume after cooldown")
	blueprint.state.board[31] = Estate.item(0, 3)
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
	blueprint.state.order_ids[0] = 12
	var mixed := blueprint.order(0)
	check(mixed.required.size() == 2, "A mixed order must request two distinct items")
	blueprint.state.board[32] = Estate.item(mixed.chain, mixed.level)
	check(not blueprint.deliver(0) and blueprint.state.board[32] != null, "Partial orders must leave items on the board")
	var other: Dictionary = mixed.required[1]
	blueprint.state.board[33] = Estate.item(other.chain, other.level)
	check(blueprint.deliver(0) and blueprint.state.snow_stars == mixed.stars, "Mixed orders must pay Snow Stars after both items")
	check(estate.claim_login(time) and not estate.claim_login(time), "Login rewards must be idempotent")
	estate.state.periods[0].count = 10
	check(estate.claim_period(0) and not estate.claim_period(0), "Challenge reward must be idempotent")
	estate.state.merges = 10
	check(estate.claim_achievement() and not estate.claim_achievement(), "Achievements must advance one threshold at a time")
	var original_slot = estate.state.board[1]
	for index in range(Estate.CAPACITY):
		estate.state.board[index] = Estate.item(0)
	estate.state.board[1] = original_slot
	var before = estate.state.energy
	check(not estate.spawn(1, time), "Full board should reject taps")
	check(estate.state.energy == before, "Full board should not waste energy")
	if not failed:
		print("Nestoria economy, board, orders, restoration and reward checks passed.")
	quit(int(failed))
