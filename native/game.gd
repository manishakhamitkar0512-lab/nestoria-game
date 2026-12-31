extends Control

const Store = preload("res://store.gd")
const RewardedAds = preload("res://rewarded_ads.gd")
const Estate = preload("res://estate.gd")
const Collection = preload("res://collection.gd")
const PACK_COLORS = [Color("#3c788d"), Color("#457a54"), Color("#446bb1"), Color("#805093"), Color("#a66a36")]
const Enamel = preload("res://enamel.gd")
const INK = Color("#163b49")
const PAPER = Color("#fff3d8")
const GOLD = Color("#ffd583")
const MINT = Color("#99f368")
const BRASS = Color("#be8548")
const CREAM = Color("#f6dfae")
const TEAL = Color("#286f76")
const BODY = Color("#523a34")
const PANEL_HEIGHTS = {
	"Menu": 658, "Shop": 598, "Story": 392, "Daily challenge": 432,
	"Weekly challenge": 432, "Monthly challenge": 432, "Energy": 445,
	"Daily reward": 452, "Achievements": 452, "Bonus reward": 464,
	"Bonus bubble": 408, "Discard item": 190, "Settings": 145,
	"Item": 596, "Merge chain": 455, "5-Day Merge Challenge": 584, "Deluxe Pass": 635,
	"Island": 610, "Storage": 570,
	"Card Album": 612, "Card Packs": 630, "Pack Odds": 625, "Pack Opened": 612,
	"Island Puzzle": 612, "Collection Card": 442, "Special Events": 680, "Smiley Exchange": 465, "Frosty Challenge": 680, "Five-day event board": 680, "Animal Sanctuary": 680,
}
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
var enamel: Dictionary = {}
var ui_font: Font
var selected := -1
var festival_selected := -1
var festival_shown_cycle := -1
var festival_pressed := -1
var pressed := -1
var held_at := Vector2.ZERO
var pointer := Vector2.ZERO
var dragging := false
var active_touch := -1
var panel := ""
var pack_group := 0
var inspected_pack := Collection.COMMON
var inspected_card := 0
var pack_reveal: Dictionary = {}
var pack_opened_at := 0.0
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
	var bold := FontVariation.new()
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = .46
	ui_font = bold
	for path in ["island", "island_restored", "workshop", "story0", "story1", "story2", "pack_art", "frost_parcel"]:
		load_art(path)
	for theme in Estate.FESTIVAL_ART.slice(0, Estate.SEASONAL_FIRST_THEME):
		load_art("festival-" + theme)
		for level in range(6):
			load_art("festival-%s-%d" % [theme, level])
	load_seasonal_art()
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
	var extension := "png" if name in ["pack_art", "frost_parcel"] or name.begins_with("sprite_") or name.begins_with("repair_") or name.begins_with("customer_") else "jpg"
	if name.begins_with("festival-") and name.split("-").size() == 3:
		extension = "png"
	var path := "res://art/%s.%s" % [name, extension]
	if ResourceLoader.exists(path):
		textures[name] = load(path)

# One original illustrated atlas: seven tiles across, three seasonal editions.
# Tile zero in each row is its generator; six more tiles are merge levels.
func load_seasonal_art() -> void:
	var path := "res://art/festival-seasonal.webp"
	if not ResourceLoader.exists(path):
		return
	var sheet: Texture2D = load(path)
	var tile_size := sheet.get_size() / Vector2(7, 3)
	for row in range(Estate.SEASONAL_ITEMS.size()):
		var theme: String = Estate.FESTIVAL_ART[Estate.SEASONAL_FIRST_THEME + row]
		var banner := AtlasTexture.new()
		banner.atlas = sheet
		banner.region = Rect2(0, row * tile_size.y, sheet.get_width(), tile_size.y)
		banner.filter_clip = true
		textures["festival-" + theme] = banner
		for col in range(7):
			var region := AtlasTexture.new()
			region.atlas = sheet
			region.region = Rect2(Vector2(col, row) * tile_size, tile_size)
			region.filter_clip = true
			var key := "festival-" + theme + "-generator" if col == 0 else "festival-%s-%d" % [theme, col - 1]
			textures[key] = region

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

func finish_surface(rect: Rect2, color: Color, edge: Color, raised := true) -> void:
	var key := Vector2i(color.to_rgba32(), edge.to_rgba32())
	if not enamel.has(key):
		enamel[key] = Enamel.surface(color, edge)
	if raised:
		style(Rect2(rect.position + Vector2(0, 3), rect.size), Color("#372523"), Color("#372523"), 10, 3)
	draw_style_box(enamel[key], rect)

