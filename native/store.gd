extends Node

const PRODUCT := "nestoria_lantern_collection"
signal ownership_changed
signal store_message(message: String)

var price := ""
var owned := false
var busy := false
var android_payment_pending := false
var restoring := false
var platform_store: Object
var purchase_option := ""
var offer := ""

func _ready() -> void:
	if Engine.has_singleton("GodotGooglePlayBilling"):
		platform_store = Engine.get_singleton("GodotGooglePlayBilling")
		platform_store.initPlugin()
		platform_store.connect("connected", _android_connected)
		platform_store.connect("disconnected", _android_disconnected)
		platform_store.connect("connect_error", _android_error)
		platform_store.connect("query_product_details_response", _android_catalog)
		platform_store.connect("query_purchases_response", _android_inventory)
		platform_store.connect("on_purchase_updated", _android_updated)
		platform_store.connect("acknowledge_purchase_response", _android_acknowledged)
		platform_store.startConnection()
	elif Engine.has_singleton("InAppStore"):
		platform_store = Engine.get_singleton("InAppStore")
		platform_store.set_auto_finish_transaction(false)
		platform_store.request_product_info({"product_ids": PackedStringArray([PRODUCT])})

func _process(_delta: float) -> void:
	if not Engine.has_singleton("InAppStore") or platform_store == null:
		return
	while platform_store.get_pending_event_count() > 0:
		var event: Dictionary = platform_store.pop_pending_event()
		_handle_ios_event(event)

func _handle_ios_event(event: Dictionary) -> void:
	var result: String = event.get("result", "")
	match event.get("type", ""):
		"product_info":
			if result != "ok":
				return
			var ids = event.get("ids", [])
			var prices = event.get("localized_prices", [])
			var index: int = ids.find(PRODUCT)
			if index >= 0 and index < prices.size():
				price = str(prices[index])
		"purchase":
			if event.get("product_id") != PRODUCT:
				return
			match result:
				"progress":
					busy = true
					store_message.emit("Waiting for App Store approval.")
				"ok":
					busy = false
					_set_owned(true)
					if platform_store != null:
						platform_store.finish_transaction(PRODUCT)
				"error", "unhandled":
					busy = false
					store_message.emit("The App Store did not complete the purchase.")
		"restore":
			match result:
				"ok":
					if event.get("product_id") == PRODUCT:
						_set_owned(true)
				"completed":
					restoring = false
					if not owned:
						store_message.emit("No Lantern Collection purchase was found.")
				"error":
					restoring = false
					store_message.emit("The App Store could not restore purchases.")

func buy() -> void:
	if platform_store == null or price.is_empty() or owned or busy or android_payment_pending:
		return
	busy = true
	if OS.get_name() == "Android":
		var result: Dictionary = platform_store.purchase(PRODUCT, purchase_option, offer, false)
		if result.get("response_code", -1) != 0:
			busy = false
			if result.get("response_code") == 7:
				restore()
			else:
				store_message.emit("Google Play could not start the purchase.")
	elif platform_store.purchase({"product_id": PRODUCT}) != OK:
		busy = false
		store_message.emit("The App Store could not start the purchase.")

func restore() -> void:
	if platform_store == null:
		return
	if OS.get_name() == "Android":
		if platform_store.isReady():
			platform_store.queryPurchases("inapp", false)
		else:
			platform_store.startConnection()
	elif not restoring:
		restoring = platform_store.restore_purchases() == OK
		if not restoring:
			store_message.emit("The App Store could not start purchase restoration.")

func refresh_after_resume() -> void:
	if OS.get_name() == "Android" and platform_store != null and not busy:
		restore()

func _android_connected() -> void:
	platform_store.queryProductDetails(PackedStringArray([PRODUCT]), "inapp")
	restore()

func _android_disconnected() -> void:
	price = ""
	busy = false

func _android_error(_code: int, _message: String) -> void:
	_android_disconnected()

func _android_catalog(response: Dictionary) -> void:
	if response.get("response_code") != 0:
		return
	for entry in response.get("product_details", []):
		if entry.get("product_id") != PRODUCT:
			continue
		var options = entry.get("one_time_purchase_offer_details_list")
		if options == null or options.is_empty():
			continue
		for option in options:
			if option.get("offer_id") != null and not str(option.offer_id).is_empty():
				continue
			price = option.get("formatted_price", "")
			purchase_option = option.get("purchase_option_id", "")
			offer = ""
			break

func _android_inventory(response: Dictionary) -> void:
	if response.get("response_code") == 0:
		android_payment_pending = false
		_set_owned(_android_accept(response.get("purchases", [])))

func _android_updated(response: Dictionary) -> void:
	busy = false
	var code: int = response.get("response_code", -1)
	match code:
		0:
			if _android_accept(response.get("purchases", [])):
				_set_owned(true)
		7:
			restore()
		1:
			pass
		_:
			store_message.emit("Google Play did not complete the purchase.")

func _android_accept(purchases: Array) -> bool:
	var found := false
	for purchase in purchases:
		if PRODUCT not in purchase.get("product_ids", []):
			continue
		if purchase.get("purchase_state") == 2:
			android_payment_pending = true
			store_message.emit("Payment is pending.")
		if purchase.get("purchase_state") != 1:
			continue
		found = true
		if not purchase.get("is_acknowledged", false):
			var token: String = purchase.get("purchase_token", "")
			if not token.is_empty() and platform_store != null:
				platform_store.acknowledgePurchase(token)
	if found:
		android_payment_pending = false
	return found

func _android_acknowledged(result: Dictionary) -> void:
	if result.get("response_code") != 0:
		store_message.emit("Google Play will retry purchase confirmation when you restore purchases.")

func _set_owned(value: bool) -> void:
	if value != owned:
		owned = value
		ownership_changed.emit()
