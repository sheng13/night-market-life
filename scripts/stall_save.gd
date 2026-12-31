extends RefCounted

const VERSION := 2
const DEFAULT_PATH := "user://night_market.stage4"
const LEGACY_PATH := "user://night_market.stage3"
const STATE_KEYS := [
	"phase", "night", "cash", "elapsed", "spawn_clock", "arrivals", "next_customer_id",
	"active_orders", "order_queue", "customers", "upgrade_choices", "owned_upgrades",
	"owned_investments", "special_served", "event", "modifiers", "streak", "night_spent",
	"night_revenue", "night_tips", "night_served", "night_missed", "rent_paid",
	"night_investment", "night_special_rewards", "notice", "won",
]
const STAGE_FOUR_KEYS := [
	"unlocked_products", "regular_streaks", "regular_visited", "mission", "night_sales",
	"night_combos", "night_combo_rewards", "night_regular_tips", "night_mission_bonus",
]
const OPTIONAL_FIELDS := ["prep_receipts"]
const ACHIEVEMENTS := {
	"first_sale": "第一筆生意",
	"first_tip": "連續出餐有小費",
	"first_investment": "攤位第一次翻新",
	"all_special": "三位特別的客人",
	"win": "七晚達標",
}

const ARRAY_ITEMS := {
	"customers": TYPE_DICTIONARY, "upgrade_choices": TYPE_DICTIONARY, "order_queue": TYPE_INT,
	"owned_upgrades": TYPE_STRING, "owned_investments": TYPE_STRING, "special_served": TYPE_STRING,
	"unlocked_products": TYPE_STRING,
}
const DICTIONARY_KEYS := ["inventory", "active_orders", "event", "modifiers", "regular_streaks", "mission", "night_sales"]
const NUMBER_KEYS := ["elapsed", "spawn_clock"]
const BOOLEAN_KEYS := ["won", "regular_visited"]
const TEXT_KEYS := ["phase", "notice"]
const PHASES := ["prep", "business", "summary", "upgrade", "victory", "defeat"]

var path: String
var profile := {"best_income": 0, "achievements": [], "special_served": [], "tutorial_done": false}
var saved_run: Dictionary = {}
var recovery_messages := PackedStringArray()


func _init(save_path: String = DEFAULT_PATH) -> void:
	path = save_path
	var primary := _open_existing(path)
	if not primary.is_empty():
		_merge_profile(primary["profile"])
		if _has_game_progress(primary):
			saved_run = primary["run"]
			return
	if path != DEFAULT_PATH:
		return
	var legacy := _open_existing(LEGACY_PATH)
	if legacy.is_empty():
		return
	_merge_profile(legacy["profile"])
	if not _has_game_progress(legacy):
		return
	if not primary.is_empty():
		var backup := _backup_profile_only(path)
		if backup.is_empty():
			recovery_messages.append("第四階段只有紀錄；原檔仍在，備份成功前不會覆寫。")
		else:
			recovery_messages.append("第四階段只有紀錄，原檔已備份為 %s。" % backup.get_file())
	saved_run = legacy["run"]
	recovery_messages.append("已退回讀取第三階段存檔。")


func _has_game_progress(data: Dictionary) -> bool:
	# _read_save has already checked the full snapshot. A saved first night and
	# an explicit victory or defeat both count; a profile-only file does not.
	return not data.get("run", {}).is_empty()


func _backup_profile_only(source: String) -> String:
	var digest := FileAccess.get_sha256(source)
	if digest.is_empty():
		return ""
	var destination := source + ".profile-only-" + digest.left(12)
	if FileAccess.file_exists(destination):
		if FileAccess.get_sha256(destination) == digest:
			return destination
		destination = _unused_path(destination)
	elif DirAccess.dir_exists_absolute(destination):
		destination = _unused_path(destination)
	if DirAccess.copy_absolute(source, destination) != OK or FileAccess.get_sha256(destination) != digest:
		return ""
	return destination


func _open_existing(source: String) -> Dictionary:
	if not FileAccess.file_exists(source):
		return {}
	var data := _read_save(source)
	if data.is_empty():
		_preserve_unreadable(source)
	return data


func _preserve_unreadable(source: String) -> bool:
	var backup := _unused_path(source + ".unreadable")
	if DirAccess.rename_absolute(source, backup) != OK:
		recovery_messages.append("無法讀取或改名 %s，原檔已保留。" % source.get_file())
		return false
	recovery_messages.append("無法讀取 %s，已保留為 %s。" % [source.get_file(), backup.get_file()])
	return true


func _unused_path(prefix: String) -> String:
	var base := "%s-%d" % [prefix, int(Time.get_unix_time_from_system())]
	var candidate := base
	var suffix := 1
	while FileAccess.file_exists(candidate) or DirAccess.dir_exists_absolute(candidate):
		candidate = "%s-%d" % [base, suffix]
		suffix += 1
	return candidate


func _read_save(source: String) -> Dictionary:
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null or file.get_length() < 8 or file.get_length() > 1000000:
		return {}
	var value: Variant = file.get_var(false)
	if file.get_error() != OK or file.get_position() != file.get_length():
		return {}
	if not value is Dictionary or value.get("version") not in [1, VERSION]:
		return {}
	if not value.get("profile") is Dictionary or not value.get("run") is Dictionary:
		return {}
	var run: Dictionary = value["run"]
	if not run.is_empty() and not _valid_run(run, int(value["version"])):
		return {}
	return value


