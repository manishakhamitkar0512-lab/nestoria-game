extends SceneTree

const Estate = preload("res://estate.gd")
var estate := Estate.new(false)
var simulated_time := Estate.now()
var protected: Array[int] = []
var needed: Array = []

func free_junk() -> bool:
	for i in range(Estate.CAPACITY):
		var piece = estate.state.board[i]
		if piece == null or piece.kind != "item" or piece.lock != 0 or i in protected:
			continue
		var required := false
		for requirement in needed:
			if piece.chain == requirement.chain and piece.level == requirement.level:
				required = true
				break
		if not required:
			return estate.manage(i, "sell")
	return false

func produce(chain: int, level: int) -> int:
	if level == 0:
		var generator: int = Estate.START_GENERATORS[chain]
		while true:
			var cooldown: int = estate.generator_wait(estate.state.board[generator], simulated_time)
			simulated_time += maxi(cooldown, Estate.ENERGY_INTERVAL if estate.state.energy == 0 else 0)
			estate.tick(simulated_time)
			var slot := estate.empty_near(generator)
			if slot < 0 and free_junk():
				slot = estate.empty_near(generator)
			if slot < 0 or not estate.spawn(generator, simulated_time):
				push_error("Progression could not generate an item")
				quit(1)
				return -1
			if estate.state.board[slot].level == 0:
				return slot
			assert(estate.manage(slot, "sell"))

	var first := produce(chain, level - 1)
	protected.append(first)
	var second := produce(chain, level - 1)
	protected.erase(first)
	if first < 0 or second < 0 or estate.move(first, second) != "merge":
		push_error("Progression merge failed")
		quit(1)
		return -1
	return second

func _initialize() -> void:
	# Advance time between orders to exercise the cap and permit a full session.
	var time := Estate.now()
	var levels: Dictionary = {}
	assert(estate.move(23, 24) == "merge" and estate.move(24, 22) == "merge")
	for number in range(120):
		simulated_time = maxi(simulated_time, time + (number + 1) * Estate.ENERGY_MAX * Estate.ENERGY_INTERVAL)
		estate.tick(simulated_time)
		var slot := number % 3
		var request := estate.order(slot)
		needed = request.required
		levels[request.level] = true
		for requirement in request.required:
			while estate.order_matches(requirement).size() < requirement.quantity:
				if produce(requirement.chain, requirement.level) < 0:
					return
		assert(estate.deliver(slot))
		while estate.restore():
			pass
	assert(estate.state.restored == Estate.ROOMS.size())
	assert(estate.state.delivered == 120 and levels.size() == 5)
	assert(estate.state.merges >= 1000 and estate.order(0).quantity == 3)
	var daily = estate.state.periods[0].duplicate()
	estate.tick(time)
	assert(estate.state.periods[0] == daily)
	print("120 orders, all five difficulty levels, three-item orders and all eight repairs passed.")
	quit()

