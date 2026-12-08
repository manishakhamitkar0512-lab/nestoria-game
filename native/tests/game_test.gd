extends SceneTree

const Estate = preload("res://estate.gd")
const GAME = preload("res://main.tscn")

func _initialize() -> void:
	call_deferred("run")

func tap(game, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = down
	game._input(event)

func run() -> void:
	var game = GAME.instantiate()
	game.estate = Estate.new(false)
	root.add_child(game)
	assert(game.panel == "Scene" and game.chapter == 0)
	for step in range(3):
		game.advance_scene()
	assert(game.panel == "" and game.estate.state.seen == 1)
	for board_height in [531.0, 590.0, 740.0]:
		game.board = Rect2(6, 180, 408, board_height)
		for index in range(Estate.CAPACITY):
			assert(game.cell_at(game.cell(index).get_center()) == index)
	var origin: Vector2 = game.cell(22).get_center()
	var destination: Vector2 = game.cell(23).get_center()
	tap(game, origin, true)
	var motion := InputEventScreenDrag.new()
	motion.position = destination
	game._input(motion)
	assert(game.dragging)
	tap(game, destination, false)
	assert(not game.dragging and game.estate.state.merges == 1)
	game.estate.state.coins = 1000
	game.repair()
	assert(game.panel == "Scene" and game.chapter == 1)
	for step in range(3):
		game.advance_scene()
	game.repair()
	assert(game.panel == "Scene" and game.chapter == 2)
	assert(not game.store.owned and game.store.price.is_empty())
	game.store.buy()
	assert(not game.store.owned)
	assert(game.textures.size() >= 46)
	game.queue_free()
	await process_frame
	var estate := Estate.new()
	estate.state.coins = 249
	estate.save()
	estate.state.coins = 250
	estate.save()
	assert(Estate.new().state.coins == 250)
	var broken := FileAccess.open(Estate.SAVE, FileAccess.WRITE)
	broken.store_string("{}")
	broken.close()
	assert(Estate.new().state.coins == 249)
	print("Nestoria drag input, board geometry, scenes, artwork and save recovery checks passed.")
	quit()
