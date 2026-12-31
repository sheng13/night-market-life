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
		var product: Dictionary = entry.duplicate(true)
		product["stock"] = 0
		product["price"] = int(product["default_price"])
		products.append(product)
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
	cash = int(config.get("starting_cash", 220))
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
	notice = "已進貨 %s %d 份，花費 %d 元。" % [product["name"], count, total]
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
	var special_chance := float(config["special_chance"]) + float(investment_effect("decor", "special_bonus", 0.0))
	var special := not ordinary_only and not special_types.is_empty() and night >= int(config["special_from_night"]) and rng.randf() < special_chance
	if special:
		kind = special_types[rng.randi_range(0, special_types.size() - 1)]
	var preferred: Array = kind["preferred_products"]
	var product_id: String
	if (special or rng.randf() < 0.7) and not preferred.is_empty():
		product_id = str(preferred[rng.randi_range(0, preferred.size() - 1)])
	else:
		product_id = str(products[rng.randi_range(0, products.size() - 1)]["id"])
	customers.append({
		"id": next_customer_id,
		"name": str(kind["name"]),
		"type_id": str(kind["id"]),
		"portrait": str(kind.get("portrait", kind["id"])),
		"product_id": product_id,
		"budget": rng.randi_range(int(kind["budget_min"]), int(kind["budget_max"])) + int(event.get("budget_bonus", 0)),
		"patience": float(rng.randi_range(int(kind["patience_min"]), int(kind["patience_max"])) + int(modifiers["patience_bonus"])),
		"quantity": int(kind.get("quantity", 1)),
		"rule": str(kind.get("rule", "")),
		"service_multiplier": float(kind.get("service_multiplier", 1.0)),
		"reward": int(kind.get("reward", 0)),
		"reward_min_patience": float(kind.get("reward_min_patience", 0)),
		"referral": bool(kind.get("referral", false))
	})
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


func available_stock(index: int) -> int:
	var product: Dictionary = products[index]
	var available := int(product["stock"])
	for customer in customers:
		var id := int(customer["id"])
		if customer["product_id"] == product["id"] and (active_orders.has(id) or id in order_queue):
			available -= int(customer.get("quantity", 1))
	return available


func serve_block_reason(customer: Dictionary) -> String:
	var id := int(customer["id"])
	if active_orders.has(id):
		return "製作中"
	if id in order_queue:
		return "已接單・等候製作"
	var index := product_index(str(customer["product_id"]))
	if index < 0:
		return "商品無法供應"
	var quantity := int(customer.get("quantity", 1))
	var reasons := PackedStringArray()
	if available_stock(index) < quantity:
		reasons.append("庫存不足" if int(products[index]["stock"]) < quantity else "庫存已預留")
	if int(products[index]["price"]) * quantity > int(customer["budget"]):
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
		var index := product_index(str(customer["product_id"]))
		var duration := service_seconds(index) * float(customer.get("service_multiplier", 1.0))
		var slot := 0
		for order in active_orders.values():
			if int(order["slot"]) == 0:
				slot = 1
		active_orders[customer_id] = {"remaining": duration, "duration": duration, "slot": slot, "product": products[index]["name"]}
		order_started.emit(customer_id)
		notice = "正在製作%s，約需 %.1f 秒。" % [products[index]["name"], duration]


func _complete_order(id: int, patience_left: float) -> void:
	var customer := find_customer(id)
	var index := product_index(str(customer["product_id"]))
	var product: Dictionary = products[index]
	var quantity := int(customer.get("quantity", 1))
	var price := int(product["price"]) * quantity
	product["stock"] = int(product["stock"]) - quantity
	night_revenue += price
	night_served += 1
	streak += 1
	var tip := 0
	if streak % int(config["streak_for_tip"]) == 0:
		tip = int(config["base_tip"]) + int(modifiers["tip_bonus"])
		night_tips += tip
	var reward := int(customer.get("reward", 0)) if patience_left >= float(customer.get("reward_min_patience", 0)) else 0
	night_special_rewards += reward
	if not str(customer.get("rule", "")).is_empty() and str(customer["type_id"]) not in special_served:
		special_served.append(str(customer["type_id"]))
	cash += price + tip + reward
	order_completed.emit(id, str(product["id"]), price + tip + reward)
	customers.erase(customer)
	active_orders.erase(id)
	if customer.get("referral", false):
		_spawn_customer(true)
	notice = "賣出%s %d 份，收入 %d 元。%s%s" % [product["name"], quantity, price, " 小費 +%d 元。" % tip if tip else "", " 特殊獎勵 +%d 元。" % reward if reward else ""]


func finish_night() -> void:
	if phase != "business":
		return
	night_missed += customers.size()
	customers.clear()
	order_queue.clear()
	active_orders.clear()
	streak = 0
	rent_paid = mini(cash, int(config["night_rent"]))
	cash -= rent_paid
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
