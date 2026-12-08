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
	check(estate.move(23, 24) == "merge", "Matching dough should clear a cobweb")
	check(estate.state.board[24].level == 2, "Cobweb merge should produce a bread roll")
	check(not estate.deliver(0), "An order without its precise item must fail")
	estate.state.board[19] = Estate.item(0, 1)
	check(estate.deliver(0), "Matching order must complete")
	check(estate.state.coins == 67, "Delivery coins must be awarded exactly once")
	check(estate.state.board[19] == null, "Delivered item must be consumed")
	check(estate.state.order_ids[0] == 3, "Delivery must rotate its slot")
	for index in range(1, 6):
		check(estate.spawn(index, time), "Each generator must produce an item")
	check(estate.state.energy == 95, "Generator charge must consume energy")
	estate.tick(time + 241)
	check(estate.state.energy == 97, "Offline regeneration must count complete intervals")
	check(estate.manage(24, "store"), "Unlocked items should enter storage")
	check(estate.withdraw(0), "Stored items should return to the board")
	check(not estate.manage(1, "discard"), "Generator must survive discarding")
	estate.state.coins = 1000
	check(estate.manage(1, "upgrade"), "Generator should upgrade")
	check(estate.spawn(1, time + 242) and estate.state.energy == 95, "Tier-two generator must consume two energy")
	check(estate.restore(), "Restoration should consume coins")
	check(estate.state.restored == 1, "First repair must advance story progression")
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