func caption(value: String, at: Vector2, pixels: int = 16, color: Color = PAPER, width: float = -1, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var body_color := BODY if panel != "" and panel != "Scene" and color == PAPER else color
	draw_string(ui_font, at, value, align, width, pixels, body_color)

func raised_text(value: String, at: Vector2, pixels: int, color: Color, width: float) -> void:
	draw_string_outline(ui_font, at + Vector2(0, 1), value, HORIZONTAL_ALIGNMENT_CENTER, width, pixels, 4, Color("#302e32"))
	draw_string(ui_font, at, value, HORIZONTAL_ALIGNMENT_CENTER, width, pixels, color)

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
	var background := Color("#427f38") if accent else TEAL
	var border := Color("#abc86a") if accent else Color("#79c2ba")
	finish_surface(rect, background if active else Color("#877e76"), border if active else Color("#aea193"))
	raised_text(label, rect.position + Vector2(0, rect.size.y / 2 + 5), 14, PAPER, rect.size.x)
	if active:
		actions.append({"rect": rect, "call": action})

func cell(index: int) -> Rect2:
	var dimensions := board.size / Vector2(Estate.COLS, Estate.ROWS)
	return Rect2(board.position + Vector2(index % Estate.COLS, index / Estate.COLS) * dimensions, dimensions).grow(-.55)

func cell_at(point: Vector2) -> int:
	if not board.has_point(point):
		return -1
	var scaled := (point - board.position) / board.size
	return floori(scaled.y * Estate.ROWS) * Estate.COLS + floori(scaled.x * Estate.COLS)

func asset(piece: Dictionary) -> String:
	if piece.lock == 1:
		return "frost_parcel" if textures.has("frost_parcel") else "sprite_5_0"
	var column := 6 if piece.kind == "generator" else int(piece.level)
	return "sprite_%d_%d" % [int(piece.chain), column]

func piece_art(piece: Dictionary, rect: Rect2, scale_factor := 1.0) -> void:
	var side := minf(rect.size.x, rect.size.y) * scale_factor
	var square := Rect2(rect.get_center() - Vector2.ONE * side / 2, Vector2.ONE * side)
	picture(asset(piece), square)
	if piece.lock == 2:
		picture("sprite_5_1", Rect2(square.position + Vector2(side * .31, side * .30), Vector2.ONE * side * .61))
	if piece.kind == "generator":
		var center := rect.position + Vector2(11, 11)
		draw_circle(center, 8, Color("#315ca3"), true, -1, true)
		var bolt := PackedVector2Array([center + Vector2(1,-7), center + Vector2(-4,1), center + Vector2(0,1), center + Vector2(-1,7), center + Vector2(5,-2), center + Vector2(1,-2)])
		draw_colored_polygon(bolt, Color("#b8edff"))
		if piece.level > 0:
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
	draw_rect(Rect2(Vector2.ZERO, size), Color("#3B5278"))
	draw_set_transform(offset, 0, Vector2.ONE * layout_scale)
	draw_rect(Rect2(0, 0, 420, height), Color("#3B5278"))
	var hint := opening_hint() if panel.is_empty() else {}
	draw_header(hint)
	draw_board(height)
	draw_opening_hint(hint)
	draw_footer(height)
	if panel.is_empty():
		draw_event_rail(usable.size.x / layout_scale)
	if panel != "":
		draw_overlay(height)

func draw_header(hint: Dictionary) -> void:
	cover("island", Rect2(0, 0, 420, 222), Color(.85, .93, 1.0), Vector2(.48, .16))
	style(Rect2(0, 0, 420, 55), Color(.08, .18, .28, .54), Color.TRANSPARENT, 0, 0)
	finish_surface(Rect2(9, 7, 43, 43), Color("#2f6d79"), Color("#ffe6b0"))
	picture("customer_0", Rect2(12, 10, 37, 37))
	actions.append({"rect": Rect2(9, 7, 43, 43), "call": open_panel.bind("Menu")})
	var amounts := [estate.state.energy, estate.state.snow_stars, estate.state.coins, estate.state.gems]
	for index in range(amounts.size()):
		var rect := Rect2(57 + index * 89, 12, 84, 34)
		finish_surface(rect, CREAM, BRASS)
		if index == 1:
			draw_snow_star(rect.position + Vector2(15, 17), 10.0)
		else:
			picture("sprite_5_%d" % [[4, 0, 2, 3][index]], Rect2(rect.position + Vector2(-2, 0), Vector2(34, 34)))
		caption(str(int(amounts[index])), rect.position + Vector2(25, 22), 15, BODY, 55, HORIZONTAL_ALIGNMENT_CENTER)
		if index == 0 or index == 3:
			actions.append({"rect": rect, "call": open_panel.bind("Energy" if index == 0 else "Shop")})
	var first_order: bool = estate.opening_order_pending() or order_receipts.get(0, {}).get("opening", false)
	for slot in range(1 if first_order else 3):
		var receipt: Dictionary = order_receipts.get(slot, {})
		var completed := not receipt.is_empty()
		var request: Dictionary = receipt.request if completed else estate.order(slot)
		var wanted := 0
		var have := 0
		for requirement in request.required:
			wanted += int(requirement.quantity)
			have += int(requirement.quantity) if completed else mini(int(requirement.quantity), estate.order_matches(requirement).size())
		var order_id: int = receipt.id if completed else int(estate.state.order_ids[slot])
		var rect := Rect2(9 + 135 * slot, 69, 129, 108)
		if first_order:
			rect = Rect2(16, 63, 211, 115)
		var edge := MINT if completed or have >= wanted else Color("#e6d1a5")
		finish_surface(rect, Color("#f3e4ca"), edge)
		var portrait_side := 68.0 if first_order else 52.0
		var portrait := Rect2(rect.position + Vector2(6, 6), Vector2.ONE * portrait_side)
		finish_surface(portrait, Color("#ba8c74"), BRASS, false)
		picture("customer_%d" % (order_id % CUSTOMER_COUNT), portrait.grow(-3))
		# Keep reward labels below the face and away from Serve at narrow card sizes.
		var reward_width := 75.0 if first_order else 64.0
		caption("+%d energy" % request.event_energy, rect.position + Vector2(2, rect.size.y - 31), 10, BODY, reward_width, HORIZONTAL_ALIGNMENT_CENTER)
		caption("+%d smile%s" % [request.smileys, "" if request.smileys == 1 else "s"], rect.position + Vector2(2, rect.size.y - 19), 10, BODY, reward_width, HORIZONTAL_ALIGNMENT_CENTER)
		caption("+%d pts" % request.sanctuary_points, rect.position + Vector2(rect.size.x - 63, rect.size.y - 45), 10, BODY, 57, HORIZONTAL_ALIGNMENT_CENTER)
		caption("+%d coins" % request.coins, rect.position + Vector2(2, rect.size.y - 6), 11, BODY, reward_width, HORIZONTAL_ALIGNMENT_CENTER)
		if request.required.size() == 1:
			var side := 54.0 if first_order else 45.0
			piece_art(Estate.item(request.chain, request.level), Rect2(rect.end.x - side - 12, rect.position.y + 7, side, side))
		else:
			for index in range(request.required.size()):
				var requirement: Dictionary = request.required[index]
				var origin := rect.position + Vector2(64 + 30 * index, 7)
				piece_art(Estate.item(requirement.chain, requirement.level), Rect2(origin, Vector2(27, 27)))
				caption(str(requirement.quantity), origin + Vector2(10, 39), 10, BODY)
		var order_button := Rect2(rect.end.x - 63, rect.end.y - 40, 56, 33)
		if first_order:
			order_button = Rect2(rect.end.x - 104, rect.end.y - 46, 95, 38)
		if completed:
			finish_surface(order_button, Color("#39713b"), MINT, false)
			draw_order_check(order_button.get_center(), true)
		elif have >= wanted:
			button("Serve", order_button, fulfill.bind(slot), true, true)
			if hint.get("serve", false) and slot == 0:
				var ring := order_button.grow(2 + sin(clock * 4))
				draw_rect(ring, GOLD, false, 2, true)
		else:
			button("%d / %d" % [have, wanted], order_button, fulfill.bind(slot), false)
	var daily: Dictionary = estate.state.periods[0]
	button("Daily challenge   %d / %d" % [mini(daily.count, Estate.GOALS[0]), Estate.GOALS[0]],
		Rect2(8, 187, 404, 33), open_panel.bind("Daily challenge"), true, daily.count >= Estate.GOALS[0] and not daily.claimed)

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
		draw_circle(center + Vector2(0, 1), 10.0, Color("#255132"), true, -1, true)
		draw_circle(center, 9.0, MINT, true, -1, true)
	draw_polyline(PackedVector2Array([center + Vector2(-4,0), center + Vector2(-1,3), center + Vector2(5,-4)]), Color("#205732"), 2.6, true)

func draw_board(height: float) -> void:
	board = Rect2(13, 235, 394, minf(height - 345, 534))
	finish_surface(board.grow(5), Color("#243954"), Color("#bac9e7"))
	style(board, Color("#52658c"), Color("#657da9"), 6, 0)
	for index in range(Estate.CAPACITY):
		var rect := cell(index)
		var alternate := (index % Estate.COLS + index / Estate.COLS) % 2 == 0
		var highlighted := index == selected or (dragging and index == cell_at(pointer))
		var color := Color("#8B9EC9") if alternate else Color("#7A8DB8")
		finish_surface(rect, Color("#cfc179") if highlighted else color, GOLD if highlighted else Color("#6279a7"), false)
		var piece = estate.state.board[index]
		if piece != null and (not dragging or index != pressed):
			var pulse := 1.08 + maxf(0, burst_time) * .17 if index == burst_index else 1.08
			piece_art(piece, rect, pulse)
	if burst_time > 0 and burst_index >= 0:
		var center := cell(burst_index).get_center()
		for spark in range(9):
			var direction := Vector2.from_angle(spark * TAU / 9 + clock * 2)
			var point := center + direction * (48 - burst_time * 44)
			draw_circle(point, burst_time * 4, Color(1, .84, .43, burst_time))
	if dragging and pressed >= 0:
		piece_art(estate.state.board[pressed], Rect2(pointer - Vector2(32, 32), Vector2(64, 64)))

func opening_hint() -> Dictionary:
	if not estate.opening_order_pending():
		return {}
	var bread: Array[int] = estate.order_matches(estate.order(0).required[0])
	var oven := -1
	var web := -1
	for index in range(Estate.CAPACITY):
		var piece = estate.state.board[index]
		if piece == null or piece.chain != 0:
			continue
		if piece.kind == "generator":
			oven = index
		elif piece.kind == "item" and piece.level == 1 and piece.lock == 2:
			web = index
	if not bread.is_empty():
		if oven >= 0 and int(estate.state.board[oven].get("charges", 0)) == 0:
			return {"title": "The oven is ready", "copy": "Tap it to make another bag of flour.", "cells": [oven]}
		return {"title": "The bread is ready!", "copy": "Tap Serve to give Mira her order.", "cells": [bread[0]], "serve": true}
	var dough: Array[int] = estate.order_matches(Estate.item(0, 1))
	if web >= 0 and not dough.is_empty():
		return {"title": "There’s dough under the cobweb", "copy": "Drag your dough onto the matching piece.", "cells": [dough[0], web], "drag": true}
	var flour: Array[int] = estate.order_matches(Estate.item(0))
	if flour.size() >= 2:
		return {"title": "Let’s make dough", "copy": "Drag one flour bag onto the other.", "cells": [flour[0], flour[1]], "drag": true}
	if dough.size() >= 2:
		return {"title": "Bake a bread roll", "copy": "Merge two pieces of dough.", "cells": [dough[0], dough[1]], "drag": true}
	return {"title": "Make more flour", "copy": "Tap the bakery oven for another bag.", "cells": [oven] if oven >= 0 else []}

func draw_opening_hint(hint: Dictionary) -> void:
	# Paint the dim layer between the board and the highlighted pieces. It
	# never intercepts touch input or hides the piece being dragged.
	if hint.is_empty() or dragging:
		return
	draw_rect(board, Color(.04, .12, .22, .32))
	for index in hint.cells:
		var rect := cell(index)
		finish_surface(rect.grow(-1), Color("#91d2d3"), Color("#edffef"), false)
		var piece: Dictionary = estate.state.board[index]
		piece_art(piece, rect, 1.08)
		draw_rect(rect.grow(-2), Color("#ceffef"), false, 2, true)
	if hint.get("drag", false):
		var a := cell(hint.cells[0]).get_center()
		var b := cell(hint.cells[1]).get_center()
		var position := a.lerp(b, smoothstep(0.0, 1.0, fposmod(clock, 1.65) / 1.65))
		draw_circle(position + Vector2(0, 15), 5, Color("#fff6d6"), true, -1, true)
		draw_arc(position + Vector2(0, 15), 8, 0, TAU, 22, Color("#3d6266"), 1.6, true)
	var top := board.position.y + 16.0
	for index in hint.cells:
		if cell(index).position.y < top + 65.0:
			top = board.end.y - 77.0
			break
	var note := Rect2(41, top, 338, 65)
	finish_surface(note, Color("#fff2d9"), BRASS)
	caption(hint.title, Vector2(47, top + 26), 17, BODY, 326, HORIZONTAL_ALIGNMENT_CENTER)
	caption(hint.copy, Vector2(47, top + 49), 13, BODY, 326, HORIZONTAL_ALIGNMENT_CENTER)


func draw_footer(height: float) -> void:
	var top := height - 101
	var storage_rect := Rect2(8, top, 94, 93)
	finish_surface(storage_rect, Color("#a87149"), GOLD)
	picture("sprite_5_5", Rect2(28, top + 4, 54, 54))
	caption("Storage", Vector2(8, top + 67), 12, PAPER, 94, HORIZONTAL_ALIGNMENT_CENTER)
	caption("%d / %d" % [estate.state.storage.size(), estate.state.storage_slots], Vector2(8, top + 84), 12, GOLD, 94, HORIZONTAL_ALIGNMENT_CENTER)
	actions.append({"rect": storage_rect, "call": open_panel.bind("Storage")})
	var detail_area := Rect2(110, top, 200, 93)
	finish_surface(detail_area, Color("#f4c7a8"), Color("#ffe0bc"))
	var detail := "Merge matching items"
	var can_inspect := selected >= 0 and estate.state.board[selected] != null
	if can_inspect:
		var piece: Dictionary = estate.state.board[selected]
		detail = Estate.GENERATORS[piece.chain] if piece.kind == "generator" else Estate.CHAINS[piece.chain][piece.level]
		piece_art(piece, Rect2(119, top + 5, 48, 48))
		caption(detail, Vector2(170, top + 24), 12, BODY, 130, HORIZONTAL_ALIGNMENT_CENTER)
		button("Item info", Rect2(171, top + 32, 130, 26), open_panel.bind("Item"))
	else:
		caption(detail, Vector2(113, top + 23), 14, BODY, 194, HORIZONTAL_ALIGNMENT_CENTER)
		button("Events", Rect2(119, top + 34, 89, 28), open_panel.bind("Special Events"))
		button("Menu", Rect2(214, top + 34, 87, 28), open_panel.bind("Menu"))
	if estate.can_undo_move():
		button("Undo move", Rect2(119, top + 65, 182, 22), undo_board_move)
	elif Time.get_ticks_msec() < status_until:
		caption(status, Vector2(114, top + 79), 10, BODY, 192, HORIZONTAL_ALIGNMENT_CENTER)
	var home := Rect2(318, top, 94, 93)
	finish_surface(home, Color("#58768f"), GOLD)
	cover("island", Rect2(323, top + 5, 84, 54), Color.WHITE, Vector2(.5, .5))
	caption("Sanctuary", Vector2(318, top + 73), 12, PAPER, 94, HORIZONTAL_ALIGNMENT_CENTER)
	caption("Home", Vector2(318, top + 87), 11, GOLD, 94, HORIZONTAL_ALIGNMENT_CENTER)
	actions.append({"rect": home, "call": open_panel.bind("Island")})

func draw_event_rail(logical_width: float) -> void:
	# On wider tablets, event shortcuts occupy the unused columns, not board cells.
	if logical_width < 555:
		return
	var entries := [
		["Events", "Special Events", "sprite_0_5"],
		["Frosty", "Frosty Challenge", "frost_parcel"],
		["Smileys", "Smiley Exchange", "sprite_5_3"],
		["Pass", "Deluxe Pass", "sprite_5_6"],
		["Album", "Card Album", "pack_art"],
		["Animals", "Animal Sanctuary", "sprite_4_6"],
	]
	for i in range(entries.size()):
		var entry: Array = entries[i]
		var rect := Rect2(-65 if i < 3 else 427, 245 + (i % 3) * 86, 58, 78)
		finish_surface(rect, Color("#34577b"), GOLD)
		picture(entry[2], Rect2(rect.position + Vector2(4, 2), Vector2(50, 50)))
		caption(entry[0], rect.position + Vector2(1, 66), 10, PAPER, 56, HORIZONTAL_ALIGNMENT_CENTER)
		actions.append({"rect": rect, "call": open_panel.bind(entry[1])})

func draw_overlay(height: float) -> void:
	actions.clear()
	if panel == "Scene":
		draw_scene(height)
		return
	draw_rect(Rect2(0, 0, 420, height), Color(.09, .075, .09, .52))
	var panel_height: float = PANEL_HEIGHTS[panel]
	var top := (height - panel_height) / 2
	finish_surface(Rect2(13, top, 394, panel_height), Color("#a56a49"), BRASS)
	finish_surface(Rect2(20, top + 8, 380, panel_height - 16), CREAM, Color("#fff0ba"), false)
	finish_surface(Rect2(29, top + 13, 300, 43), INK, BRASS)
	var title := "Item info" if panel == "Item" else panel
	raised_text(title, Vector2(34, top + 42), 20 if title.length() >= 20 else 24, GOLD, 290)
	button("×", Rect2(343, top + 14, 44, 41), open_panel.bind(""))
	var y := top + 71
	match panel:
		"Menu":
			draw_main_menu(y)
		"Card Album":
			draw_album(y)
		"Card Packs":
			draw_packs(y)
		"Pack Odds":
			draw_pack_odds(y)
		"Pack Opened":
			draw_pack_reveal(y)
		"Island Puzzle":
			draw_puzzle(y)
		"Collection Card":
			draw_collection_card(y)
		"5-Day Merge Challenge", "Deluxe Pass":
			draw_merge_event(y, panel == "Deluxe Pass")
		"Special Events", "Frosty Challenge", "Five-day event board", "Animal Sanctuary":
			draw_special_event(y)
		"Smiley Exchange":
			draw_smiley_exchange(y)
		"Bonus reward":
			draw_ad_reward(y)
		"Story":
			for index in range(TITLES.size()):
				var rect := Rect2(34, y + index * 98, 352, 89)
				var unlocked: bool = index <= estate.state.restored
				finish_surface(rect, INK if unlocked else Color("#696369"), BRASS)
				var scene_art := Rect2(rect.position + Vector2(5, 5), Vector2(104, 79))
				cover("story%d" % index, scene_art, Color.WHITE if unlocked else Color(.53, .52, .54), STORY_FOCUS[index][0])
				raised_text(TITLES[index], rect.position + Vector2(113, 41), 16, GOLD, 231)
				raised_text("Play scene" if unlocked else "Restore the cottage", rect.position + Vector2(113, 64), 13, PAPER, 231)
				if unlocked:
					actions.append({"rect": rect, "call": show_scene.bind(index)})
		"Daily challenge", "Weekly challenge", "Monthly challenge":
			var index := ["Daily challenge", "Weekly challenge", "Monthly challenge"].find(panel)
			var progress: Dictionary = estate.state.periods[index]
			var art: String = ["sprite_5_6", "sprite_2_1", "sprite_2_5"][index]
			reward_card(y, art, "Merge items", progress.count, Estate.GOALS[index], Estate.PERIOD_REWARDS[index])
			button("Claim" if not progress.claimed else "Claimed",
				Rect2(34, y + 288, 352, 46), reward_period.bind(index), not progress.claimed and progress.count >= Estate.GOALS[index], true)
		"Daily reward":
			var today := Estate.now() / 86400
			var claimed := int(estate.state.login_day) >= today
			reward_card(y, "sprite_5_6", "Login streak", estate.state.streak, 7, estate.login_streak_for_day(today))
			button("Claim today's coins and gems" if not claimed else "Claimed today", Rect2(34, y + 288, 352, 46), login_reward, not claimed, true)
		"Achievements":
			var index := int(estate.state.achievements)
			if index < Estate.ACHIEVEMENTS.size():
				var goal: int = Estate.ACHIEVEMENTS[index]
				reward_card(y, "sprite_0_5", "Merge milestone %d" % (index + 1), estate.state.merges, goal, 5 * (index + 1))
				button("Claim", Rect2(34, y + 288, 352, 46), achievement_reward, estate.state.merges >= goal, true)
			else:
				picture("sprite_0_5", Rect2(150, y + 25, 120, 120))
				caption("All merge milestones claimed", Vector2(34, y + 187), 18, BODY, 352, HORIZONTAL_ALIGNMENT_CENTER)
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
		"Merge chain":
			draw_merge_chain(y)
		"Discard item":
			caption("Remove this item permanently?", Vector2(34, y + 30), 17)
			button("Discard", Rect2(34, y + 48, 165, 46), manage.bind("discard"))
			button("Keep", Rect2(218, y + 48, 167, 46), open_panel.bind("Item"), true, true)
		"Energy":
			var energy: int = estate.state.energy
			finish_surface(Rect2(34, y, 352, 232), TEAL, BRASS)
			cover("workshop", Rect2(41, y + 7, 338, 128), Color(.74, .70, .64), Vector2(.45, .31))
			picture("sprite_5_4", Rect2(156, y + 8, 108, 108))
			raised_text("%d / %d energy" % [energy, Estate.ENERGY_MAX], Vector2(34, y + 171), 22, PAPER, 352)
			var elapsed := maxi(0, Estate.now() - int(estate.state.energy_clock))
			var next := maxi(0, Estate.ENERGY_INTERVAL - elapsed)
			var info := "Energy full" if energy == Estate.ENERGY_MAX else "Next energy in %d:%02d" % [next / 60, next % 60]
			raised_text(info, Vector2(34, y + 203), 15, GOLD, 352)
			button("Refill for 10 gems", Rect2(34, y + 247, 352, 46), energy_reward, estate.state.gems >= 10 and energy < Estate.ENERGY_MAX, true)
			button("Watch ad · +25 energy" if ads.is_available() else "Rewarded ad unavailable", Rect2(34, y + 306, 352, 46), watch_energy_ad, ads.is_available() and energy < Estate.ENERGY_MAX)
		"Shop":
			draw_shop(y)
		"Settings":
			button("Sound on" if estate.state.sound else "Sound off", Rect2(34, y, 352, 46), toggle_sound)

func draw_main_menu(y: float) -> void:
	menu_feature("Story", "story0", "Story", Rect2(34, y, 172, 155), Vector2(.46, .43))
	menu_feature("5-Day Merge", "workshop", "5-Day Merge Challenge", Rect2(214, y, 172, 155), Vector2(.50, .37))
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
		var tile_colors := [Color("#437b74"), Color("#566f9d"), Color("#87588f")]
		finish_surface(rect, tile_colors[index % 3], GOLD if deluxe else BRASS)
		var center := rect.position + Vector2(56, 37)
		draw_circle(center + Vector2(0, 2), 28, Color("#563e45"), true, -1, true)
		draw_circle(center, 28, Color("#e6c891"), true, -1, true)
		if tile[1].is_empty():
			draw_settings_gear(center)
		else:
			picture(tile[1], Rect2(center - Vector2(31, 31), Vector2(62, 62)))
		raised_text(tile[0], rect.position + Vector2(3, 88), 13, GOLD if deluxe else PAPER, 106)
		actions.append({"rect": rect, "call": open_panel.bind(tile[2])})

	var shortcuts := [["Album", "Card Album", "pack_art"], ["Events", "Special Events", "sprite_0_5"], ["Smileys", "Smiley Exchange", "sprite_5_3"]]
	for i in range(shortcuts.size()):
		var tile: Array = shortcuts[i]
		var rect := Rect2(34 + i * 120, y + 506, 112, 56)
		button(tile[0], rect, open_panel.bind(tile[1]))
		picture(tile[2], Rect2(rect.position + Vector2(2, 3), Vector2(34, 34)))


func collection_tab(destination: String, y: float) -> void:
	var destinations := ["Card Album", "Card Packs", "Island Puzzle"]
	var labels := ["Album", "Packs", "Puzzle"]
	for index in range(destinations.size()):
		button(labels[index], Rect2(34 + index * 119, y, 113, 38),
			open_panel.bind(destinations[index]), true, destination == destinations[index])

func draw_album(y: float) -> void:
	collection_tab(panel, y)
	var book: Dictionary = estate.state.collection
	caption("%d / %d cards" % [book.cards.size(), Collection.CARD_COUNT], Vector2(38, y + 65), 16)
	if book.jokers > 0:
		caption("%d Jokers available" % book.jokers, Vector2(231, y + 65), 14, BODY, 153, HORIZONTAL_ALIGNMENT_RIGHT)
	for index in range(Collection.SET_NAMES.size()):
		var top := y + 78 + index * 146
		finish_surface(Rect2(34, top, 352, 139), CREAM, BRASS)
		caption(Collection.SET_NAMES[index], Vector2(43, top + 24), 15)
		var count := Collection.set_count(book, index)
		var claimed := (int(book.sets_claimed) & (1 << index)) != 0
		var label := "%d / %d" % [count, Collection.RARITIES]
		if claimed:
			label = "Claimed"
		elif count == Collection.RARITIES:
			label = "Claim %d gems" % Collection.SET_REWARD
		button(label, Rect2(262, top + 5, 113, 28), claim_set.bind(index), not claimed and count == Collection.RARITIES, true)
		for rarity in range(Collection.RARITIES):
			var id := index * Collection.RARITIES + rarity
			var rect := Rect2(42 + rarity * 68, top + 42, 63, 88)
			var owned: bool = book.cards.has(id)
			draw_album_card(id, rect, owned)
			if owned or book.jokers > 0:
				actions.append({"rect": rect, "call": inspect_card.bind(id)})

func draw_album_card(id: int, rect: Rect2, visible_card: bool) -> void:
	var chain: int = Collection.CARD_CHAINS[id / Collection.RARITIES]
	var rarity := id % Collection.RARITIES
	finish_surface(rect, PACK_COLORS[rarity] if visible_card else Color("#80776d"), GOLD if visible_card else Color("#a99a8f"), false)
	var side := minf(rect.size.x - 6, rect.size.y - 25)
	var art := Rect2(rect.position + Vector2((rect.size.x - side) / 2, 4), Vector2.ONE * side)
	if visible_card:
		picture("sprite_%d_%d" % [chain, rarity], art)
	else:
		raised_text("?", art.position + Vector2(0, art.size.y * .7), 21, PAPER, art.size.x)
	raised_text("%d★" % (rarity + 1), rect.position + Vector2(0, rect.size.y - 8), 13, GOLD, rect.size.x)

func inspect_card(id: int) -> void:
	inspected_card = id
	open_panel("Collection Card")

func draw_collection_card(y: float) -> void:
	var owned: bool = estate.state.collection.cards.has(inspected_card)
	var rarity := inspected_card % Collection.RARITIES
	var set_index := inspected_card / Collection.RARITIES
	var chain: int = Collection.CARD_CHAINS[set_index]
	draw_album_card(inspected_card, Rect2(143, y + 8, 134, 157), owned)
	caption(Estate.CHAINS[chain][rarity], Vector2(34, y + 202), 20, BODY, 352, HORIZONTAL_ALIGNMENT_CENTER)
	caption(Collection.SET_NAMES[set_index], Vector2(34, y + 229), 15, BODY, 352, HORIZONTAL_ALIGNMENT_CENTER)
	if not owned:
		button("Use 1 Joker to unlock", Rect2(34, y + 248, 352, 42), redeem_joker, estate.state.collection.jokers > 0, true)
	button("Back to album", Rect2(34, y + 306, 352, 42), open_panel.bind("Card Album"))

func redeem_joker() -> void:
	if estate.use_joker(inspected_card):
		play_sound("reward")

func claim_set(index: int) -> void:
	if estate.claim_collection_set(index):
		play_sound("reward")

func draw_packs(y: float) -> void:
	collection_tab(panel, y)
	var groups := ["Standard", "XL", "Energy", "Special", "Puzzle"]
	for index in range(groups.size()):
		button(groups[index], Rect2(34 + index * 71, y + 52, 68, 35), choose_pack_group.bind(index), true, index == pack_group)
	var book: Dictionary = estate.state.collection
	var active := estate.puzzle_event_active(Estate.now())
	for index in range(Collection.GROUPS[pack_group].size()):
		var pack: String = Collection.GROUPS[pack_group][index]
		var count := int(book.packs.get(pack, 0))
		var row_y := y + 99 + index * 72
		finish_surface(Rect2(34, row_y, 352, 65), CREAM, BRASS, false)
		picture("pack_art", Rect2(40, row_y + 2, 61, 61), PACK_COLORS[mini(index, PACK_COLORS.size() - 1)].lightened(.7))
		caption(pack, Vector2(107, row_y + 28), 16)
		caption("%d ready" % count, Vector2(107, row_y + 49), 13)
		button("ⓘ", Rect2(251, row_y + 14, 37, 37), show_pack_odds.bind(pack))
		var usable := active or not Collection.puzzle_only(pack)
		button("Open" if usable else "Paused", Rect2(295, row_y + 14, 82, 37), reveal_pack.bind(pack),
			count > 0 and usable, true)
	caption("Earn packs from orders, merges and challenges.", Vector2(37, y + 478), 13, BODY, 346, HORIZONTAL_ALIGNMENT_CENTER)
	if int(book.energy) > 0:
		button("Collect banked Energy · %d" % book.energy, Rect2(34, y + 495, 352, 40),
			collect_banked_energy, estate.state.energy < Estate.ENERGY_MAX, true)

func choose_pack_group(index: int) -> void:
	pack_group = index

func collect_banked_energy() -> void:
	if estate.collect_pack_energy(Estate.now()) > 0:
		play_sound("reward")

func show_pack_odds(pack: String) -> void:
	inspected_pack = pack
	open_panel("Pack Odds")

func draw_pack_odds(y: float) -> void:
	var definition: Dictionary = Collection.PACKS[inspected_pack]
	caption("%s Pack" % inspected_pack, Vector2(34, y + 24), 21)
	caption("Each slot rolls separately. Duplicates may appear.", Vector2(34, y + 50), 13)
	var line_y := y + 80
	for category in ["cards", "puzzles"]:
		var rows: Array = definition.get(category, [])
		if rows.is_empty():
			continue
		var heading := "Cards" if category == "cards" else "Puzzle pieces · Only during the event"
		finish_surface(Rect2(34, line_y - 18, 352, 24), TEAL, BRASS, false)
		raised_text(heading, Vector2(34, line_y), 13, PAPER, 352)
		line_y += 25
		for index in range(rows.size()):
			caption("%d.  %s" % [index + 1, Collection.odds_text(rows[index])], Vector2(43, line_y), 13)
			line_y += 22
	if definition.has("joker"):
		caption("Bonus Joker · %d%%" % definition.joker, Vector2(43, line_y), 14)
		line_y += 24
	if definition.has("energy"):
		caption("Energy · %d (70%%) or %d (30%%)" % [definition.energy[0], definition.energy[1]], Vector2(43, line_y), 14)
		line_y += 24
	if definition.get("diamond", false):
		caption("Diamond piece · 100% during the event", Vector2(43, line_y), 14)
	button("Back to packs", Rect2(34, y + 490, 352, 42), open_panel.bind("Card Packs"))

func reveal_pack(pack: String) -> void:
	var contents := estate.open_pack(pack, Estate.now())
	if contents.is_empty():
		return
	pack_reveal = contents
	pack_opened_at = clock
	play_sound("reward")
	open_panel("Pack Opened")

func draw_pack_reveal(y: float) -> void:
	var result := pack_reveal
	picture("pack_art", Rect2(157, y - 4, 106, 106))
	for index in range(5):
		var angle := -PI / 2.0 + TAU * index / 5.0
		var opacity := maxf(0.0, 1.0 - (clock - pack_opened_at) / .9)
		var point := Vector2(210, y + 49) + Vector2.from_angle(angle) * (38 + 38 * (1.0 - opacity))
		draw_circle(point, 3.0 * opacity, Color(1.0, .88, .48, opacity), true, -1, true)
	caption("%s Pack" % result.pack, Vector2(34, y + 123), 20, BODY, 352, HORIZONTAL_ALIGNMENT_CENTER)
	var start_y := y + 144
	for index in range(result.cards.size()):
		var draw: Dictionary = result.cards[index]
		var rect := Rect2(43 + index % 4 * 85, start_y + index / 4 * 106, 72, 80)
		draw_album_card(draw.id, rect, true)
		caption("New" if draw.new else "Duplicate", rect.position + Vector2(0, 96), 11, BODY, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var reward_y := start_y + ceili(result.cards.size() / 4.0) * 106 + 15
	if not result.puzzles.is_empty():
		var new_pieces := 0
		for draw in result.puzzles:
			new_pieces += int(draw.new)
		caption("%d puzzle pieces · %d new" % [result.puzzles.size(), new_pieces], Vector2(34, reward_y), 15)
		reward_y += 24
	if result.energy > 0:
		caption("+%d Energy in your bank" % result.energy, Vector2(34, reward_y), 15)
		reward_y += 24
	if result.joker:
		caption("+1 Joker · Unlock any missing card", Vector2(34, reward_y), 15)
	button("Back to packs", Rect2(34, y + 485, 352, 42), open_panel.bind("Card Packs"), true, true)

func draw_puzzle(y: float) -> void:
	collection_tab(panel, y)
	var pieces: Array = estate.state.collection.puzzles
	var active := estate.puzzle_event_active(Estate.now())
	var note := "Puzzle drops active during 5-Day Merge" if active else "Start 5-Day Merge to activate puzzle drops"
	caption(note, Vector2(34, y + 65), 14, BODY, 352, HORIZONTAL_ALIGNMENT_CENTER)
	var artwork: Texture2D = textures.get("island_restored")
	var origin := Vector2(65, y + 80)
	var side := 72.0
	if artwork != null:
		var source_size := Vector2.ONE * minf(artwork.get_width(), artwork.get_height()) / 4
		var source_top := (artwork.get_size() - source_size * 4) / 2
		for index in range(Collection.PUZZLE_COUNT):
			var position := Vector2(index % 4, index / 4)
			var rect := Rect2(origin + side * position, Vector2.ONE * side)
			if pieces.has(index):
				draw_texture_rect_region(artwork, rect.grow(-1), Rect2(source_top + position * source_size, source_size))
			else:
				finish_surface(rect.grow(-1), TEAL, BRASS, false)
				raised_text("◆" if index == Collection.DIAMOND_PIECE else "?", rect.position + Vector2(0, 44), 20, GOLD, side)
	caption("%d / %d pieces" % [pieces.size(), Collection.PUZZLE_COUNT], Vector2(34, y + 400), 18, BODY, 352, HORIZONTAL_ALIGNMENT_CENTER)
	var claimed: bool = estate.state.collection.puzzle_claimed
	button("Claim %d gems" % Collection.PUZZLE_REWARD if not claimed else "Claimed", Rect2(34, y + 418, 352, 46),
		claim_puzzle_reward, not claimed and pieces.size() == Collection.PUZZLE_COUNT, true)
	if not active:
		button("Open 5-Day Merge", Rect2(34, y + 479, 352, 40), open_panel.bind("5-Day Merge Challenge"))

func claim_puzzle_reward() -> void:
	if estate.claim_puzzle_collection():
		play_sound("reward")


func menu_feature(label: String, art: String, destination: String, rect: Rect2, focus: Vector2) -> void:
	finish_surface(rect, INK, BRASS)
	cover(art, Rect2(rect.position + Vector2(7, 7), Vector2(rect.size.x - 14, 105)), Color.WHITE, focus)
	raised_text(label, rect.position + Vector2(6, 137), 16, GOLD, rect.size.x - 12)
	actions.append({"rect": rect, "call": open_panel.bind(destination)})

func draw_settings_gear(center: Vector2) -> void:
	for index in range(8):
		var angle := TAU * index / 8
		var direction := Vector2.from_angle(angle)
		draw_line(center + direction * 13, center + direction * 21, GOLD, 7, true)
	draw_circle(center, 16, GOLD, true, -1, true)
	draw_circle(center, 7, Color("#694d36"), true, -1, true)

func draw_shop(y: float) -> void:
	cover("workshop", Rect2(35, y, 350, 118), Color.WHITE, Vector2(.51, .36))
	var products := [
		[Store.PRODUCT, "Lantern Collection", "sprite_5_5"],
		[Store.DELUXE_PASS, "Deluxe Pass", "sprite_5_3"],
	]
	for index in range(products.size()):
		var product: Array = products[index]
		var rect := Rect2(34 + index * 180, y + 132, 172, 204)
		finish_surface(rect, Color("#fff1ce"), BRASS)
		picture(product[2], Rect2(rect.position + Vector2(36, 7), Vector2(100, 100)))
		caption(product[1], rect.position + Vector2(0, 117), 16, BODY, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		var benefit := "Decorate your island" if index == 0 else "Extra event gems"
		caption(benefit, rect.position + Vector2(0, 137), 12, BODY, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		draw_purchase(product[0], Rect2(rect.position + Vector2(8, 148), Vector2(156, 43)))
	button("View Deluxe Pass rewards", Rect2(34, y + 351, 352, 47), open_panel.bind("Deluxe Pass"))
	button("Restore purchases", Rect2(34, y + 410, 352, 47), store.restore, store.platform_store != null and not store.restoring)
	if Time.get_ticks_msec() < status_until:
		caption(status, Vector2(34, y + 497), 13, BODY, 352)

func reward_card(y: float, art: String, label: String, progress: int, goal: int, gems: int) -> void:
	var rect := Rect2(34, y, 352, 274)
	finish_surface(rect, TEAL, BRASS)
	cover("workshop", Rect2(rect.position + Vector2(7, 7), Vector2(338, 122)), Color(.77, .73, .69), Vector2(.5, .39))
	picture(art, Rect2(155, y + 7, 110, 110))
	raised_text(label, Vector2(34, y + 157), 19, PAPER, 352)
	var bar := Rect2(52, y + 174, 316, 29)
	finish_surface(bar, INK, Color("#72a9a8"), false)
	var ratio := clampf(float(progress) / goal, 0.0, 1.0)
	if ratio > 0.0:
		finish_surface(Rect2(bar.position, Vector2(maxf(9.0, bar.size.x * ratio), bar.size.y)), Color("#4d913a"), MINT, false)
	raised_text("%d / %d" % [mini(progress, goal), goal], bar.position + Vector2(0, 20), 14, PAPER, bar.size.x)
	picture("sprite_5_3", Rect2(164, y + 218, 40, 40))
	raised_text("+%d" % gems, Vector2(204, y + 244), 18, GOLD, 53)

func draw_purchase(product: String, rect: Rect2) -> void:
	var label := "Buy · %s" % store.price_for(product)
	if store.price_for(product).is_empty():
		label = "Mobile store" if OS.has_feature("web") else "Price unavailable"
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
	finish_surface(Rect2(34, y, 352, 134), Color("#695582"), BRASS)
	cover("workshop", Rect2(40, y + 6, 340, 82), Color(.72, .66, .72), Vector2(.55, .39))
	picture("sprite_5_3" if deluxe else "sprite_5_6", Rect2(45, y + 14, 70, 70))
	raised_text("%d merges a day" % Estate.EVENT_GOAL, Vector2(116, y + 44), 22, PAPER, 260)
	raised_text("+%d gems per day" % reward, Vector2(116, y + 72), 15, GOLD, 260)
	if deluxe:
		draw_purchase(Store.DELUXE_PASS, Rect2(43, y + 92, 334, 35))
	elif day < 0 or day >= Estate.EVENT_DAYS:
		button("Start five-day challenge" if day < 0 else "Start next challenge", Rect2(43, y + 92, 334, 35), start_merge_event, true, true)
	else:
		button("Play Day %d event board" % (day + 1), Rect2(43, y + 92, 334, 35), open_panel.bind("Five-day event board"), true, true)
	for index in range(Estate.EVENT_DAYS):
		var row_y := y + 148 + index * 57
		var complete: bool = event.counts[index] >= Estate.EVENT_GOAL
		var claimed: bool = (int(event["deluxe_claimed" if deluxe else "claimed"]) & (1 << index)) != 0
		finish_surface(Rect2(34, row_y, 352, 51), Color("#fff0cc"), BRASS, false)
		caption("Day %d" % (index + 1), Vector2(47, row_y + 30), 15)
		caption("%d / %d" % [event.counts[index], Estate.EVENT_GOAL], Vector2(120, row_y + 30), 14)
		picture("sprite_5_3", Rect2(185, row_y + 7, 35, 35))
		caption(str(reward), Vector2(222, row_y + 30), 14)
		var label := "Claim" if complete else "Upcoming"
		if index == day and not complete:
			label = "In progress"
		elif day > index and not complete:
			label = "Ended"
		if claimed:
			label = "Claimed"
		button(label, Rect2(268, row_y + 7, 105, 36), claim_merge_event.bind(index, deluxe), complete and not claimed and (not deluxe or owned), true)
	var link := "5-Day Merge Challenge" if deluxe else "Deluxe Pass"
	button(link, Rect2(34, y + 447, 352, 43), open_panel.bind(link))
	if deluxe:
		button("Restore purchases", Rect2(34, y + 500, 352, 43), store.restore, store.platform_store != null and not store.restoring)

func draw_ad_reward(y: float) -> void:
	picture("sprite_5_3", Rect2(154, y + 24, 112, 112))
	caption("Earn %d gems" % Estate.AD_GEMS, Vector2(34, y + 172), 24, BODY)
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
		button("View merge chain", Rect2(34, y + 444, 352, 46), open_panel.bind("Merge chain"))
		var time := Estate.now()
		var waiting: int = estate.generator_wait(piece, time)
		caption("Tier %d  ·  1 energy per use" % (piece.level + 1), Vector2(34, y + 179), 15)
		var outputs: Array = Estate.CHAINS[piece.chain].slice(0, int(piece.level) + 1)
		var supplies := TextParagraph.new()
		supplies.width = 352
		supplies.add_string("Produces %s" % ", ".join(outputs), ThemeDB.fallback_font, 14)
		supplies.draw(get_canvas_item(), Vector2(34, y + 199), BODY)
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
	button("View merge chain", Rect2(34, y + 444, 352, 46), open_panel.bind("Merge chain"))
	caption("Level %d" % (int(piece.level) + 1), Vector2(34, y + 179), 15)
	piece_art({"kind": "generator", "chain": piece.chain, "level": 0, "lock": 0}, Rect2(34, y + 190, 46, 46))
	caption("Source generator", Vector2(88, y + 208), 12, BODY)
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

func draw_merge_chain(y: float) -> void:
	if not estate.valid(selected) or estate.state.board[selected] == null:
		return
	var piece: Dictionary = estate.state.board[selected]
	var chain: int = piece.chain
	caption("From: " + Estate.GENERATORS[chain], Vector2(34, y + 20), 16, BODY, 352)
	for level in range(Estate.CHAINS[chain].size()):
		var rect := Rect2(34 + level % 3 * 119, y + 34 + level / 3 * 126, 112, 119)
		var current: bool = piece.kind == "item" and piece.level == level
		finish_surface(rect, Color("#efe0b6"), GOLD if current else BRASS, current)
		piece_art(Estate.item(chain, level), Rect2(rect.position + Vector2(21, 4), Vector2(70, 70)))
		caption("Lv. %d" % (level + 1), rect.position + Vector2(0, 83), 11, BODY, 112, HORIZONTAL_ALIGNMENT_CENTER)
		var name := TextParagraph.new()
		name.width = 104
		name.alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.add_string(Estate.CHAINS[chain][level], ui_font, 12)
		name.draw(get_canvas_item(), rect.position + Vector2(4, 86), BODY)
	button("Back to item", Rect2(34, y + 298, 352, 46), open_panel.bind("Item"))

func draw_scene(height: float) -> void:
	var target := Rect2(0, 0, 420, height)
	var elapsed := clock - scene_started
	var focus: Vector2 = camera_focus.lerp(STORY_FOCUS[chapter][line], smoothstep(0, .75, elapsed))
	var zoom := 1.0 + minf(elapsed * .017, .095)
	cover("story%d" % chapter, target, Color.WHITE, focus, zoom)
	var y := height * .59
	finish_surface(Rect2(14, y, 392, height - y - 18), INK, BRASS)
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
	festival_pressed = -1
	if panel in ["Special Events", "Frosty Challenge", "Five-day event board", "Animal Sanctuary"]:
		for entry in actions:
			if entry.has("festival_slot") and entry.rect.has_point(pointer):
				festival_pressed = int(entry.festival_slot)
				break
	pressed = cell_at(pointer) if panel == "" else -1
	dragging = false

func move_pointer(position_on_screen: Vector2) -> void:
	pointer = (position_on_screen - offset) / layout_scale
	if pressed >= 0 and pointer.distance_to(held_at) > 7:
		var piece = estate.state.board[pressed]
		dragging = piece != null and piece.lock == 0 and piece.kind != "bubble"

func cancel_pointer() -> void:
	festival_pressed = -1
	pressed = -1
	dragging = false

func release() -> void:
	var event_source := festival_pressed
	festival_pressed = -1
	if panel in ["Special Events", "Frosty Challenge", "Five-day event board", "Animal Sanctuary"] and event_source > 0 and pointer.distance_to(held_at) > 12:
		for entry in actions:
			if entry.has("festival_slot") and entry.rect.has_point(pointer):
				festival_selected = event_source
				select_festival(int(entry.festival_slot), festival_shown_cycle)
				return
		return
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
				if estate.state.energy <= 0:
					open_panel("Energy")
				else:
					notify_player("Make space on the board.")

func open_panel(name: String) -> void:
	panel = name
	festival_selected = -1
	festival_pressed = -1
	if name in ["Special Events", "Frosty Challenge", "Five-day event board", "Animal Sanctuary"]:
		festival_shown_cycle = int(estate.festival(Estate.now(), current_event_mode()).get("cycle", -1))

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

func undo_board_move() -> void:
	if estate.undo_move():
		selected = -1
		play_sound("tap")
		notify_player("Move undone.")

func retrieve(index: int) -> void:
	if estate.withdraw(index):
		play_sound("tap")

func fulfill(slot: int) -> void:
	if order_receipts.has(slot):
		return
	var request: Dictionary = estate.order(slot)
	var id: int = estate.state.order_ids[slot]
	var opening: bool = estate.opening_order_pending()
	if estate.deliver(slot):
		order_receipts[slot] = {"request": request, "id": id, "opening": opening, "until": clock + 1.45}
		play_sound("reward")
		var reward := "+%d stars · +%d coins · +%d E · +%d smiles · +%d pts" % [request.stars, request.coins, request.event_energy, request.smileys, request.sanctuary_points]
		if int(estate.state.delivered) % 3 == 0:
			reward += "  ·  +1 pack"
		notify_player(reward)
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
	var time := Estate.now()
	if estate.event_day(time) >= Estate.EVENT_DAYS and store.is_owned(Store.DELUXE_PASS):
		for day in range(Estate.EVENT_DAYS):
			estate.claim_event_reward(day, true)
	estate.start_event(time)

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


func current_event_mode() -> String:
	if panel == "Animal Sanctuary":
		return "sanctuary"
	if panel == "Frosty Challenge":
		return "frosty"
	if panel == "Five-day event board":
		return "trail_board"
	return "festival"

func draw_special_event(y: float) -> void:
	var time := Estate.now()
	var mode := current_event_mode()
	var run := estate.festival(time, mode)
	if run.is_empty():
		caption("This five-day edition has ended.", Vector2(34, y + 40), 18, BODY)
		button("See rewards", Rect2(34, y + 65, 352, 46), open_panel.bind("5-Day Merge Challenge"))
		return
	var cycle: int = run.cycle
	if festival_shown_cycle != cycle:
		festival_selected = -1
		festival_pressed = -1
		festival_shown_cycle = cycle
	var theme: int = Estate.festival_theme(cycle, mode)
	var art: String = Estate.FESTIVAL_ART[theme]
	var chain: int = Estate.FESTIVAL_CHAINS[theme]
	var remaining := maxi(0, (cycle + 1) * Estate.FESTIVAL_SECONDS - time)
	var title: String = Estate.FESTIVAL_THEMES[theme] if mode == "festival" else ("Frosty Challenge" if mode == "frosty" else "Five-Day Bakery")
	if mode == "sanctuary":
		title = "Mochi’s Animal Sanctuary"
		chain = 4
	var header_rect := Rect2(34, y, 352, 80)
	if mode == "sanctuary":
		cover("island_restored", header_rect, Color(.72, .83, .72), Vector2(.5, .52))
	elif theme >= Estate.SEASONAL_FIRST_THEME:
		finish_surface(header_rect, [Color("#486b9d"), Color("#a56b39"), Color("#92604b")][theme - Estate.SEASONAL_FIRST_THEME], BRASS)
		cover("festival-" + art, header_rect.grow(-2), Color(.38, .38, .38, .42), Vector2(.5, .50))
	else:
		cover("festival-" + art, header_rect, Color(.70, .70, .70), Vector2(.5, .38))
	picture("sprite_4_6" if mode == "sanctuary" else "festival-%s-%d" % [art, 5], Rect2(39, y + 3, 73, 73))
	raised_text(title, Vector2(115, y + 30), 20, PAPER, 262)
	var subtitle := "%dh %02dm left" % [remaining / 3600, (remaining / 60) % 60]
	if mode in ["frosty", "sanctuary"]:
		subtitle = "%d points · milestones 10 / 25 / 50" % run.score
	elif mode == "trail_board":
		var day := estate.event_day(time)
		subtitle = "Day %d · %d/%d merges" % [day + 1, estate.event_data().counts[day], Estate.EVENT_GOAL]
	raised_text(subtitle, Vector2(112, y + 60), 14, GOLD, 270)
	caption("Event energy: %d" % estate.state.event_energy, Vector2(34, y + 103), 16, BODY)
	caption("Earn from merges and orders", Vector2(34, y + 125), 12, BODY)
	if mode == "festival":
		button("Frosty", Rect2(214, y + 88, 82, 40), open_panel.bind("Frosty Challenge"), true, true)
		button("Sanctuary", Rect2(300, y + 88, 86, 40), open_panel.bind("Animal Sanctuary"), true, true)
	elif mode in ["frosty", "sanctuary"]:
		button("Events", Rect2(268, y + 88, 118, 40), open_panel.bind("Special Events"))
	else:
		button("Rewards", Rect2(268, y + 88, 118, 40), open_panel.bind("5-Day Merge Challenge"))
	for i in range(Estate.FESTIVAL_CELLS):
		var rect := Rect2(34 + i % 6 * 59, y + 138 + i / 6 * 52, 55, 49)
		var level: int = run.board[i]
		finish_surface(rect, TEAL if i == festival_selected else Color("#8798bd"), GOLD if i == festival_selected else BRASS, false)
		if level == -2:
			var generator_art := "festival-" + art + "-generator"
			if mode == "sanctuary":
				picture("sprite_4_6", rect.grow(-2))
			elif textures.has(generator_art):
				picture(generator_art, rect.grow(-2))
			else:
				piece_art({"kind": "generator", "chain": chain, "level": 0, "lock": 0}, rect)
		elif level >= 0:
			picture("sprite_4_%d" % level if mode == "sanctuary" else "festival-%s-%d" % [art, level], rect.grow(-2))
		actions.append({"rect": rect, "call": select_festival.bind(i, cycle), "festival_slot": i})
	if mode == "trail_board":
		button("Reward trail", Rect2(34, y + 512, 169, 39), open_panel.bind("5-Day Merge Challenge"), true, true)
	else:
		button("Claim gems", Rect2(34, y + 512, 169, 39), claim_festival, estate.festival_claim_ready(run, mode), true)
	button("Remove selected", Rect2(215, y + 512, 171, 39), remove_festival, festival_selected > 0)
	var hint := status if Time.get_ticks_msec() < status_until else ("Solo score challenge · no online leaderboard" if mode == "frosty" else "Tap matching items or drag onto a match.")
	if mode == "sanctuary" and festival_selected > 0 and run.board[festival_selected] >= 0:
		hint = "Lv. %d · %s" % [run.board[festival_selected] + 1, Estate.CHAINS[4][run.board[festival_selected]]]
	elif festival_selected > 0 and theme >= Estate.SEASONAL_FIRST_THEME and run.board[festival_selected] >= 0:
		var selected_level: int = run.board[festival_selected]
		hint = "Lv. %d · %s" % [selected_level + 1, Estate.festival_item_name(theme, selected_level)]
	caption(hint, Vector2(34, y + 574), 12, BODY, 352, HORIZONTAL_ALIGNMENT_CENTER)

func select_festival(index: int, cycle: int) -> void:
	var time := Estate.now()
	var mode := current_event_mode()
	var run := estate.festival(time, mode)
	if run.is_empty() or int(run.cycle) != cycle or index < 0 or index >= Estate.FESTIVAL_CELLS:
		festival_selected = -1
		return
	if index == 0:
		if estate.festival_generate(time, mode):
			play_sound("tap")
		else:
			notify_player("Event board full. Merge or remove an item.")
		festival_selected = -1
		return
	if festival_selected >= 0 and festival_selected != index:
		var result := estate.festival_move(festival_selected, index, time, mode)
		if result == "needs-energy":
			notify_player("Earn Event Energy from main-board merges and orders.")
			return
		if result != "":
			play_sound("merge" if result == "merge" else "tap")
			if result == "merge":
				var item_name := Estate.festival_item_name(Estate.festival_theme(cycle, mode), run.board[index])
				if not item_name.is_empty():
					notify_player("Discovered: " + item_name)
			festival_selected = -1
			return
	festival_selected = index if run.board[index] >= 0 and festival_selected != index else -1

func claim_festival() -> void:
	var amount := estate.festival_claim(Estate.now(), current_event_mode())
	if amount > 0:
		play_sound("reward")
		notify_player("+%d event gems" % amount)

func remove_festival() -> void:
	if estate.festival_discard(festival_selected, Estate.now(), current_event_mode()):
		festival_selected = -1

func draw_smiley_exchange(y: float) -> void:
	caption("Smileys: %d" % estate.state.smileys, Vector2(34, y + 27), 20, BODY)
	caption(status if Time.get_ticks_msec() < status_until else "Serve orders to collect Smileys.", Vector2(34, y + 52), 14, BODY)
	for i in range(Estate.CHAINS.size()):
		var rect := Rect2(34 + i % 3 * 118, y + 70 + i / 3 * 140, 112, 128)
		finish_surface(rect, TEAL, BRASS)
		piece_art(Estate.item(i, 1), Rect2(rect.position + Vector2(20, 3), Vector2(72, 72)))
		raised_text(Estate.CHAINS[i][1], rect.position + Vector2(2, 87), 12, PAPER, 108)
		button("5 Smileys", Rect2(rect.position + Vector2(4, 94), Vector2(104, 29)), exchange_smiley.bind(i), estate.state.smileys >= 5 and estate.empty_near(31) >= 0, true)

func exchange_smiley(chain: int) -> void:
	if estate.exchange_smileys(chain):
		play_sound("reward")
		notify_player("Item added to your main board.")

func watch_energy_ad() -> void:
	if ads.is_available() and estate.state.energy < Estate.ENERGY_MAX:
		ad_reward_action = receive_energy_ad
		ads.watch()

func receive_energy_ad() -> void:
	var amount := estate.grant_energy_ad_reward(Estate.now())
	if amount > 0:
		play_sound("reward")
		open_panel("")
		notify_player("+%d energy" % amount)

