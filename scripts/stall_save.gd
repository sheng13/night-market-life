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
const ACHIEVEMENTS := {
	"first_sale": "第一筆生意",
	"first_tip": "連續出餐有小費",
	"first_investment": "攤位第一次翻新",
	"all_special": "三位特別的客人",
	"win": "七晚達標",
}

var path: String
var profile := {"best_income": 0, "achievements": [], "special_served": [], "tutorial_done": false}
var saved_run: Dictionary = {}
var load_failed := false


func _init(save_path: String = DEFAULT_PATH) -> void:
	path = save_path
	var source := path
	if path == DEFAULT_PATH and not FileAccess.file_exists(path):
		source = LEGACY_PATH
	if not FileAccess.file_exists(source):
		return
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null or file.get_length() > 1000000:
		load_failed = true
		return
	var data: Variant = file.get_var(false)
	if not data is Dictionary or data.get("version") not in [1, VERSION] or not data.get("profile") is Dictionary or not data.get("run") is Dictionary:
		load_failed = true
		return
	for key in profile:
		if data["profile"].has(key) and typeof(data["profile"][key]) == typeof(profile[key]):
			profile[key] = data["profile"][key]
	var candidate: Dictionary = data["run"]
	if not candidate.is_empty():
		var required := STATE_KEYS + ["rng_state", "inventory"]
		if data["version"] == VERSION:
			required += STAGE_FOUR_KEYS
		for key in required:
			if not candidate.has(key):
				load_failed = true
				return
		if not candidate["inventory"] is Dictionary or not candidate["phase"] in ["prep", "business", "summary", "upgrade", "victory", "defeat"]:
			load_failed = true
			return
		saved_run = candidate


func restore(game: RefCounted) -> void:
	for key in STATE_KEYS + STAGE_FOUR_KEYS:
		if saved_run.has(key):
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


func write(game: RefCounted = null) -> bool:
	var run: Dictionary = saved_run
	if game != null:
		observe(game)
		run = {"rng_state": game.rng.state, "inventory": {}}
		for key in STATE_KEYS + STAGE_FOUR_KEYS:
			run[key] = game.get(key)
		for product in game.products:
			run["inventory"][product["id"]] = {"stock": product["stock"], "price": product["price"]}
	var temp := path + ".writing"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_var({"version": VERSION, "profile": profile, "run": run})
	file.flush()
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or DirAccess.rename_absolute(temp, path) != OK:
		return false
	saved_run = run.duplicate(true)
	load_failed = false
	return true
