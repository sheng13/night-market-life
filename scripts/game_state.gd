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
var active_order_id := -1
var order_queue: Array[int] = []
var order_remaining := 0.0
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
	return maxi(1, ceili(int(products[product_index]["cost"]) * multiplier))


func buy(product_index: int, count: int) -> bool:
	if phase != "prep" or product_index < 0 or product_index >= products.size() or (count != 1 and count != 5):
		return false
	var total := current_cost(product_index) * count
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


func customer_interval() -> float:
	return float(config["customer_interval"]) * float(event.get("arrival_multiplier", 1.0)) * float(modifiers["arrival_multiplier"])


func service_seconds(product_index: int) -> float:
	return float(products[product_index]["prepare_seconds"]) * float(event.get("service_multiplier", 1.0)) * float(modifiers["service_multiplier"])


func tick(delta: float) -> void:
	if phase != "business":
		return
	var previous_order := active_order_id
	var previous_arrivals := arrivals
	var previous_missed := night_missed
	elapsed += delta
	spawn_clock += delta
	if active_order_id >= 0:
		order_remaining -= delta
		if order_remaining <= 0.0:
			_complete_order()
	for index in range(customers.size() - 1, -1, -1):
		var customer: Dictionary = customers[index]
		customer["patience"] = float(customer["patience"]) - delta
		if float(customer["patience"]) <= 0.0:
			customer_left.emit(int(customer["id"]))
			customers.remove_at(index)
			night_missed += 1
			streak = 0
			order_queue.erase(int(customer["id"]))
			if int(customer["id"]) == active_order_id:
				active_order_id = -1
				order_remaining = 0.0
			notice = "%s等太久離開，連續出餐中斷。" % customer["name"]
		else:
			customers[index] = customer
	_start_next_order()
	if elapsed >= float(config["night_seconds"]):
		finish_night()
		return
	if spawn_clock >= customer_interval() and arrivals < int(config["max_customers"]):
		spawn_clock -= customer_interval()
		_spawn_customer()
	if active_order_id != previous_order or arrivals != previous_arrivals or night_missed != previous_missed:
		changed.emit()


func _spawn_customer() -> void:
	if customer_types.is_empty() or products.is_empty():
		return
	var kind: Dictionary = customer_types[rng.randi_range(0, customer_types.size() - 1)]
	var preferred: Array = kind["preferred_products"]
	var product_id: String
	if rng.randf() < 0.7 and not preferred.is_empty():
		product_id = str(preferred[rng.randi_range(0, preferred.size() - 1)])
	else:
		product_id = str(products[rng.randi_range(0, products.size() - 1)]["id"])
	customers.append({
		"id": next_customer_id,
		"name": str(kind["name"]),
		"type_id": str(kind["id"]),
		"product_id": product_id,
		"budget": rng.randi_range(int(kind["budget_min"]), int(kind["budget_max"])) + int(event.get("budget_bonus", 0)),
		"patience": float(rng.randi_range(int(kind["patience_min"]), int(kind["patience_max"])) + int(modifiers["patience_bonus"]))
	})
	next_customer_id += 1
	arrivals += 1


func product_index(product_id: String) -> int:
	for index in products.size():
		if str(products[index]["id"]) == product_id:
			return index
	return -1


func available_stock(product_index_value: int) -> int:
	var product: Dictionary = products[product_index_value]
	var available := int(product["stock"])
	for customer in customers:
		var customer_id := int(customer["id"])
		if customer["product_id"] == product["id"] and (customer_id == active_order_id or customer_id in order_queue):
			available -= 1
	return available


func serve_block_reason(customer: Dictionary) -> String:
	var customer_id := int(customer["id"])
	if customer_id == active_order_id:
		return "製作中"
	if customer_id in order_queue:
		return "已接單・等候製作"
	var index := product_index(str(customer["product_id"]))
	if index < 0:
		return "商品無法供應"
	var reasons := PackedStringArray()
	if available_stock(index) <= 0:
		reasons.append("庫存不足" if int(products[index]["stock"]) <= 0 else "庫存已預留")
	if int(products[index]["price"]) > int(customer["budget"]):
		reasons.append("超過預算")
	return "／".join(reasons)


func serve(customer_id: int) -> bool:
	if phase != "business":
		return false
	for customer in customers:
		if int(customer["id"]) != customer_id:
			continue
		if not serve_block_reason(customer).is_empty():
			return false
		order_queue.append(customer_id)
		_start_next_order()
		if customer_id != active_order_id:
			notice = "已接受%s的訂單，等候製作。" % customer["name"]
		changed.emit()
		return true
	return false


func _start_next_order() -> void:
	if active_order_id >= 0 or order_queue.is_empty():
		return
	var customer_id: int = order_queue.pop_front()
	for customer in customers:
		if int(customer["id"]) == customer_id:
			var index := product_index(str(customer["product_id"]))
			active_order_id = customer_id
			order_remaining = service_seconds(index)
			order_started.emit(customer_id)
			notice = "正在製作%s，約需 %.1f 秒。" % [products[index]["name"], order_remaining]
			return


func _complete_order() -> void:
	for index in customers.size():
		var customer: Dictionary = customers[index]
		if int(customer["id"]) != active_order_id:
			continue
		var product_index_value := product_index(str(customer["product_id"]))
		if product_index_value < 0:
			break
		var product: Dictionary = products[product_index_value]
		var price := int(product["price"])
		product["stock"] = int(product["stock"]) - 1
		products[product_index_value] = product
		cash += price
		night_revenue += price
		night_served += 1
		streak += 1
		var tip := 0
		if streak % int(config["streak_for_tip"]) == 0:
			tip = int(config["base_tip"]) + int(modifiers["tip_bonus"])
			cash += tip
			night_tips += tip
		order_completed.emit(active_order_id, str(product["id"]), price + tip)
		customers.remove_at(index)
		notice = "賣出%s，收入 %d 元%s" % [product["name"], price, "，連續出餐小費 +%d 元！" % tip if tip > 0 else "。"]
		break
	active_order_id = -1
	order_remaining = 0.0


func finish_night() -> void:
	if phase != "business":
		return
	night_missed += customers.size()
	customers.clear()
	order_queue.clear()
	active_order_id = -1
	order_remaining = 0.0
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
