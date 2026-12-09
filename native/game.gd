extends Control

const Store = preload("res://store.gd")
const RewardedAds = preload("res://rewarded_ads.gd")
const Estate = preload("res://estate.gd")
const INK = Color("#132e39")
const PAPER = Color("#fff1cc")
const GOLD = Color("#ffd588")
const MINT = Color("#8ae3bf")
const REPAIR_ART = [
	Rect2(134,128,33,31), Rect2(82,94,40,49), Rect2(178,93,30,37), Rect2(208,140,38,38),
	Rect2(203,105,34,35), Rect2(132,50,50,47), Rect2(173,170,41,36), Rect2(214,168,53,64)
]
const STORY_FOCUS = [
	[Vector2(.47,.46), Vector2(.67,.43), Vector2(.45,.51)],
	[Vector2(.67,.51), Vector2(.48,.64), Vector2(.47,.47)],
	[Vector2(.32,.48), Vector2(.55,.53), Vector2(.57,.62)],
]
const CUSTOMER_COUNT = 3
const TITLES = ["The Key in the Storm", "The Recipe Beneath the Floor", "A Light for Nestoria"]
const LINES = [
	["Mira: Gran left me a key and a promise. I didn't think the sea would take the rest.", "Finn: The house is still standing. Start with what the tide left behind.", "Mira: Then our first loaf is for whoever comes to help."],
	["Finn: This floorboard never sat quite right.", "Mira: Gran's recipes! She wrote every neighbor's name beside their favorite thing.", "Mira: If we can get the kitchen going, we can bring them home."],
	["Finn: Look down at the dock. Every lantern is lit.", "Mira: They followed the smell of bread. Gran knew they would.", "Mira: Leave the door open. There's room for all of them."],
]

var estate := Estate.new()
var board := Rect2()
var layout_scale := 1.0
var offset := Vector2.ZERO
var actions: Array[Dictionary] = []
var textures: Dictionary = {}
var styles: Dictionary = {}
var selected := -1
var pressed := -1
var held_at := Vector2.ZERO
var pointer := Vector2.ZERO
var dragging := false
var active_touch := -1
var panel := ""
var chapter := 0
var line := 0
var status := ""
var status_until := 0
var burst_index := -1
var burst_time := 0.0
var clock := 0.0
var scene_started := 0.0
var repair_started := -10.0
var repair_animation := -1
var pending_repair_scene := -1
var camera_focus := Vector2(.5, .5)
var second := -1
var store := Store.new()
var ads := RewardedAds.new()
var ad_reward_action := Callable()
var order_receipts: Dictionary = {}
var last_bonus_prompt := 0
var music: AudioStreamPlayer
var effect: AudioStreamPlayer

func _ready() -> void:
	get_window().mode = Window.MODE_FULLSCREEN if OS.has_feature("mobile") else Window.MODE_WINDOWED
	store.owned = estate.state.get("lantern_collection", false)
	store.ownership[Store.DELUXE_PASS] = estate.state.get("deluxe_pass", false)
	store.ownership_changed.connect(save_ownership)
	store.store_message.connect(notify_player)
	add_child(store)
	ads.reward_earned.connect(accept_ad_reward)
	ads.ad_finished.connect(finish_blueprint_ad)
	ads.status_changed.connect(notify_player)
	add_child(ads)
	for path in ["island", "island_restored", "story0", "story1", "story2"]:
		load_art(path)
	for index in range(REPAIR_ART.size()):
		load_art("repair_%d" % index)
	for index in range(CUSTOMER_COUNT):
		load_art("customer_%d" % index)
	for row in range(6):
		for column in range(7):
			load_art("sprite_%d_%d" % [row, column])
	music = AudioStreamPlayer.new()
	effect = AudioStreamPlayer.new()
	add_child(music)
	add_child(effect)
	music.volume_db = -12
	if DisplayServer.get_name() == "headless":
		music.volume_db = -80
	effect.volume_db = -7
	if ResourceLoader.exists("res://audio/island.wav"):
		music.stream = load("res://audio/island.wav")
		music.finished.connect(_resume_music)
	_resume_music()
	if estate.state.seen == 0:
		show_scene(0)

func load_art(name: String) -> void:
	var extension := "png" if name.begins_with("sprite_") or name.begins_with("repair_") or name.begins_with("customer_") else "jpg"
	var path := "res://art/%s.%s" % [name, extension]
	if ResourceLoader.exists(path):
		textures[name] = load(path)

func _resume_music() -> void:
	if DisplayServer.get_name() != "headless" and estate.state.sound and music.stream != null:
		music.play()

func play_sound(name: String) -> void:
	var path := "res://audio/%s.wav" % name
	if DisplayServer.get_name() != "headless" and estate.state.sound and ResourceLoader.exists(path):
		effect.stream = load(path)
		effect.play()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		active_touch = -1
		cancel_pointer()
		estate.save()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		store.refresh_after_resume()

func _process(delta: float) -> void:
	clock += delta
	for slot in order_receipts.keys():
		if clock >= order_receipts[slot].until:
			order_receipts.erase(slot)
	if pending_repair_scene >= 0 and clock - repair_started >= 1.35:
		var chapter_to_show := pending_repair_scene
		pending_repair_scene = -1
		if panel == "Island":
			show_scene(chapter_to_show)
	var time := Estate.now()
	if time != second:
		second = time
		estate.tick(time)
	if burst_time > 0:
		burst_time -= delta
	queue_redraw()

