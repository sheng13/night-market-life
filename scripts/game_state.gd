extends RefCounted

signal changed
signal order_started(customer_id: int)
signal order_completed(customer_id: int, product_id: String, paid: int)
signal customer_left(customer_id: int)
signal victory

var rng := RandomNumberGenerator.new()
var config: Dictionary = {}
var products: Array[Dictionary] = []
var customer_types: Array[Dictionary] = []
var regulars: Array = []
var combos: Array = []
var missions: Array = []
var locked_products: Dictionary = {}
var unlocked_products: Array[String] = []
var regular_streaks: Dictionary = {}
var regular_visited := false
var mission: Dictionary = {}
var night_sales: Dictionary = {}
var night_combos := 0
var night_combo_rewards := 0
var night_regular_tips := 0
var night_mission_bonus := 0
var investments: Array[Dictionary] = []
var special_types: Array[Dictionary] = []
var owned_investments: Array[String] = []
var special_served: Array[String] = []
var night_investment := 0
var night_special_rewards := 0
var events: Array[Dictionary] = []
var upgrades: Array[Dictionary] = []
var customers: Array[Dictionary] = []
var upgrade_choices: Array[Dictionary] = []
var owned_upgrades: Array[String] = []
var event: Dictionary = {}
var modifiers := {
	"service_multiplier": 1.0,
	"arrival_multiplier": 1.0,
	"cost_multiplier": 1.0,
	"patience_bonus": 0,
	"tip_bonus": 0
}
var phase := "prep"
var night := 1
var cash := 0
var elapsed := 0.0
var spawn_clock := 0.0
var arrivals := 0
var next_customer_id := 1
var active_orders: Dictionary = {}
var order_queue: Array[int] = []
var streak := 0
var night_spent := 0
var prep_receipts: Dictionary = {}
var night_revenue := 0
var night_tips := 0
var night_served := 0
var night_missed := 0
var rent_paid := 0
var notice := ""
var won := false


func _init(seed_value: int = -1) -> void:
	if seed_value < 0:
		rng.randomize()
	else:
		rng.seed = seed_value
	config = _read_object("res://data/balance.json")
	for entry in _read_entries("res://data/products.json", "products"):
		if entry.get("locked", false):
			locked_products[entry["id"]] = entry
		else:
			_add_product(entry)
	for entry in _read_entries("res://data/customers.json", "customers"):
		customer_types.append(entry)
	for entry in _read_entries("res://data/special_customers.json", "customers"):
		special_types.append(entry)
	for entry in _read_entries("res://data/investments.json", "investments"):
		investments.append(entry)
	for entry in _read_entries("res://data/events.json", "events"):
		events.append(entry)
	for entry in _read_entries("res://data/upgrades.json", "upgrades"):
		upgrades.append(entry)
	regulars = _read_entries("res://data/regulars.json", "regulars")
	combos = _read_entries("res://data/combos.json", "combos")
	missions = _read_entries("res://data/missions.json", "missions")
	cash = int(config.get("starting_cash", 220))
	_pick_mission()
	_choose_event()


