extends Node

signal reward_earned
signal ad_finished
signal status_changed(message: String)

const API := "res://addons/admob/gdscript/src/api/"

var ad_unit := ""
var rewarded_ad
var showing := false
var earned := false
var loading := false

func _ready() -> void:
	if OS.get_name() not in ["Android", "iOS"]:
		return
	var platform := OS.get_name().to_lower()
	ad_unit = str(ProjectSettings.get_setting("nestoria/ads/rewarded_%s" % platform, "")).strip_edges()
	if ad_unit.is_empty() or not ResourceLoader.exists(API + "MobileAds.gd"):
		return
	var initialization = load(API + "listeners/OnInitializationCompleteListener.gd").new()
	initialization.on_initialization_complete = func(_status): load_rewarded()
	load(API + "MobileAds.gd").initialize(initialization)

func load_rewarded() -> void:
	if loading or rewarded_ad != null or ad_unit.is_empty() or not is_inside_tree():
		return
	loading = true
	var callbacks = load(API + "listeners/RewardedAdLoadCallback.gd").new()
	callbacks.on_ad_loaded = func(ad):
		rewarded_ad = ad
		loading = false
	callbacks.on_ad_failed_to_load = func(_error):
		loading = false
		if is_inside_tree():
			get_tree().create_timer(45).timeout.connect(load_rewarded, CONNECT_ONE_SHOT)
	var request = load(API + "core/AdRequest.gd").new()
	load(API + "RewardedAdLoader.gd").new().load(ad_unit, request, callbacks)

func is_available() -> bool:
	return rewarded_ad != null and not showing

func watch() -> void:
	if not is_available():
		return
	showing = true
	earned = false
	var screen = load(API + "listeners/FullScreenContentCallback.gd").new()
	screen.on_ad_dismissed_full_screen_content = _finish
	screen.on_ad_failed_to_show_full_screen_content = func(_error):
		status_changed.emit("The ad could not play. Try again later.")
		_finish()
	rewarded_ad.full_screen_content_callback = screen
	var listener = load(API + "listeners/OnUserEarnedRewardListener.gd").new()
	listener.on_user_earned_reward = func(_reward): _reward_earned()
	rewarded_ad.show(listener)

func _reward_earned() -> void:
	if showing and not earned:
		earned = true
		reward_earned.emit()

func _finish() -> void:
	showing = false
	ad_finished.emit()
	if rewarded_ad != null:
		rewarded_ad.destroy()
		rewarded_ad = null
	load_rewarded()
