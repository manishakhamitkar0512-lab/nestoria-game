extends Node

const PRODUCT := "nestoria_lantern_collection"
const DELUXE_PASS := "nestoria_deluxe_pass"
const PRODUCTS := [PRODUCT, DELUXE_PASS]
signal ownership_changed
signal store_message(message: String)

var catalog: Dictionary = {}
var ownership: Dictionary = {}
var pending: Dictionary = {}
var busy := false
var restoring := false
var platform_store: Object
var storekit2 := false
var requested_product := ""

var owned: bool:
	get: return is_owned(PRODUCT)
	set(value): ownership[PRODUCT] = value

var price: String:
	get: return price_for(PRODUCT)

var android_payment_pending: bool:
	get: return is_pending(PRODUCT)

func price_for(product: String) -> String:
	return catalog.get(product, {}).get("price", "")

func is_owned(product: String) -> bool:
	return ownership.get(product, false)

func is_pending(product: String) -> bool:
	return pending.get(product, false)

func can_buy(product: String) -> bool:
	return platform_store != null and not price_for(product).is_empty() and not is_owned(product) and not busy and not is_pending(product)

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
	elif Engine.has_singleton("IOSInAppPurchase"):
		platform_store = Engine.get_singleton("IOSInAppPurchase")
		storekit2 = true
		platform_store.connect("response", _queue_storekit2_response)
		if platform_store.request("setAutoFinish", {"autoFinish": false}) != OK:
			platform_store = null
			storekit2 = false
			store_message.emit("App Store setup unavailable.")
			return
		platform_store.request("startUpdateTask", {})
		platform_store.request("products", {"productIDs": PRODUCTS.duplicate()})
		platform_store.request("proceedUnfinishedTransactions", {})
		platform_store.request("purchasedProducts", {})
	elif Engine.has_singleton("InAppStore"):
		platform_store = Engine.get_singleton("InAppStore")
		platform_store.set_auto_finish_transaction(false)
		platform_store.request_product_info({"product_ids": PackedStringArray(PRODUCTS)})

func _process(_delta: float) -> void:
	if storekit2 or not Engine.has_singleton("InAppStore") or platform_store == null:
		return
	while platform_store.get_pending_event_count() > 0:
		var event: Dictionary = platform_store.pop_pending_event()
		_handle_ios_event(event)

# StoreKit 2 plugin 0.5.0 verifies StoreKit transactions natively.
# Defer callbacks to the game thread; do not log transaction receipts.
func _queue_storekit2_response(response_name: String, data: Dictionary) -> void:
	_handle_storekit2_response.call_deferred(response_name, data.duplicate(true))

func _handle_storekit2_response(response_name: String, data: Dictionary) -> void:
	var result: String = data.get("result", "")
	match response_name:
		"products":
			if result != "success":
				catalog.clear()
				return
			catalog.clear()
			for entry in data.get("products", []):
				var key: String = entry.get("id", "")
				if key in PRODUCTS and not str(entry.get("displayPrice", "")).is_empty():
					catalog[key] = {"price": str(entry.displayPrice)}
		"purchase":
			var product: String = data.get("productID", requested_product)
			var transaction_id: String = str(data.get("transactionID", ""))
			if product not in PRODUCTS:
				return
			if product == requested_product:
				requested_product = ""
				busy = false
			match result:
				"success":
					# Never grant on a missing transaction ID or product ID.
					if transaction_id.is_empty() or data.get("productID", "") != product:
						store_message.emit("App Store confirmation is incomplete.")
						return
					pending.erase(product)
					_set_owned(product, str(data.get("revocationDate", "")).is_empty())
					# Non-consumable ownership is idempotent and saves synchronously.
					if platform_store != null and storekit2:
						platform_store.request("finishTransaction", {"transactionID": transaction_id})
				"pending", "progress":
					pending[product] = true
					store_message.emit("Waiting for App Store approval.")
				"userCancelled", "cancelled", "canceled":
					# A cancelled checkout is not a purchase.
					pass
				_:
					store_message.emit("The App Store did not complete the purchase.")
		"purchasedProducts":
			restoring = false
			# A successful complete snapshot may revoke previously owned products.
			if result == "success" and data.get("productIDs") is Array:
				var owned_ids: Array = data.productIDs
				for key in PRODUCTS:
					_set_owned(key, key in owned_ids)
					if key in owned_ids:
						pending.erase(key)
			else:
				store_message.emit("The App Store could not check purchases.")
		"appStoreSync":
			if result == "success" and platform_store != null and storekit2:
				restoring = platform_store.request("purchasedProducts", {}) == OK
			else:
				restoring = false
				store_message.emit("The App Store could not restore purchases.")
		"finishTransaction":
			if result != "success":
				store_message.emit("The App Store will retry purchase confirmation.")