func style(rect: Rect2, color: Color, edge: Color, radius: int = 12, shadow: int = 3) -> void:
	var key := Vector4i(color.to_rgba32(), edge.to_rgba32(), radius, shadow)
	if not styles.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = color
		box.border_color = edge
		box.set_border_width_all(1)
		box.set_corner_radius_all(radius)
		box.shadow_color = Color(0.02, 0.06, 0.07, 0.35)
		box.shadow_size = shadow
		box.shadow_offset = Vector2(0, 2)
		styles[key] = box
	draw_style_box(styles[key], rect)

func caption(value: String, at: Vector2, pixels: int = 16, color: Color = PAPER, width: float = -1, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(ThemeDB.fallback_font, at, value, align, width, pixels, color)

func picture(name: String, rect: Rect2, color := Color.WHITE) -> void:
	var texture = textures.get(name)
	if texture != null:
		draw_texture_rect(texture, rect, false, color)

func cover(name: String, rect: Rect2, tint := Color.WHITE, focus := Vector2(.5, .5), zoom := 1.0) -> void:
	var texture = textures.get(name)
	if texture == null:
		return
	var source: Vector2 = texture.get_size()
	var scale_factor := maxf(rect.size.x / source.x, rect.size.y / source.y)
	var visible := rect.size / (scale_factor * zoom)
	var origin := (source * focus - visible / 2).clamp(Vector2.ZERO, source - visible)
	draw_texture_rect_region(texture, rect, Rect2(origin, visible), tint)

func button(label: String, rect: Rect2, action: Callable, active := true, accent := false) -> void:
	var background := Color("#247868") if accent else Color("#285362")
	style(rect, background if active else Color("#293d46"), Color("#63b8ac") if active else Color("#52626a"), 10)
	caption(label, rect.position + Vector2(0, rect.size.y / 2 + 5), 14, PAPER if active else Color("#abb9bb"), rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if active:
		actions.append({"rect": rect, "call": action})

func cell(index: int) -> Rect2:
	var dimensions := board.size / Vector2(Estate.COLS, Estate.ROWS)
	return Rect2(board.position + Vector2(index % Estate.COLS, index / Estate.COLS) * dimensions, dimensions).grow(-1)

func cell_at(point: Vector2) -> int:
	if not board.has_point(point):
		return -1
	var scaled := (point - board.position) / board.size
	return floori(scaled.y * Estate.ROWS) * Estate.COLS + floori(scaled.x * Estate.COLS)

func asset(piece: Dictionary) -> String:
	if piece.lock == 1:
		return "sprite_5_0"
	var column := 6 if piece.kind == "generator" else int(piece.level)
	return "sprite_%d_%d" % [int(piece.chain), column]

func piece_art(piece: Dictionary, rect: Rect2, scale_factor := 1.0) -> void:
	var side := minf(rect.size.x, rect.size.y) * scale_factor
	var square := Rect2(rect.get_center() - Vector2.ONE * side / 2, Vector2.ONE * side)
	picture(asset(piece), square)
	if piece.lock == 1:
		var glimpse := square.grow(-side * .26)
		picture("sprite_%d_%d" % [piece.chain, piece.level], glimpse, Color(.76, .9, 1.0, .9))
	elif piece.lock == 2:
		picture("sprite_5_1", Rect2(rect.get_center(), Vector2.ONE * side * .45))
	if piece.kind == "generator" and piece.level > 0:
		caption("+%d" % piece.level, rect.end - Vector2(18, 5), 10, GOLD)
	if piece.kind == "bubble":
		draw_circle(rect.get_center(), side * .46, Color(.52, .84, 1.0, .22), true, -1, true)
		draw_arc(rect.get_center(), side * .46, 0, TAU, 40, Color("#b9eaff"), 2.0, true)
		draw_arc(rect.get_center(), side * .38, 3.65, 4.7, 16, Color(.93, .98, 1, .8), 2.0, true)

func _draw() -> void:
	actions.clear()
	var usable := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var pixels := DisplayServer.window_get_size()
		if safe.has_area() and pixels.x > 0 and pixels.y > 0:
			var ratio := size / Vector2(pixels)
			usable = Rect2(Vector2(safe.position) * ratio, Vector2(safe.size) * ratio).intersection(usable)
	layout_scale = minf(usable.size.x / 420, usable.size.y / 820)
	offset = usable.position + Vector2((usable.size.x - 420 * layout_scale) / 2, 0)
	var height := usable.size.y / layout_scale
	cover("island", Rect2(Vector2.ZERO, size), Color(.15, .24, .28))
	draw_set_transform(offset, 0, Vector2.ONE * layout_scale)
	draw_rect(Rect2(0, 0, 420, height), INK)
	cover("island", Rect2(0, 0, 420, height), Color(.55, .65, .69))
	draw_header()
	draw_board(height)
	draw_footer(height)
	if panel != "":
		draw_overlay(height)

func draw_header() -> void:
	style(Rect2(8, 8, 404, 44), INK, Color("#527b80"))
	caption("NESTORIA", Vector2(19, 36), 20, GOLD)
	var amounts := [estate.state.energy, estate.state.snow_stars, estate.state.coins, estate.state.gems]
	for index in range(amounts.size()):
		var x := float(142 + index * 68)
		if index == 1:
			draw_snow_star(Vector2(x + 10, 29))
		else:
			picture("sprite_5_%d" % [[4, 0, 2, 3][index]], Rect2(x, 19, 20, 20))
		caption(str(int(amounts[index])), Vector2(x + 22, 35), 13)
	for slot in range(3):
		var receipt: Dictionary = order_receipts.get(slot, {})
		var completed := not receipt.is_empty()
		var request: Dictionary = receipt.request if completed else estate.order(slot)
		var wanted := 0
		var have := 0
		for requirement in request.required:
			wanted += int(requirement.quantity)
			have += int(requirement.quantity) if completed else mini(int(requirement.quantity), estate.order_matches(requirement).size())
		var order_id: int = receipt.id if completed else int(estate.state.order_ids[slot])
		var rect := Rect2(8 + 136 * slot, 60, 132, 70)
		style(rect, Color("#203f4b"), Color("#8ae3bf") if completed else Color("#5b8385"))
		picture("customer_%d" % (order_id % CUSTOMER_COUNT), Rect2(rect.position + Vector2(5, 8), Vector2(54, 54)))
		if request.required.size() == 1:
			piece_art(Estate.item(request.chain, request.level), Rect2(rect.position + Vector2(68, 2), Vector2(38, 38)))
		else:
			for index in range(request.required.size()):
				var requirement: Dictionary = request.required[index]
				var origin := rect.position + Vector2(61 + 30 * index, 1)
				piece_art(Estate.item(requirement.chain, requirement.level), Rect2(origin, Vector2(30, 30)))
				caption(str(requirement.quantity), origin + Vector2(22, 36), 10, PAPER)
		var order_button := Rect2(rect.position + Vector2(64, 40), Vector2(63, 25))
		if completed:
			style(order_button, Color("#1c6551"), MINT, 10, 0)
			draw_order_check(order_button.get_center(), true)
		elif have >= wanted:
			button("+%d" % request.stars, order_button, fulfill.bind(slot), true, true)
			draw_snow_star(order_button.position + Vector2(10, 12), 6.0)
			var check_at := rect.position + Vector2(114, 19) if request.required.size() == 1 else order_button.end - Vector2(10, 12)
			draw_order_check(check_at, true)
		else:
			button("%d/%d" % [have, wanted], order_button, fulfill.bind(slot), false)
	var daily: Dictionary = estate.state.periods[0]
	button("Daily challenge   %d / %d" % [mini(daily.count, Estate.GOALS[0]), Estate.GOALS[0]],
		Rect2(8, 138, 404, 33), open_panel.bind("Daily challenge"), true, daily.count >= Estate.GOALS[0] and not daily.claimed)

func draw_snow_star(center: Vector2, radius := 10.0) -> void:
	var outline := PackedVector2Array()
	for point in range(10):
		var length := radius if point % 2 == 0 else radius * .47
		outline.append(center + Vector2.from_angle(-PI / 2 + point * TAU / 10) * length)
	draw_colored_polygon(outline, Color("#bce9ff"))
	outline.append(outline[0])
	draw_polyline(outline, Color("#eafaff"), 1.4, true)

func draw_order_check(center: Vector2, filled: bool) -> void:
	if filled:
		draw_circle(center, 9.0, MINT, true, -1, true)
	draw_polyline(PackedVector2Array([center + Vector2(-4,0), center + Vector2(-1,3), center + Vector2(5,-4)]), Color("#134738"), 2, true)

func draw_board(height: float) -> void:
	board = Rect2(6, 180, 408, height - 289)
	style(board.grow(3), Color("#263c46"), Color("#a88361"), 12, 6)
	for index in range(Estate.CAPACITY):
		var rect := cell(index)
		var color := Color("#42666d") if (index % Estate.COLS + index / Estate.COLS) % 2 == 0 else Color("#385861")
		if index == selected or (dragging and index == cell_at(pointer)):
			color = Color("#537e80")
		style(rect, color, Color("#78978f") if color.r > .3 else Color("#466b73"), 8, 0)
		var piece = estate.state.board[index]
		if piece != null and (not dragging or index != pressed):
			var pulse := 1.0 + maxf(0, burst_time) * .17 if index == burst_index else 1.0
			piece_art(piece, rect, pulse)
	if burst_time > 0 and burst_index >= 0:
		var center := cell(burst_index).get_center()
		for spark in range(9):
			var direction := Vector2.from_angle(spark * TAU / 9 + clock * 2)
			var point := center + direction * (48 - burst_time * 44)
			draw_circle(point, burst_time * 4, Color(1, .84, .43, burst_time))
	if dragging and pressed >= 0:
		piece_art(estate.state.board[pressed], Rect2(pointer - Vector2(32, 32), Vector2(64, 64)))

func draw_footer(height: float) -> void:
	var top := height - 101
	style(Rect2(8, top, 404, 48), INK, Color("#527b80"))
	var detail := status if Time.get_ticks_msec() < status_until else ""
	if detail.is_empty():
		if selected >= 0 and estate.state.board[selected] != null:
			var piece: Dictionary = estate.state.board[selected]
			detail = Estate.GENERATORS[piece.chain] if piece.kind == "generator" else Estate.CHAINS[piece.chain][piece.level]
			if piece.kind == "bubble":
				detail = "Tap the bubble to open its bonus."
			if piece.lock == 1:
				detail = "Merge onto matching frost or merge beside it."
			elif piece.lock == 2:
				detail += " · Drag a matching item onto the cobweb."
		elif estate.state.tutorial == 0:
			detail = "Drag one flour bag onto the other to merge."
		elif estate.state.tutorial == 1:
			detail = "Tap the bakery oven for supplies. Fill an order above."
		else:
			detail = "Tap a generator for supplies. Drag matching items together."
	caption(detail, Vector2(12, top + 29), 12, PAPER, 396, HORIZONTAL_ALIGNMENT_CENTER)
	var labels := ["Menu", "Island", "Storage"]
	for index in range(labels.size()):
		button(labels[index], Rect2(8 + 102 * index, top + 56, 98, 37),
			open_panel.bind(labels[index]))
	var info_area := Rect2(314, top + 56, 98, 37)
	var can_inspect: bool = selected >= 0 and estate.state.board[selected] != null
	button("", info_area, open_panel.bind("Item"), can_inspect)
	var icon_center := info_area.get_center()
	var icon_ink := PAPER if can_inspect else Color("#abb9bb")
	draw_arc(icon_center, 11, 0, TAU, 32, icon_ink, 1.5, true)
	caption("i", icon_center + Vector2(-11, 5), 16, icon_ink, 22, HORIZONTAL_ALIGNMENT_CENTER)

func draw_overlay(height: float) -> void:
	actions.clear()
	draw_rect(Rect2(0, 0, 420, height), Color(0.02, .07, .1, .82))
	if panel == "Scene":
		draw_scene(height)
		return
	var top := maxf(38, (height - 650) / 2)
	style(Rect2(14, top, 392, 645), Color("#163641"), Color("#b49166"), 21, 8)
	caption("Item info" if panel == "Item" else panel, Vector2(34, top + 42), 21 if panel.length() >= 20 else 26, GOLD)
	button("Close", Rect2(311, top + 15, 77, 36), open_panel.bind(""))
	var y := top + 68
	match panel:
		"Menu":
			draw_main_menu(y)
		"5-Day Merge Challenge", "Deluxe Pass":
			draw_merge_event(y, panel == "Deluxe Pass")
		"Bonus reward":
			draw_ad_reward(y)
		"Story":
			for index in range(TITLES.size()):
				button("%d. %s" % [index + 1, TITLES[index]], Rect2(34, y, 352, 53),
					show_scene.bind(index), index <= estate.state.restored)
				y += 63
			caption("Restore the cottage to unlock new scenes.", Vector2(34, y + 18), 14)
		"Daily challenge", "Weekly challenge", "Monthly challenge":
			var index := ["Daily challenge", "Weekly challenge", "Monthly challenge"].find(panel)
			var progress: Dictionary = estate.state.periods[index]
			caption("Merge items   %d / %d" % [progress.count, Estate.GOALS[index]], Vector2(34, y + 28), 18)
			button("Claim %d gems" % Estate.PERIOD_REWARDS[index] if not progress.claimed else "Claimed",
				Rect2(34, y + 58, 352, 46), reward_period.bind(index), not progress.claimed and progress.count >= Estate.GOALS[index], true)
		"Daily reward":
			caption("Current login streak   %d / 7" % estate.state.streak, Vector2(34, y + 28), 18)
			var claimed := int(estate.state.login_day) >= int(Estate.now() / 86400)
			button("Claim today's coins and gems" if not claimed else "Claimed today", Rect2(34, y + 58, 352, 46), login_reward, not claimed, true)
		"Achievements":
			var index := int(estate.state.achievements)
			caption("Merge milestones   %d / %d claimed" % [index, Estate.ACHIEVEMENTS.size()], Vector2(34, y + 28), 18)
			if index < Estate.ACHIEVEMENTS.size():
				caption("%d / %d merges" % [estate.state.merges, Estate.ACHIEVEMENTS[index]], Vector2(34, y + 62), 16)
				button("Claim %d gems" % (5 * (index + 1)), Rect2(34, y + 90, 352, 46), achievement_reward, estate.state.merges >= Estate.ACHIEVEMENTS[index], true)
		"Island":
			draw_island(y)
		"Storage":
			caption("%d / %d spaces · Tap an item to return it" % [estate.state.storage.size(), estate.state.storage_slots], Vector2(34, y + 22), 14)
			for index in range(estate.state.storage.size()):
				var rect := Rect2(33 + index % 4 * 89, y + 39 + index / 4 * 87, 82, 80)
				button("", rect, retrieve.bind(index), estate.empty_near(31) != -1)
				piece_art(estate.state.storage[index], rect)
			if estate.state.storage_slots < Estate.STORAGE_MAX:
				var cost: int = estate.storage_upgrade_cost()
				button("Add 2 slots · %d coins" % cost, Rect2(34, y + 419, 352, 48), expand_storage, estate.state.coins >= cost, true)
		"Bonus bubble":
			draw_bubble(y)
		"Item":
			draw_item(y)
		"Discard item":
			caption("Remove this item permanently?", Vector2(34, y + 30), 17)
			button("Discard", Rect2(34, y + 48, 165, 46), manage.bind("discard"))
			button("Keep", Rect2(218, y + 48, 167, 46), open_panel.bind("Item"), true, true)
		"Energy":
			caption("Energy   %d / %d" % [estate.state.energy, Estate.ENERGY_MAX], Vector2(34, y + 30), 18)
			var elapsed := maxi(0, Estate.now() - int(estate.state.energy_clock))
			var next := maxi(0, Estate.ENERGY_INTERVAL - elapsed)
			var info := "Energy full" if estate.state.energy == Estate.ENERGY_MAX else "Next energy in %d:%02d" % [next / 60, next % 60]
			caption(info, Vector2(34, y + 58), 15)
			button("Refill for 10 gems", Rect2(34, y + 82, 352, 46), energy_reward, estate.state.gems >= 10 and estate.state.energy < Estate.ENERGY_MAX, true)
		"Shop":
			picture("sprite_5_5", Rect2(144, y, 132, 132))
			caption("Lantern Collection", Vector2(34, y + 162), 20)
			caption("Adds golden lanterns around your island.", Vector2(34, y + 193), 14)
			draw_purchase(Store.PRODUCT, Rect2(34, y + 213, 352, 48))
			button("View Deluxe Pass", Rect2(34, y + 271, 352, 48), open_panel.bind("Deluxe Pass"))
			button("Restore purchases", Rect2(34, y + 329, 352, 48), store.restore, store.platform_store != null and not store.restoring)
			if Time.get_ticks_msec() < status_until:
				caption(status, Vector2(34, y + 410), 13)
		"Settings":
			button("Sound on" if estate.state.sound else "Sound off", Rect2(34, y, 352, 46), toggle_sound)

func draw_main_menu(y: float) -> void:
	menu_feature("Story", "story0", "Story", Rect2(34, y, 172, 155), Vector2(.46, .43))
	menu_feature("5-Day Merge", "island", "5-Day Merge Challenge", Rect2(214, y, 172, 155), Vector2(.50, .43))
	var tiles := [
		["Weekly", "sprite_2_1", "Weekly challenge"],
		["Monthly", "sprite_2_5", "Monthly challenge"],
		["Deluxe Pass", "sprite_5_3", "Deluxe Pass"],
		["Shop", "sprite_5_5", "Shop"],
		["Daily Reward", "sprite_5_2", "Daily reward"],
		["Achievements", "sprite_0_5", "Achievements"],
		["Energy", "sprite_5_4", "Energy"],
		["Bonus Reward", "sprite_5_6", "Bonus reward"],
		["Settings", "", "Settings"],
	]
	for index in range(tiles.size()):
		var tile: Array = tiles[index]
		var rect := Rect2(34 + (index % 3) * 120, y + 166 + (index / 3) * 112, 112, 104)
		var deluxe: bool = tile[2] == "Deluxe Pass"
		style(rect, Color("#304b4c") if deluxe else Color("#234753"), Color("#deb477") if deluxe else Color("#5d858a"), 13, 3)
		var center := rect.position + Vector2(56, 37)
		draw_circle(center, 28, Color("#345964"), true, -1, true)
		if tile[1].is_empty():
			draw_settings_gear(center)
		else:
			picture(tile[1], Rect2(center - Vector2(31, 31), Vector2(62, 62)))
		caption(tile[0], rect.position + Vector2(3, 88), 13, GOLD if deluxe else PAPER, 106, HORIZONTAL_ALIGNMENT_CENTER)
		actions.append({"rect": rect, "call": open_panel.bind(tile[2])})

func menu_feature(label: String, art: String, destination: String, rect: Rect2, focus: Vector2) -> void:
	style(rect, INK, Color("#b49166"), 13, 4)
	cover(art, Rect2(rect.position + Vector2(7, 7), Vector2(rect.size.x - 14, 105)), Color.WHITE, focus)
	caption(label, rect.position + Vector2(6, 137), 16, GOLD, rect.size.x - 12, HORIZONTAL_ALIGNMENT_CENTER)
	actions.append({"rect": rect, "call": open_panel.bind(destination)})

func draw_settings_gear(center: Vector2) -> void:
	for index in range(8):
		var angle := TAU * index / 8
		var direction := Vector2.from_angle(angle)
		draw_line(center + direction * 13, center + direction * 21, GOLD, 7, true)
	draw_circle(center, 16, GOLD, true, -1, true)
	draw_circle(center, 7, Color("#345964"), true, -1, true)

func draw_purchase(product: String, rect: Rect2) -> void:
	var label := "Buy · %s" % store.price_for(product)
	if store.price_for(product).is_empty():
		label = "Available in the mobile store" if OS.has_feature("web") else "Store price unavailable"
	if store.is_pending(product):
		label = "Payment pending"
	if store.is_owned(product):
		label = "Owned"
	button(label, rect, store.buy.bind(product), store.can_buy(product), true)

func draw_merge_event(y: float, deluxe: bool) -> void:
	var event := estate.event_data()
	var day := estate.event_day(Estate.now())
	var owned: bool = store.is_owned(Store.DELUXE_PASS)
	var reward: int = Estate.DELUXE_GEMS if deluxe else Estate.EVENT_GEMS
	caption("10 merges a day for five days", Vector2(34, y + 18), 17)
	caption("%d gems per completed day" % reward if not deluxe else "%d extra gems per completed day" % reward, Vector2(34, y + 42), 14)
	if deluxe:
		draw_purchase(Store.DELUXE_PASS, Rect2(34, y + 55, 352, 41))
	elif day < 0 or day >= Estate.EVENT_DAYS:
		button("Start five-day challenge" if day < 0 else "Start next challenge", Rect2(34, y + 55, 352, 41), start_merge_event, true, true)
	else:
		caption("Day %d of %d" % [day + 1, Estate.EVENT_DAYS], Vector2(34, y + 83), 16, GOLD)
	for index in range(Estate.EVENT_DAYS):
		var row_y := y + 112 + index * 63
		var complete: bool = event.counts[index] >= Estate.EVENT_GOAL
		var claimed: bool = (int(event["deluxe_claimed" if deluxe else "claimed"]) & (1 << index)) != 0
		style(Rect2(34, row_y, 352, 55), Color("#203f4b"), Color("#5b8385"), 10, 0)
		caption("Day %d   ·   %d/%d merges" % [index + 1, event.counts[index], Estate.EVENT_GOAL], Vector2(45, row_y + 33), 15)
		var label := "Claim" if complete else "Upcoming"
		if index == day and not complete:
			label = "In progress"
		elif day > index and not complete:
			label = "Ended"
		if claimed:
			label = "Claimed"
		button(label, Rect2(270, row_y + 9, 103, 37), claim_merge_event.bind(index, deluxe), complete and not claimed and (not deluxe or owned), true)
	var link := "5-Day Merge Challenge" if deluxe else "Deluxe Pass"
	button(link, Rect2(34, y + 434, 352, 43), open_panel.bind(link))
	if deluxe:
		button("Restore purchases", Rect2(34, y + 488, 352, 43), store.restore, store.platform_store != null and not store.restoring)

func draw_ad_reward(y: float) -> void:
	picture("sprite_5_3", Rect2(154, y + 24, 112, 112))
	caption("Earn %d gems" % Estate.AD_GEMS, Vector2(34, y + 172), 24, GOLD)
	var eligible: bool = estate.can_offer_ad_reward()
	var detail := "Complete %d more orders to unlock." % maxi(0, estate.next_ad_reward_order() - int(estate.state.delivered))
	if eligible:
		detail = "Watch a rewarded ad to claim your gems."
	caption(detail, Vector2(34, y + 207), 15)
	var label := "Watch ad"
	if eligible and not ads.is_available():
		label = "Ads unavailable in preview" if OS.has_feature("web") else "Ad unavailable"
	button(label, Rect2(34, y + 234, 352, 48), ads.watch, eligible and ads.is_available(), true)
	button("Back to game", Rect2(34, y + 294, 352, 48), open_panel.bind(""))
	if Time.get_ticks_msec() < status_until and eligible and not ads.is_available():
		caption(status, Vector2(34, y + 372), 13, PAPER, 350)

func draw_island(y: float) -> void:
	var map := Rect2(30, y, 360, 420)
	var scale_factor := map.size / Vector2(280, 327)
	var phase := int(estate.state.restored)
	picture("island", map)
	for index in range(phase):
		var area: Rect2 = REPAIR_ART[index]
		var opacity := smoothstep(0.0, 1.3, clock - repair_started) if index == repair_animation else 1.0
		picture("repair_%d" % index, Rect2(map.position + area.position * scale_factor, area.size * scale_factor), Color(1, 1, 1, opacity))
	if phase == Estate.ROOMS.size():
		var finish := smoothstep(1.2, 2.5, clock - repair_started) if repair_animation == phase - 1 else 1.0
		picture("island_restored", map, Color(1, 1, 1, finish))
	for index in range(16):
		var drift := fposmod(clock * (5.0 + index % 3) + index * 29.0, 330.0)
		var shimmer := maxf(0.0, sin(clock * 1.7 + index * 2.3)) * .45
		var point := map.position + Vector2(13 + drift, 352 + index % 4 * 12)
		draw_line(point, point + Vector2(4 + index % 3, 0), Color(.70, .95, .94, shimmer), 1.0, true)
	if repair_animation >= 0 and clock - repair_started < 1.3:
		var area: Rect2 = REPAIR_ART[repair_animation]
		var center := map.position + area.get_center() * scale_factor
		var elapsed := clock - repair_started
		for index in range(9):
			var direction := Vector2.from_angle(index * TAU / 9)
			draw_circle(center + direction * elapsed * 31, (1.3 - elapsed) * 2.6, Color(1, .84, .43, 1.0 - elapsed / 1.3))
	if store.owned:
		for spot in [Vector2(132,184), Vector2(80,159), Vector2(206,171), Vector2(231,209)]:
			var light := .85 + sin(clock * 2 + spot.x) * .15
			picture("sprite_5_5", Rect2(map.position + spot * scale_factor, Vector2(20, 20)), Color(1, 1, 1, light))
	caption("Restored   %d / %d" % [phase, Estate.ROOMS.size()], Vector2(34, y + 449), 17)
	if phase < Estate.ROOMS.size():
		button("Restore %s · %d Snow Stars" % [Estate.ROOMS[phase], Estate.COSTS[phase]],
			Rect2(34, y + 469, 352, 48), repair, estate.state.snow_stars >= Estate.COSTS[phase] and pending_repair_scene < 0, true)

func draw_bubble(y: float) -> void:
	if selected < 0 or estate.state.board[selected] == null:
		caption("This bubble has expired.", Vector2(34, y + 34), 17)
		return
	var piece: Dictionary = estate.state.board[selected]
	if piece.kind != "bubble":
		return
	piece_art(piece, Rect2(147, y, 126, 126))
	caption(Estate.CHAINS[piece.chain][piece.level], Vector2(34, y + 152), 20)
	var remaining := maxi(0, int(piece.expires) - Estate.now())
	caption("%ds remaining" % remaining, Vector2(34, y + 183), 16)
	var cost: int = estate.bubble_cost(piece)
	button("Open bubble · %d coins" % cost, Rect2(34, y + 207, 352, 48), claim_bubble.bind(selected, false), remaining > 0 and estate.state.coins >= cost, true)
	if ads.is_available():
		button("Watch ad to open", Rect2(34, y + 264, 352, 48), watch_bubble_ad.bind(selected), remaining > 0)

func claim_bubble(index: int, rewarded: bool) -> void:
	if estate.claim_bubble(index, Estate.now(), rewarded):
		play_sound("reward")
		open_panel("")

func expand_storage() -> void:
	if estate.expand_storage():
		play_sound("reward")

func boost_generator() -> void:
	recharge_generator(selected, false)

func recharge_generator(index: int, rewarded: bool) -> void:
	if estate.boost_generator(index, Estate.now(), rewarded):
		play_sound("reward")

func watch_bubble_ad(index: int) -> void:
	if ads.is_available() and estate.hold_bubble_for_ad(index, Estate.now()):
		ad_reward_action = claim_bubble.bind(index, true)
		ads.watch()

func watch_recharge_ad(index: int) -> void:
	if ads.is_available():
		ad_reward_action = recharge_generator.bind(index, true)
		ads.watch()

func finish_blueprint_ad() -> void:
	ad_reward_action = Callable()
	if estate.held_bubble >= 0:
		estate.release_held_bubble()

func draw_item(y: float) -> void:
	if selected < 0 or estate.state.board[selected] == null:
		return
	var piece: Dictionary = estate.state.board[selected]
	piece_art(piece, Rect2(151, y, 118, 118))
	var name: String = Estate.GENERATORS[piece.chain] if piece.kind == "generator" else Estate.CHAINS[piece.chain][piece.level]
	caption(name, Vector2(34, y + 148), 20)
	if piece.kind == "bubble":
		draw_bubble(y)
		return
	if piece.kind == "generator":
		var time := Estate.now()
		var waiting: int = estate.generator_wait(piece, time)
		caption("Tier %d  ·  1 energy per use" % (piece.level + 1), Vector2(34, y + 179), 15)
		var outputs: Array = Estate.CHAINS[piece.chain].slice(0, int(piece.level) + 1)
		var supplies := TextParagraph.new()
		supplies.width = 352
		supplies.add_string("Produces %s" % ", ".join(outputs), ThemeDB.fallback_font, 14)
		supplies.draw(get_canvas_item(), Vector2(34, y + 199), PAPER)
		var charge := "%d/%d taps ready" % [estate.generator_charges(piece, time), Estate.GENERATOR_TAPS]
		if waiting > 0:
			charge = "Recharging · %d:%02d" % [waiting / 60, waiting % 60]
		caption(charge, Vector2(34, y + 261), 15)
		if waiting > 0:
			button("Recharge now · %d gems" % Estate.GENERATOR_BOOST_GEMS, Rect2(34, y + 278, 352, 46), boost_generator, estate.state.gems >= Estate.GENERATOR_BOOST_GEMS, true)
			if ads.is_available():
				button("Watch ad to recharge", Rect2(34, y + 389, 352, 46), watch_recharge_ad.bind(selected))
		if piece.level < 2:
			var cost := 160 * (int(piece.level) + 1)
			button("Upgrade for %d coins" % cost, Rect2(34, y + 336, 352, 46), manage.bind("upgrade"), estate.state.coins >= cost, true)
		return
	caption("Level %d" % (int(piece.level) + 1), Vector2(34, y + 179), 15)
	piece_art({"kind": "generator", "chain": piece.chain, "level": 0, "lock": 0}, Rect2(34, y + 190, 46, 46))
	caption("Source generator", Vector2(88, y + 208), 12, GOLD)
	caption(Estate.GENERATORS[piece.chain], Vector2(88, y + 230), 17)
	if piece.level > 0:
		caption("Merge two %s to make this item." % Estate.CHAINS[piece.chain][piece.level - 1], Vector2(34, y + 259), 13)
	else:
		caption("Tap the generator to get this item.", Vector2(34, y + 259), 13)
	if piece.lock != 0:
		var lock_help := "Merge beside the snow to uncover this tile."
		if piece.lock == 2:
			lock_help = "Drag a matching item onto the cobweb."
		caption(lock_help, Vector2(34, y + 290), 14)
		return
	button("Store", Rect2(34, y + 280, 352, 46), manage.bind("store"), estate.state.storage.size() < estate.state.storage_slots, true)
	button("Sell for %d coins" % (2 * (1 << int(piece.level))), Rect2(34, y + 335, 352, 46), manage.bind("sell"))
	button("Discard", Rect2(34, y + 390, 352, 46), open_panel.bind("Discard item"))

func draw_scene(height: float) -> void:
	var target := Rect2(0, 0, 420, height * .65)
	var elapsed := clock - scene_started
	var focus: Vector2 = camera_focus.lerp(STORY_FOCUS[chapter][line], smoothstep(0, .75, elapsed))
	var zoom := 1.0 + minf(elapsed * .017, .095)
	cover("story%d" % chapter, target, Color.WHITE, focus, zoom)
	var y := height * .59
	style(Rect2(14, y, 392, height - y - 18), INK, Color("#c49963"), 19)
	caption(TITLES[chapter], Vector2(30, y + 43), 21, GOLD)
	var paragraph := TextParagraph.new()
	paragraph.width = 348
	paragraph.add_string(LINES[chapter][line], ThemeDB.fallback_font, 17)
	paragraph.draw(get_canvas_item(), Vector2(35, y + 65), PAPER)
	button("Continue" if line < LINES[chapter].size() - 1 else "Back to the board", Rect2(34, height - 84, 352, 48), advance_scene, true, true)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and active_touch == -1:
			active_touch = event.index
			start_pointer(event.position)
		elif not event.pressed and event.index == active_touch:
			active_touch = -1
			if event.canceled:
				cancel_pointer()
			else:
				pointer = (event.position - offset) / layout_scale
				release()
	elif event is InputEventScreenDrag and event.index == active_touch:
		move_pointer(event.position)
	elif event is InputEventMouseMotion and active_touch == -1:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT == 0 and pressed >= 0:
			cancel_pointer()
		move_pointer(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and active_touch == -1:
		if event.pressed:
			start_pointer(event.position)
		else:
			pointer = (event.position - offset) / layout_scale
			release()

func start_pointer(position_on_screen: Vector2) -> void:
	pointer = (position_on_screen - offset) / layout_scale
	held_at = pointer
	pressed = cell_at(pointer) if panel == "" else -1
	dragging = false

func move_pointer(position_on_screen: Vector2) -> void:
	pointer = (position_on_screen - offset) / layout_scale
	if pressed >= 0 and pointer.distance_to(held_at) > 7:
		var piece = estate.state.board[pressed]
		dragging = piece != null and piece.lock == 0 and piece.kind != "bubble"

func cancel_pointer() -> void:
	pressed = -1
	dragging = false

func release() -> void:
	var source := pressed
	pressed = -1
	if dragging:
		dragging = false
		var target := cell_at(pointer)
		var action := estate.move(source, target)
		if action != "":
			selected = target
			if action == "merge":
				celebrate(target)
		return
	if pointer.distance_to(held_at) > 12:
		return
	for entry in actions:
		if entry.rect.has_point(pointer):
			entry.call.call()
			return
	if source >= 0 and source == cell_at(pointer) and panel == "":
		selected = source
		var piece = estate.state.board[source]
		if piece != null and piece.kind == "bubble":
			open_panel("Bonus bubble")
		elif piece != null and piece.kind == "generator":
			if estate.generator_wait(piece, Estate.now()) > 0:
				open_panel("Item")
			elif estate.spawn(source, Estate.now()):
				play_sound("tap")
			else:
				notify_player("Make space on the board or wait for energy.")

func open_panel(name: String) -> void:
	panel = name

func show_scene(index: int) -> void:
	chapter = index
	line = 0
	var focus: Vector2 = STORY_FOCUS[index][0]
	camera_focus = focus.lerp(Vector2(.5, .5), .25)
	scene_started = clock
	panel = "Scene"

func advance_scene() -> void:
	camera_focus = STORY_FOCUS[chapter][line]
	scene_started = clock
	line += 1
	if line >= LINES[chapter].size():
		estate.state.seen = maxi(estate.state.seen, chapter + 1)
		estate.save()
		open_panel("")

func repair() -> void:
	if pending_repair_scene < 0 and estate.restore():
		repair_animation = int(estate.state.restored) - 1
		repair_started = clock
		play_sound("reward")
		var progress := int(estate.state.restored)
		if progress < TITLES.size() and estate.state.seen <= progress:
			pending_repair_scene = progress

func manage(action: String) -> void:
	if estate.manage(selected, action):
		play_sound("tap")
		if action != "upgrade":
			selected = -1
			open_panel("")

func retrieve(index: int) -> void:
	if estate.withdraw(index):
		play_sound("tap")

func fulfill(slot: int) -> void:
	if order_receipts.has(slot):
		return
	var request: Dictionary = estate.order(slot)
	var id: int = estate.state.order_ids[slot]
	if estate.deliver(slot):
		order_receipts[slot] = {"request": request, "id": id, "until": clock + 1.45}
		play_sound("reward")
		notify_player("+%d Snow Stars  ·  +%d coins" % [request.stars, request.coins])
		var milestone: int = estate.next_ad_reward_order()
		if estate.can_offer_ad_reward() and ads.is_available() and last_bonus_prompt != milestone:
			last_bonus_prompt = milestone
			prompt_ad_reward()

func prompt_ad_reward() -> void:
	await get_tree().create_timer(1.5).timeout
	if panel.is_empty() and ads.is_available() and estate.can_offer_ad_reward():
		open_panel("Bonus reward")

func accept_ad_reward() -> void:
	if ad_reward_action.is_valid():
		var action := ad_reward_action
		ad_reward_action = Callable()
		action.call()
		return
	if estate.grant_ad_reward():
		play_sound("reward")
		open_panel("")
		notify_player("Bonus claimed. %d gems added." % Estate.AD_GEMS)

func start_merge_event() -> void:
	estate.start_event(Estate.now())

func claim_merge_event(day: int, deluxe: bool) -> void:
	if (not deluxe or store.is_owned(Store.DELUXE_PASS)) and estate.claim_event_reward(day, deluxe):
		play_sound("reward")

func reward_period(index: int) -> void:
	if estate.claim_period(index):
		play_sound("reward")

func login_reward() -> void:
	if estate.claim_login(Estate.now()):
		play_sound("reward")

func achievement_reward() -> void:
	if estate.claim_achievement():
		play_sound("reward")

func energy_reward() -> void:
	if estate.refill(Estate.now()):
		play_sound("reward")

func toggle_sound() -> void:
	estate.state.sound = not estate.state.sound
	if estate.state.sound:
		_resume_music()
	else:
		music.stop()
		effect.stop()
	estate.save()

func celebrate(index: int) -> void:
	burst_index = index
	burst_time = .85
	play_sound("merge")

func notify_player(message: String) -> void:
	status = message
	status_until = Time.get_ticks_msec() + 3200

func save_ownership() -> void:
	estate.state.lantern_collection = store.owned
	estate.state.deluxe_pass = store.is_owned(Store.DELUXE_PASS)
	estate.save()
	if store.owned:
		play_sound("reward")