func _read_object(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("無法讀取資料：" + path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("資料格式錯誤：" + path)
		return {}
	return parsed


func _read_entries(path: String, key: String) -> Array:
	var data := _read_object(path)
	if typeof(data.get(key)) != TYPE_ARRAY:
		push_error("資料欄位錯誤：" + path)
		return []
	return data[key]


func _choose_event() -> void:
	if events.is_empty():
		return
	event = events[rng.randi_range(0, events.size() - 1)]
	notice = "第 %d 晚事件：%s。%s" % [night, event["name"], event["description"]]
	changed.emit()


func current_cost(product_index: int) -> int:
	var multiplier := float(event.get("cost_multiplier", 1.0)) * float(modifiers["cost_multiplier"])
	if products[product_index].get("cold", false):
		multiplier *= float(investment_effect("fridge", "cold_cost_multiplier", 1.0))
	return maxi(1, ceili(int(products[product_index]["cost"]) * multiplier))


func buy(product_index: int, count: int) -> bool:
	if phase != "prep" or product_index < 0 or product_index >= products.size() or (count != 1 and count != 5):
		return false
	var total := current_cost(product_index) * count
	if total_stock() + count > storage_capacity():
		notice = "庫存容量不足，無法進貨 %d 份。" % count
		changed.emit()
		return false
	if cash < total:
		notice = "現金不足，無法進貨 %d 份。" % count
		changed.emit()
		return false
	var product: Dictionary = products[product_index]
	cash -= total
	night_spent += total
	product["stock"] = int(product["stock"]) + count
	products[product_index] = product
	var receipt: Dictionary = prep_receipts.get(product["id"], {"units": 0, "paid": 0})
	receipt["units"] += count
	receipt["paid"] += total
	prep_receipts[product["id"]] = receipt
	notice = "已進貨 %s %d 份，花費 %d 元。" % [product["name"], count, total]
	changed.emit()
	return true


func cash_after_rent() -> int:
	return maxi(0, cash - int(config["night_rent"]))


func needs_purchase_confirmation(index: int, count: int) -> bool:
	if phase != "prep" or index < 0 or index >= products.size() or count not in [1, 5]:
		return false
	var price := current_cost(index) * count
	return total_stock() + count <= storage_capacity() and cash >= price and cash - price < int(config["night_rent"])


func refund(index: int) -> bool:
	if phase != "prep" or index < 0 or index >= products.size():
		return false
	var product: Dictionary = products[index]
	var receipt: Dictionary = prep_receipts.get(product["id"], {})
	if receipt.is_empty():
		return false
	var units := int(receipt["units"])
	var paid := int(receipt["paid"])
	if units <= 0 or units > int(product["stock"]) or paid <= 0 or paid > night_spent:
		return false
	product["stock"] = int(product["stock"]) - units
	cash += paid
	night_spent -= paid
	prep_receipts.erase(product["id"])
	notice = "已退回%s %d 份，全額退款 %d 元。" % [product["name"], units, paid]
	changed.emit()
	return true


func change_price(product_index: int, difference: int) -> void:
	if phase != "prep" or product_index < 0 or product_index >= products.size():
		return
	var product: Dictionary = products[product_index]
	product["price"] = maxi(5, int(product["price"]) + difference)
	products[product_index] = product
	notice = "%s售價設為 %d 元。" % [product["name"], product["price"]]
	changed.emit()


func start_business() -> void:
	if phase != "prep":
		return
	prep_receipts.clear()
	if cash <= 0 and total_stock() == 0:
		phase = "defeat"
		notice = "資金與庫存都已歸零，遊戲結束。"
	else:
		phase = "business"
		elapsed = 0.0
		spawn_clock = 0.0
		_spawn_customer()
		notice = "客人上門了！點擊「出餐」開始製作。"
	changed.emit()


func investment_effect(id: String, key: String, fallback: Variant) -> Variant:
	if id in owned_investments:
		for investment in investments:
			if investment["id"] == id:
				return investment.get(key, fallback)
	return fallback


func buy_investment(id: String) -> bool:
	if phase != "prep" or id in owned_investments:
		return false
	for investment in investments:
		if investment["id"] == id and cash >= int(investment["cost"]):
			var cost := int(investment["cost"])
			cash -= cost
			night_investment += cost
			owned_investments.append(id)
			notice = "已投資%s，花費 %d 元。" % [investment["name"], cost]
			changed.emit()
			return true
	return false


func storage_capacity() -> int:
	return int(config["storage_capacity"]) + int(investment_effect("fridge", "capacity_bonus", 0))


func station_count() -> int:
	return 1 + int(investment_effect("stove", "extra_stations", 0))


func max_customers() -> int:
	return int(config["max_customers"]) + int(investment_effect("decor", "extra_customers", 0))


func customer_interval() -> float:
	return float(config["customer_interval"]) * float(event.get("arrival_multiplier", 1.0)) * float(modifiers["arrival_multiplier"]) * float(investment_effect("decor", "arrival_multiplier", 1.0))


func service_seconds(index: int) -> float:
	var multiplier := float(event.get("service_multiplier", 1.0)) * float(modifiers["service_multiplier"])
	if products[index].get("cold", false):
		multiplier *= float(investment_effect("fridge", "cold_service_multiplier", 1.0))
	return float(products[index]["prepare_seconds"]) * multiplier


func budget_forecast() -> Vector2i:
	var result := Vector2i(-1, -1)
	var cumulative := 0.0
	var largest := 0
	for kind in customer_types:
		largest = maxi(largest, int(kind["budget_max"]))
	for amount in range(largest + 1):
		for kind in customer_types:
			var smallest := int(kind["budget_min"])
			var highest := int(kind["budget_max"])
			if amount >= smallest and amount <= highest:
				cumulative += 1.0 / float(customer_types.size() * (highest - smallest + 1))
		if result.x < 0 and cumulative >= 0.1:
			result.x = amount
		if cumulative >= 0.9:
			result.y = amount
			break
	var bonus := int(event.get("budget_bonus", 0))
	return result + Vector2i(bonus, bonus)


# Estimate demand from the same preferences and order mixes used by the spawn rules.
func demand_forecast() -> Dictionary:
	var scores := {}
	for product in products:
		scores[product["id"]] = 0.0
	if products.is_empty() or customer_types.is_empty():
		return scores
	var expected_visits := mini(max_customers(), ceili(float(config["night_seconds"]) / customer_interval()))
	var regular_visits := 1.0 if not regulars.is_empty() and expected_visits > int(config["regular_arrival_index"]) else 0.0
	var special_share := 0.0
	if night >= int(config["special_from_night"]) and not special_types.is_empty():
		special_share = float(config["special_chance"]) + float(investment_effect("decor", "special_bonus", 0.0))
	var other_visits := float(expected_visits) - regular_visits
	var special_visits := other_visits * special_share
	var ordinary_visits := other_visits - special_visits
	var combo_visits := ordinary_visits * float(config["combo_chance"]) if not combos.is_empty() else 0.0
	for kind in customer_types:
		_add_customer_demand(scores, kind, (ordinary_visits - combo_visits) / customer_types.size(), false)
	for kind in special_types:
		_add_customer_demand(scores, kind, special_visits / special_types.size(), true)
	if regular_visits > 0.0:
		_add_customer_demand(scores, regulars[(night - 1) % regulars.size()], regular_visits, true)
	for combo in combos:
		var price := 0
		var valid := true
		for id in combo["items"]:
			var index := product_index(id)
			if index < 0:
				valid = false
				break
			price += int(products[index]["price"])
		if valid:
			var ready := _affordable_share(combo, price)
			for id in combo["items"]:
				scores[id] += combo_visits * ready / combos.size()
	return scores


func _add_customer_demand(scores: Dictionary, kind: Dictionary, visits: float, prefer_only: bool) -> void:
	var favorites: Array = kind["preferred_products"]
	var preferred_share := (1.0 if prefer_only else 0.7) if not favorites.is_empty() else 0.0
	var quantity := int(kind.get("quantity", 1))
	for index in products.size():
		var product: Dictionary = products[index]
		var weight := (1.0 - preferred_share) / products.size()
		if product["id"] in favorites:
			weight += preferred_share / favorites.size()
		var available_time := float(kind["patience_max"]) + float(modifiers["patience_bonus"])
		if available_time >= service_seconds(index) * float(kind.get("service_multiplier", 1.0)):
			scores[product["id"]] += visits * weight * quantity * _affordable_share(kind, int(product["price"]) * quantity)


func _affordable_share(kind: Dictionary, price: int) -> float:
	var bonus := int(event.get("budget_bonus", 0))
	var low := int(kind["budget_min"]) + bonus
	var high := int(kind["budget_max"]) + bonus
	return clampf(float(high - maxi(low, price) + 1) / float(high - low + 1), 0.0, 1.0)


func tick(delta: float) -> void:
	if phase != "business":
		return
	var remaining_night := maxf(0.0, float(config["night_seconds"]) - elapsed)
	var step := minf(delta, remaining_night)
	var previous_arrivals := arrivals
	var previous_missed := night_missed
	var previous_served := night_served
	elapsed += step
	spawn_clock += step
	for customer_id in active_orders.keys():
		var order: Dictionary = active_orders[customer_id]
		var customer := find_customer(int(customer_id))
		var remaining := float(order["remaining"])
		if remaining <= step and remaining <= float(customer.get("patience", 0.0)):
			_complete_order(int(customer_id), float(customer["patience"]) - remaining)
		else:
			order["remaining"] = maxf(0.0, remaining - step)
	for index in range(customers.size() - 1, -1, -1):
		var customer: Dictionary = customers[index]
		customer["patience"] = float(customer["patience"]) - step
		if float(customer["patience"]) <= 0.0:
			var id := int(customer["id"])
			customer_left.emit(id)
			_break_regular_streak(customer)
			customers.remove_at(index)
			night_missed += 1
			streak = 0
			order_queue.erase(id)
			active_orders.erase(id)
			notice = "%s等太久離開，連續出餐中斷。" % customer["name"]
	if elapsed >= float(config["night_seconds"]):
		finish_night()
		return
	_start_next_orders()
	if spawn_clock >= customer_interval() and arrivals < max_customers():
		spawn_clock -= customer_interval()
		_spawn_customer()
	if night_served != previous_served or arrivals != previous_arrivals or night_missed != previous_missed:
		changed.emit()


func _spawn_customer(ordinary_only := false) -> void:
	if customer_types.is_empty() or products.is_empty() or arrivals >= max_customers():
		return
	var kind: Dictionary = customer_types[rng.randi_range(0, customer_types.size() - 1)]
	var special := false
	var regular := false
	if not ordinary_only:
		regular = not regular_visited and not regulars.is_empty() and arrivals >= int(config["regular_arrival_index"])
		if regular:
			kind = regulars[(night - 1) % regulars.size()]
			regular_visited = true
		else:
			var special_chance := float(config["special_chance"]) + float(investment_effect("decor", "special_bonus", 0.0))
			special = not special_types.is_empty() and night >= int(config["special_from_night"]) and rng.randf() < special_chance
			if special:
				kind = special_types[rng.randi_range(0, special_types.size() - 1)]
	var preferred: Array = kind["preferred_products"]
	var product_id: String
	if (special or regular or rng.randf() < 0.7) and not preferred.is_empty():
		product_id = str(preferred[rng.randi_range(0, preferred.size() - 1)])
	else:
		product_id = str(products[rng.randi_range(0, products.size() - 1)]["id"])
	var budget_bonus := int(event.get("budget_bonus", 0))
	var customer := {
		"id": next_customer_id,
		"name": str(kind["name"]),
		"type_id": str(kind["id"]),
		"portrait": str(kind.get("portrait", kind["id"])),
		"product_id": product_id,
		"budget": rng.randi_range(int(kind["budget_min"]), int(kind["budget_max"])) + budget_bonus,
		"patience": float(rng.randi_range(int(kind["patience_min"]), int(kind["patience_max"])) + int(modifiers["patience_bonus"])),
		"quantity": int(kind.get("quantity", 1)),
		"rule": str(kind.get("rule", "")),
		"service_multiplier": float(kind.get("service_multiplier", 1.0)),
		"reward": int(kind.get("reward", 0)),
		"reward_min_patience": float(kind.get("reward_min_patience", 0)),
		"referral": bool(kind.get("referral", false)),
	}
	if regular:
		customer["regular_id"] = kind["id"]
		var unlock: String = str(kind.get("unlock_product", ""))
		var reward_text := "解鎖%s" % locked_products[unlock]["name"] if locked_products.has(unlock) and unlock not in unlocked_products else "小費 +%d 元" % kind["tip"]
		customer["rule"] = "熟客｜連續成功 %d／%d 次｜達標%s" % [int(regular_streaks.get(kind["id"], 0)), int(kind["visits_for_reward"]), reward_text]
	elif not ordinary_only and not special and not combos.is_empty() and rng.randf() < float(config["combo_chance"]):
		var combo: Dictionary = combos[rng.randi_range(0, combos.size() - 1)]
		customer["product_id"] = str(combo["items"][0])
		customer["side_product_id"] = str(combo["items"][1])
		customer["combo_name"] = combo["name"]
		customer["combo_bonus"] = int(combo["reward"])
		customer["service_multiplier"] = float(combo["service_multiplier"])
		customer["budget"] = rng.randi_range(int(combo["budget_min"]), int(combo["budget_max"])) + budget_bonus
		customer["patience"] = float(customer["patience"]) + 4.0
		customer["rule"] = "套餐｜備齊兩樣並成功出餐，獎勵 +%d 元" % combo["reward"]
	customers.append(customer)
	next_customer_id += 1
	arrivals += 1


func find_customer(id: int) -> Dictionary:
	for customer in customers:
		if int(customer["id"]) == id:
			return customer
	return {}


func product_index(product_id: String) -> int:
	for index in products.size():
		if str(products[index]["id"]) == product_id:
			return index
	return -1


func order_items(customer: Dictionary) -> Dictionary:
	var items := {str(customer["product_id"]): int(customer.get("quantity", 1))}
	var side := str(customer.get("side_product_id", ""))
	if not side.is_empty():
		items[side] = int(items.get(side, 0)) + 1
	return items


func order_total(customer: Dictionary) -> int:
	var total := 0
	var items := order_items(customer)
	for id in items:
		var index := product_index(id)
		if index >= 0:
			total += int(products[index]["price"]) * int(items[id])
	return total


func order_title(customer: Dictionary) -> String:
	if customer.has("combo_name"):
		return str(customer["combo_name"])
	var index := product_index(str(customer["product_id"]))
	return str(products[index]["name"]) if index >= 0 else "未上架商品"


func available_stock(index: int) -> int:
	var product: Dictionary = products[index]
	var available := int(product["stock"])
	for customer in customers:
		var id := int(customer["id"])
		if active_orders.has(id) or id in order_queue:
			available -= int(order_items(customer).get(product["id"], 0))
	return available


func serve_block_reason(customer: Dictionary) -> String:
	var id := int(customer["id"])
	if active_orders.has(id):
		return "製作中"
	if id in order_queue:
		return "已接單・等候製作"
	var items := order_items(customer)
	var reasons := PackedStringArray()
	for item in items:
		var index := product_index(item)
		if index < 0:
			return "商品無法供應"
		if available_stock(index) < int(items[item]):
			var reason := "庫存不足" if int(products[index]["stock"]) < int(items[item]) else "庫存已預留"
			if reason not in reasons:
				reasons.append(reason)
	if order_total(customer) > int(customer["budget"]):
		reasons.append("超過預算")
	return "／".join(reasons)


func serve(customer_id: int) -> bool:
	if phase != "business":
		return false
	var customer := find_customer(customer_id)
	if customer.is_empty() or not serve_block_reason(customer).is_empty():
		return false
	order_queue.append(customer_id)
	_start_next_orders()
	if not active_orders.has(customer_id):
		notice = "已接受%s的訂單，等候製作。" % customer["name"]
	changed.emit()
	return true


func _start_next_orders() -> void:
	while active_orders.size() < station_count() and not order_queue.is_empty():
		var customer_id: int = order_queue.pop_front()
		var customer := find_customer(customer_id)
		if customer.is_empty():
			continue
		var duration := 0.0
		for item in order_items(customer):
			duration += service_seconds(product_index(item))
		duration *= float(customer.get("service_multiplier", 1.0))
		var dish := order_title(customer)
		var slot := 0
		for order in active_orders.values():
			if int(order["slot"]) == 0:
				slot = 1
		active_orders[customer_id] = {"remaining": duration, "duration": duration, "slot": slot, "product": dish}
		order_started.emit(customer_id)
		notice = "正在製作%s，約需 %.1f 秒。" % [dish, duration]


func _complete_order(id: int, patience_left: float) -> void:
	var customer := find_customer(id)
	var price := order_total(customer)
	var dish := order_title(customer)
	var items := order_items(customer)
	for item in items:
		var product: Dictionary = products[product_index(item)]
		product["stock"] = int(product["stock"]) - int(items[item])
		night_sales[item] = int(night_sales.get(item, 0)) + int(items[item])
	night_revenue += price
	night_served += 1
	streak += 1
	var tip := 0
	if streak % int(config["streak_for_tip"]) == 0:
		tip = int(config["base_tip"]) + int(modifiers["tip_bonus"])
		night_tips += tip
	var reward := int(customer.get("reward", 0)) if patience_left >= float(customer.get("reward_min_patience", 0)) else 0
	night_special_rewards += reward
	if int(customer.get("reward", 0)) > 0 and str(customer["type_id"]) not in special_served:
		special_served.append(str(customer["type_id"]))
	var combo_bonus := int(customer.get("combo_bonus", 0))
	if customer.has("combo_name"):
		night_combos += 1
		night_combo_rewards += combo_bonus
	var regular_reward := _reward_regular(customer)
	var extra: int = tip + reward + combo_bonus + int(regular_reward["tip"])
	cash += price + extra
	order_completed.emit(id, str(customer["product_id"]), price + extra)
	customers.erase(customer)
	active_orders.erase(id)
	if customer.get("referral", false):
		_spawn_customer(true)
	notice = "賣出%s，收入 %d 元。" % [dish, price]
	if extra > 0:
		notice += " 獎勵與小費 +%d 元。" % extra
	if not str(regular_reward["unlock"]).is_empty():
		notice += " 熟客解鎖%s，下晚開始進貨！" % regular_reward["unlock"]


func _break_regular_streak(customer: Dictionary) -> void:
	if customer.has("regular_id"):
		regular_streaks[customer["regular_id"]] = 0


func _reward_regular(customer: Dictionary) -> Dictionary:
	var reward := {"tip": 0, "unlock": ""}
	if not customer.has("regular_id"):
		return reward
	var id := str(customer["regular_id"])
	for regular in regulars:
		if regular["id"] != id:
			continue
		var served := int(regular_streaks.get(id, 0)) + 1
		var threshold := int(regular["visits_for_reward"])
		regular_streaks[id] = served % threshold
		if served >= threshold:
			var unlock_id := str(regular.get("unlock_product", ""))
			if locked_products.has(unlock_id) and unlock_id not in unlocked_products:
				unlocked_products.append(unlock_id)
				reward["unlock"] = locked_products[unlock_id]["name"]
			else:
				reward["tip"] = int(regular["tip"])
				night_regular_tips += int(reward["tip"])
		break
	return reward


func _add_product(entry: Dictionary) -> void:
	var product := entry.duplicate(true)
	product["stock"] = 0
	product["price"] = int(product["default_price"])
	products.append(product)


func restore_unlocked_products(inventory: Dictionary = {}) -> void:
	for id in unlocked_products:
		if locked_products.has(id) and product_index(id) < 0 and (phase == "prep" or inventory.has(id)):
			_add_product(locked_products[id])


func _pick_mission() -> void:
	if not missions.is_empty():
		mission = missions[rng.randi_range(0, missions.size() - 1)]


func mission_progress() -> int:
	match mission.get("type", ""):
		"product": return int(night_sales.get(mission["item"], 0))
		"combos": return night_combos
		"perfect": return night_served
	var units := 0
	for count in night_sales.values():
		units += int(count)
	return units


func mission_text(show_progress := false) -> String:
	if mission.is_empty():
		return ""
	var target := int(mission["target"])
	var detail: String
	match mission["type"]:
		"product": detail = "賣出 %d 份%s" % [target, products[product_index(mission["item"])]["name"]]
		"combos": detail = "完成 %d 組套餐" % target
		"perfect": detail = "營業到打烊，至少服務 %d 人，無客人離開" % target
		_: detail = "賣出 %d 份餐點" % target
	if show_progress:
		detail += "（%d／%d）" % [mini(target, mission_progress()), target]
		if mission["type"] == "perfect" and night_missed > 0:
			detail += "・本晚未達成"
	return "今晚任務｜%s｜獎金 %d 元" % [detail, mission["bonus"]]


func _settle_mission() -> void:
	if mission.is_empty() or mission_progress() < int(mission["target"]):
		return
	if mission["type"] == "perfect" and (night_missed > 0 or elapsed < float(config["night_seconds"])):
		return
	night_mission_bonus = int(mission["bonus"])
	cash += night_mission_bonus


func finish_night() -> void:
	if phase != "business":
		return
	night_missed += customers.size()
	for customer in customers:
		_break_regular_streak(customer)
	_settle_mission()
	customers.clear()
	order_queue.clear()
	active_orders.clear()
	streak = 0
	var settled_cash := cash_after_rent()
	rent_paid = cash - settled_cash
	cash = settled_cash
	if cash == 0 and total_stock() == 0:
		phase = "defeat"
		notice = "資金與庫存都已歸零，遊戲結束。"
	elif night >= int(config["total_nights"]):
		won = cash >= int(config["target_cash"])
		phase = "victory" if won else "defeat"
		if won:
			victory.emit()
		notice = "達成目標，夜市經營成功！" if won else "第七晚未達目標，挑戰失敗。"
	else:
		phase = "summary"
		notice = "第 %d 晚結束，結算後選擇一項升級。" % night
	changed.emit()


func show_upgrades() -> void:
	if phase != "summary":
		return
	upgrade_choices.clear()
	var pool: Array[Dictionary] = upgrades.duplicate()
	for choice_index in mini(3, pool.size()):
		var index := rng.randi_range(0, pool.size() - 1)
		upgrade_choices.append(pool[index])
		pool.remove_at(index)
	phase = "upgrade"
	notice = "從三項升級中選一項，效果會延續至第七晚。"
	changed.emit()


func choose_upgrade(upgrade_id: String) -> bool:
	if phase != "upgrade":
		return false
	for upgrade in upgrade_choices:
		if str(upgrade["id"]) != upgrade_id:
			continue
		var effect := str(upgrade["effect"])
		if effect.ends_with("_multiplier"):
			modifiers[effect] = float(modifiers[effect]) * float(upgrade["value"])
		else:
			modifiers[effect] = int(modifiers[effect]) + int(upgrade["value"])
		owned_upgrades.append(str(upgrade["name"]))
		night += 1
		phase = "prep"
		elapsed = 0.0
		spawn_clock = 0.0
		arrivals = 0
		night_spent = 0
		night_investment = 0
		night_special_rewards = 0
		night_revenue = 0
		night_tips = 0
		night_served = 0
		night_missed = 0
		night_sales.clear()
		night_combos = 0
		night_combo_rewards = 0
		night_regular_tips = 0
		night_mission_bonus = 0
		regular_visited = false
		restore_unlocked_products()
		_pick_mission()
		rent_paid = 0
		upgrade_choices.clear()
		_choose_event()
		return true
	return false


func total_stock() -> int:
	var result := 0
	for product in products:
		result += int(product["stock"])
	return result