func _valid_run(run: Dictionary, version: int) -> bool:
	var required := STATE_KEYS + ["rng_state", "inventory"]
	if version == VERSION:
		required += STAGE_FOUR_KEYS
	for key in required:
		if not run.has(key) or not _valid_field(key, run[key]):
			return false
	if run["phase"] not in PHASES or int(run["night"]) < 1 or int(run["night"]) > 7 or int(run["cash"]) < 0:
		return false
	if run.has("prep_receipts"):
		if not run["prep_receipts"] is Dictionary:
			return false
		var paid := 0
		for id in run["prep_receipts"]:
			var receipt: Variant = run["prep_receipts"][id]
			if not receipt is Dictionary or not receipt.get("units") is int or not receipt.get("paid") is int:
				return false
			var stock: Variant = run["inventory"].get(id)
			if not stock is Dictionary or not stock.get("stock") is int:
				return false
			if receipt["units"] <= 0 or receipt["units"] > stock["stock"] or receipt["paid"] <= 0:
				return false
			paid += receipt["paid"]
		if paid > run["night_spent"] or (paid > 0 and run["phase"] != "prep"):
			return false
	for item in run["inventory"].values():
		if not item is Dictionary or not item.get("stock") is int or not item.get("price") is int:
			return false
		if item["stock"] < 0 or item["price"] < 5:
			return false
	for customer in run["customers"]:
		if not customer.get("id") is int or not customer.get("product_id") is String or not customer.get("name") is String:
			return false
		if not customer.get("budget") is int or not _is_number(customer.get("patience")):
			return false
	for order in run["active_orders"].values():
		if not order is Dictionary or not _is_number(order.get("remaining")) or not _is_number(order.get("duration")):
			return false
		if not order.get("slot") is int or not order.get("product") is String or order["duration"] <= 0:
			return false
	return true


func _valid_field(key: String, value: Variant) -> bool:
	if ARRAY_ITEMS.has(key):
		if not value is Array:
			return false
		for item in value:
			if typeof(item) != int(ARRAY_ITEMS[key]):
				return false
		return true
	if key in DICTIONARY_KEYS:
		return value is Dictionary
	if key in NUMBER_KEYS:
		return _is_number(value)
	if key in BOOLEAN_KEYS:
		return value is bool
	if key in TEXT_KEYS:
		return value is String
	return value is int


func _is_number(value: Variant) -> bool:
	return (value is float and is_finite(value)) or value is int


func _merge_profile(incoming: Dictionary) -> void:
	var income: Variant = incoming.get("best_income")
	if income is int:
		profile["best_income"] = maxi(int(profile["best_income"]), income)
	for key in ["achievements", "special_served"]:
		var items: Variant = incoming.get(key)
		if items is Array:
			for item in items:
				if item is String and item not in profile[key]:
					profile[key].append(item)
	if incoming.get("tutorial_done") == true:
		profile["tutorial_done"] = true
	if profile["special_served"].size() >= 3:
		_unlock("all_special")


func restore(game: RefCounted) -> void:
	for key in STATE_KEYS + STAGE_FOUR_KEYS + OPTIONAL_FIELDS:
		if not saved_run.has(key):
			continue
		if ARRAY_ITEMS.has(key):
			var target: Array = game.get(key)
			target.assign(saved_run[key])
		else:
			game.set(key, saved_run[key])
	game.rng.state = int(saved_run["rng_state"])
	if not saved_run.has("mission"):
		game._pick_mission()
		game.regular_visited = game.arrivals > int(game.config["regular_arrival_index"])
	game.restore_unlocked_products(saved_run["inventory"])
	for product in game.products:
		var item: Dictionary = saved_run["inventory"].get(product["id"], {})
		product["stock"] = int(item.get("stock", 0))
		product["price"] = int(item.get("price", product["default_price"]))


func observe(game: RefCounted) -> void:
	if game.phase in ["summary", "upgrade", "victory", "defeat"]:
		profile["best_income"] = maxi(int(profile["best_income"]), game.night_revenue + game.night_tips + game.night_special_rewards + game.night_combo_rewards + game.night_regular_tips + game.night_mission_bonus)
	if game.night_served > 0:
		_unlock("first_sale")
	if game.night_tips > 0:
		_unlock("first_tip")
	if not game.owned_investments.is_empty():
		_unlock("first_investment")
	for id in game.special_served:
		if id not in profile["special_served"]:
			profile["special_served"].append(id)
	if profile["special_served"].size() >= 3:
		_unlock("all_special")
	if game.won:
		_unlock("win")


func _unlock(id: String) -> void:
	if id not in profile["achievements"]:
		profile["achievements"].append(id)


func write(game: RefCounted) -> bool:
	observe(game)
	var run := {"rng_state": game.rng.state, "inventory": {}}
	for key in STATE_KEYS + STAGE_FOUR_KEYS + OPTIONAL_FIELDS:
		run[key] = game.get(key)
	for product in game.products:
		run["inventory"][product["id"]] = {"stock": product["stock"], "price": product["price"]}
	var payload := {"version": VERSION, "profile": profile, "run": run}
	var temp := _unused_path(path + ".writing")
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_var(payload)
	file.flush()
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or _read_save(temp) != payload:
		return false
	# Preserve the old bytes before replacing a corrupt or profile-only save.
	if FileAccess.file_exists(path):
		var existing := _read_save(path)
		if existing.is_empty():
			if not _preserve_unreadable(path):
				return false
		elif not _has_game_progress(existing) and _backup_profile_only(path).is_empty():
			return false
	if DirAccess.rename_absolute(temp, path) != OK:
		return false
	saved_run = run.duplicate(true)
	return true