func _handle_ios_event(event: Dictionary) -> void:
	var result: String = event.get("result", "")
	var product: String = event.get("product_id", "")
	match event.get("type", ""):
		"product_info":
			if result != "ok":
				return
			var ids = event.get("ids", [])
			var prices = event.get("localized_prices", [])
			for key in PRODUCTS:
				var index: int = ids.find(key)
				if index >= 0 and index < prices.size():
					catalog[key] = {"price": str(prices[index])}
		"purchase":
			if product not in PRODUCTS:
				return
			busy = false
			match result:
				"progress":
					busy = true
					pending[product] = true
					store_message.emit("Waiting for App Store approval.")
				"ok":
					pending.erase(product)
					_set_owned(product, true)
					if platform_store != null:
						platform_store.finish_transaction(product)
				"error", "unhandled":
					pending.erase(product)
					store_message.emit("The App Store did not complete the purchase.")
		"restore":
			match result:
				"ok":
					if product in PRODUCTS:
						_set_owned(product, true)
				"completed":
					restoring = false
				"error":
					restoring = false
					store_message.emit("The App Store could not restore purchases.")

func buy(product := PRODUCT) -> void:
	if not can_buy(product):
		return
	busy = true
	if OS.get_name() == "Android":
		var result: Dictionary = platform_store.purchase(product, catalog[product].option, "", false)
		if result.get("response_code", -1) != 0:
			busy = false
			if result.get("response_code") == 7:
				restore()
			else:
				store_message.emit("Google Play could not start the purchase.")
	elif storekit2:
		requested_product = product
		if platform_store.request("purchase", {"productID": product}) != OK:
			requested_product = ""
			busy = false
			store_message.emit("The App Store could not start the purchase.")
	elif platform_store.purchase({"product_id": product}) != OK:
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
	elif storekit2:
		if not restoring:
			restoring = platform_store.request("appStoreSync", {}) == OK
			if not restoring:
				store_message.emit("The App Store could not start purchase restoration.")
	elif not restoring:
		restoring = platform_store.restore_purchases() == OK
		if not restoring:
			store_message.emit("The App Store could not start purchase restoration.")

func refresh_after_resume() -> void:
	if OS.get_name() == "Android" and platform_store != null and not busy:
		restore()
	elif storekit2 and platform_store != null and not busy and not restoring:
		platform_store.request("products", {"productIDs": PRODUCTS.duplicate()})
		platform_store.request("proceedUnfinishedTransactions", {})
		platform_store.request("purchasedProducts", {})

func _android_connected() -> void:
	platform_store.queryProductDetails(PackedStringArray(PRODUCTS), "inapp")
	restore()

func _android_disconnected() -> void:
	catalog.clear()
	busy = false

func _android_error(_code: int, _message: String) -> void:
	_android_disconnected()

func _android_catalog(response: Dictionary) -> void:
	if response.get("response_code") != 0:
		return
	for entry in response.get("product_details", []):
		var product: String = entry.get("product_id", "")
		if product not in PRODUCTS:
			continue
		var options = entry.get("one_time_purchase_offer_details_list")
		if options == null or options.is_empty():
			continue
		for option in options:
			if option.get("offer_id") != null and not str(option.offer_id).is_empty():
				continue
			catalog[product] = {"price": option.get("formatted_price", ""), "option": option.get("purchase_option_id", "")}
			break

func _android_inventory(response: Dictionary) -> void:
	if response.get("response_code") == 0:
		pending.clear()
		var found := _android_accept(response.get("purchases", []))
		for product in PRODUCTS:
			_set_owned(product, found.has(product))

func _android_updated(response: Dictionary) -> void:
	busy = false
	var code: int = response.get("response_code", -1)
	match code:
		0:
			for product in _android_accept(response.get("purchases", [])):
				_set_owned(product, true)
		7:
			restore()
		1:
			pass
		_:
			store_message.emit("Google Play did not complete the purchase.")

func _android_accept(purchases: Array) -> Array[String]:
	var found: Array[String] = []
	for purchase in purchases:
		var products: Array = []
		for product in purchase.get("product_ids", []):
			if product in PRODUCTS:
				products.append(product)
		if products.is_empty():
			continue
		if purchase.get("purchase_state") == 2:
			for product in products:
				pending[product] = true
			store_message.emit("Payment is pending.")
		elif purchase.get("purchase_state") == 1:
			for product in products:
				pending.erase(product)
				found.append(product)
			var token: String = purchase.get("purchase_token", "")
			if not purchase.get("is_acknowledged", false) and not token.is_empty() and platform_store != null:
				platform_store.acknowledgePurchase(token)
	return found

func _android_acknowledged(result: Dictionary) -> void:
	if result.get("response_code") != 0:
		store_message.emit("Google Play will retry purchase confirmation when you restore purchases.")

func _set_owned(product: String, value: bool) -> void:
	if value != is_owned(product):
		ownership[product] = value
		ownership_changed.emit()

