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
	assert(game.opening_hint().cells == [23, 24])
	# User-facing undo returns the board to the same opening tutorial state.
	var layout_before: Array = game.estate.state.board.duplicate(true)
	assert(game.estate.move(23, game.estate.empty_near(23)) == "move")
	assert(game.estate.can_undo_move())
	game.undo_board_move()
	assert(game.estate.state.board == layout_before and not game.estate.can_undo_move())
	for board_height in [531.0, 590.0, 740.0]:
		game.board = Rect2(6, 180, 408, board_height)
		for index in range(Estate.CAPACITY):
			assert(game.cell_at(game.cell(index).get_center()) == index)
	var origin: Vector2 = game.cell(23).get_center()
	var destination: Vector2 = game.cell(24).get_center()
	tap(game, origin, true)
	var motion := InputEventScreenDrag.new()
	motion.position = destination
	game._input(motion)
	assert(game.dragging)
	tap(game, destination, false)
	assert(not game.dragging and game.estate.state.merges == 1)
	assert(game.opening_hint().cells == [24, 22])
	assert(game.estate.move(24, 22) == "merge")
	assert(game.opening_hint().cells == [25])
	assert(game.estate.spawn(25, Estate.now()))
	assert(game.opening_hint().get("serve", false))
	game.fulfill(0)
	assert(game.opening_hint().is_empty() and game.order_receipts[0].opening)
	game.selected = 25
	game.open_panel("Item")
	game.open_panel("Merge chain")
	assert(game.panel == "Merge chain")
	await process_frame
	await process_frame
	game.open_panel("")
	game.selected = -1
	game.open_panel("Special Events")
	assert(game.panel == "Special Events")
	await process_frame
	await process_frame
	var cycle: int = game.estate.festival(Estate.now()).cycle
	game.select_festival(1, cycle)
	assert(game.festival_selected == 1)
	game.select_festival(2, cycle)
	assert(game.estate.festival(Estate.now()).board[2] == 1)
	for theme in Estate.FESTIVAL_ART:
		assert(game.textures.has("festival-" + theme))
		for level in range(6):
			assert(game.textures.has("festival-%s-%d" % [theme, level]))
	for theme in Estate.FESTIVAL_ART.slice(Estate.SEASONAL_FIRST_THEME):
		assert(game.textures.has("festival-" + theme + "-generator"))
		for level in range(6):
			var sprite = game.textures["festival-%s-%d" % [theme, level]]
			assert(sprite is AtlasTexture and sprite.region.size == Vector2(200, 200))
	game.open_panel("Animal Sanctuary")
	var shelter_cycle: int = game.estate.festival(Estate.now(), "sanctuary").cycle
	assert(game.estate.state.sanctuary.score == 3)
	game.select_festival(1, shelter_cycle)
	game.select_festival(2, shelter_cycle)
	assert(game.estate.state.sanctuary.score == 4)
	game.open_panel("Frosty Challenge")
	assert(game.panel == "Frosty Challenge")
	var frost_cycle: int = game.estate.festival(Estate.now(), "frosty").cycle
	game.select_festival(1, frost_cycle)
	game.select_festival(2, frost_cycle)
	assert(game.estate.festival(Estate.now(), "frosty").score == 1)
	assert(game.estate.start_event(Estate.now()))
	game.open_panel("Five-day event board")
	var trail_cycle: int = game.estate.festival(Estate.now(), "trail_board").cycle
	game.select_festival(1, trail_cycle)
	game.select_festival(2, trail_cycle)
	assert(game.estate.event_data().counts[0] == 1)
	game.open_panel("Smiley Exchange")
	game.estate.state.smileys = 5
	game.exchange_smiley(0)
	assert(game.estate.state.smileys == 0)
	game.estate.state.snow_stars = 1000
	game.open_panel("Island")
	game.repair()
	assert(game.panel == "Island")
	game._process(1.4)
	assert(game.panel == "Scene" and game.chapter == 1)
	for step in range(3):
		game.advance_scene()
	game.open_panel("Island")
	game.repair()
	assert(game.panel == "Island")
	game._process(1.4)
	assert(game.panel == "Scene" and game.chapter == 2)
	assert(not game.store.owned and game.store.price.is_empty())
	game.store.buy()
	assert(not game.store.owned)
	var adapter = preload("res://store.gd").new()
	adapter._handle_ios_event({"type": "product_info", "result": "ok", "ids": PackedStringArray([adapter.PRODUCT]), "localized_prices": PackedStringArray(["₹99"])})
	assert(adapter.price == "₹99")
	adapter._handle_ios_event({"type": "purchase", "result": "progress", "product_id": adapter.PRODUCT})
	assert(adapter.busy and not adapter.owned)
	adapter._handle_ios_event({"type": "purchase", "result": "error", "product_id": adapter.PRODUCT})
	assert(not adapter.busy and not adapter.owned)
	adapter.restoring = true
	adapter._handle_ios_event({"type": "restore", "result": "ok", "product_id": adapter.PRODUCT})
	adapter._handle_ios_event({"type": "restore", "result": "completed"})
	assert(adapter.owned and not adapter.restoring)
	adapter.free()
	var sk2 = preload("res://store.gd").new()
	sk2._handle_storekit2_response("products", {"result": "success", "products": [{"id": sk2.PRODUCT, "displayPrice": "₹99"}]})
	assert(sk2.price == "₹99" and not sk2.can_buy(sk2.PRODUCT))
	sk2.requested_product = sk2.PRODUCT
	sk2.busy = true
	sk2._handle_storekit2_response("purchase", {"result": "pending"})
	assert(sk2.is_pending(sk2.PRODUCT) and not sk2.owned and not sk2.busy)
	sk2._handle_storekit2_response("purchase", {"result": "success", "productID": sk2.PRODUCT})
	assert(not sk2.owned)
	sk2._handle_storekit2_response("purchase", {"result": "success", "productID": sk2.PRODUCT, "transactionID": "test-transaction", "revocationDate": ""})
	assert(sk2.owned and not sk2.is_pending(sk2.PRODUCT))
	sk2._handle_storekit2_response("purchase", {"result": "success", "productID": sk2.PRODUCT, "transactionID": "test-transaction", "revocationDate": ""})
	assert(sk2.owned)
	sk2._handle_storekit2_response("purchasedProducts", {"result": "error"})
	assert(sk2.owned)
	sk2._handle_storekit2_response("purchasedProducts", {"result": "success", "productIDs": [sk2.DELUXE_PASS]})
	assert(not sk2.owned and sk2.is_owned(sk2.DELUXE_PASS))
	sk2._handle_storekit2_response("purchase", {"result": "success", "productID": sk2.DELUXE_PASS, "transactionID": "revoked", "revocationDate": "2026-12-25"})
	assert(not sk2.is_owned(sk2.DELUXE_PASS))
	sk2.requested_product = sk2.PRODUCT
	sk2.busy = true
	sk2._handle_storekit2_response("purchase", {"result": "userCancelled"})
	assert(not sk2.owned and not sk2.busy)
	sk2.free()
	var android = preload("res://store.gd").new()
	android._android_inventory({"response_code": 0, "purchases": [{"product_ids": [android.PRODUCT], "purchase_state": 2}]})
	assert(android.android_payment_pending and not android.owned)
	android._android_updated({"response_code": 0, "purchases": [{"product_ids": [android.PRODUCT], "purchase_state": 1, "is_acknowledged": true}]})
	assert(android.owned and not android.android_payment_pending)
	android._android_inventory({"response_code": 0, "purchases": []})
	assert(not android.owned and not android.android_payment_pending)
	android._android_updated({"response_code": 0, "purchases": [{"product_ids": [android.DELUXE_PASS], "purchase_state": 1, "is_acknowledged": true}]})
	assert(android.is_owned(android.DELUXE_PASS) and not android.owned)
	android.free()

	var event := Estate.new(false)
	var now := Estate.now()
	assert(event.start_event(now) and not event.start_event(now))
	assert(event.move(23, 24) == "merge" and event.event_data().counts[0] == 1)
	for i in range(9):
		event.record_event_merge(now)
	assert(event.claim_event_reward(0) and not event.claim_event_reward(0))
	assert(event.claim_event_reward(0, true) and not event.claim_event_reward(0, true))
	assert(event.state.gems == 18)
	event.record_event_merge(now + 86400)
	assert(event.event_data().counts[1] == 1 and not event.claim_event_reward(1))
	assert(event.start_event(now + 5 * 86400) and event.event_data().counts[0] == 0)
	event.state.delivered = 3
	assert(event.can_offer_ad_reward())
	assert(event.grant_ad_reward() and not event.grant_ad_reward() and event.state.gems == 20)
	for index in range(Estate.ROOMS.size()):
		assert(game.textures.has("repair_%d" % index))
	game.queue_free()
	await process_frame
	var estate := Estate.new()
	estate.state.event_energy = 12
	estate.state.smileys = 6
	var festival_state := estate.festival(Estate.now())
	estate.festival_move(1, 2, Estate.now())
	estate.save()
	var event_reopened := Estate.new()
	assert(event_reopened.state.event_energy == 11 and event_reopened.state.smileys == 6)
	assert(event_reopened.state.festival.board == festival_state.board)
	estate.state.coins = 249
	estate.save()
	estate.state.coins = 250
	estate.save()
	assert(Estate.new().state.coins == 250)
	var broken := FileAccess.open(Estate.SAVE, FileAccess.WRITE)
	var malformed := estate.state.duplicate(true)
	malformed.board[25].chain = Estate.CHAINS.size()
	broken.store_string(JSON.stringify(malformed))
	broken.close()
	var recovered := Estate.new()
	var legacy := recovered.state.duplicate(true)
	legacy.erase("guided_start")
	legacy.erase("snow_stars")
	legacy.erase("storage_slots")
	legacy.erase("event_energy")
	legacy.erase("smileys")
	legacy.erase("festival")
	var old_save := FileAccess.open(Estate.SAVE, FileAccess.WRITE)
	old_save.store_string(JSON.stringify(legacy))
	old_save.close()
	var migrated := Estate.new()
	assert(migrated.state.coins == legacy.coins and migrated.state.board == legacy.board)
	assert(not migrated.opening_order_pending() and migrated.order(0).level == 1)
	assert(migrated.state.storage_slots == 16 and migrated.state.snow_stars == 0)
	assert(migrated.state.event_energy == 0 and migrated.state.smileys == 0)
	# Return to the recovery fixture before checking backup behavior.
	var corrupted := FileAccess.open(Estate.SAVE, FileAccess.WRITE)
	corrupted.store_string(JSON.stringify(malformed))
	corrupted.close()
	recovered = Estate.new()
	assert(recovered.state.coins == 249)
	assert(recovered.spawn(25, Estate.now()))
	assert(Estate.read_save(Estate.SAVE + ".bak").coins == 249)
	var reopened := Estate.new()
	assert(reopened.state.energy == recovered.state.energy)
	assert(reopened.state.board == recovered.state.board)
	print("Nestoria drag input, board geometry, scenes, artwork and save recovery checks passed.")
	quit()


