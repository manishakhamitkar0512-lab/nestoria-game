extends SceneTree
# Captures the real running native scene. Never used in release exports.
const Estate = preload("res://estate.gd")
const GAME = preload("res://main.tscn")
var game: Control
var output: String

func _initialize() -> void:
	call_deferred("run")

func capture(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(output.path_join(name + ".png")) != OK:
		push_error("Native screenshot failed: " + name)
		quit(1)

func run() -> void:
	output = OS.get_environment("NESTORIA_PREVIEW_DIR")
	if output.is_empty():
		push_error("Missing preview directory")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(820, 1100)
	game = GAME.instantiate()
	game.estate = Estate.new(false)
	root.add_child(game)
	await capture("01-story")
	for step in range(3):
		game.advance_scene()
	await capture("02-starting-pocket")
	game.estate.move(23, 24)
	game.estate.move(24, 22)
	game.estate.spawn(25, Estate.now())
	game.fulfill(0)
	game.order_receipts.clear()
	await capture("03-order-rewards")
	game.open_panel("Animal Sanctuary")
	var cycle: int = game.estate.festival(Estate.now(), "sanctuary").cycle
	game.select_festival(1, cycle)
	game.select_festival(2, cycle)
	await capture("04-animal-sanctuary")
	game.open_panel("Island")
	await capture("05-island-restoration")
	game.selected = 25
	game.open_panel("Merge chain")
	await capture("06-merge-chain")
	print("Captured six actual native game screens")
	quit()
