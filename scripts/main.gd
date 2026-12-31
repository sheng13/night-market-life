extends Control

const NIGHT_SECONDS := 45.0
const CUSTOMER_INTERVAL := 5.0
const MAX_CUSTOMERS := 8
const STARTING_CASH := 180

var rng := RandomNumberGenerator.new()
var products: Array[Dictionary] = []
var customer_types: Array[Dictionary] = []
var active_customers: Array[Dictionary] = []
var phase := "prep"
var cash := STARTING_CASH
var purchases := 0
var revenue := 0
var served := 0
var missed := 0
var arrivals := 0
var next_customer_id := 1
var elapsed := 0.0
var spawn_clock := 0.0
var redraw_clock := 0.0
var notice := "先進貨並調整售價，再開始營業。"

var cash_label: Label
var phase_label: Label
var notice_label: Label
var prep_panel: PanelContainer
var prep_list: VBoxContainer
var business_panel: PanelContainer
var queue_list: VBoxContainer
var business_label: Label
var summary_panel: PanelContainer
var summary_label: Label


func _ready() -> void:
	rng.randomize()
	for entry in _read_entries("res://data/products.json", "products"):
		var product: Dictionary = entry.duplicate()
		product["stock"] = 0
		product["price"] = int(product["default_price"])
		products.append(product)
	for entry in _read_entries("res://data/customers.json", "customers"):
		customer_types.append(entry)
	_build_interface()
	_refresh()


func _read_entries(path: String, key: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("無法讀取資料：" + path)
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("資料格式錯誤：" + path)
		return []
	var root: Dictionary = parsed
	if typeof(root.get(key)) != TYPE_ARRAY:
		push_error("資料格式錯誤：" + path)
		return []
	return root[key]


func _build_interface() -> void:
	var background := ColorRect.new()
	background.color = Color("#182434")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)
	page.add_child(_label("夜市人生｜第一階段", 30))
	phase_label = _label("", 19)
	page.add_child(phase_label)
	cash_label = _label("", 20)
	page.add_child(cash_label)
	notice_label = _label("", 17)
	notice_label.add_theme_color_override("font_color", Color("#ffe39a"))
	page.add_child(notice_label)
	prep_panel = _panel(page, Color("#253c52"))
	var prep_content := VBoxContainer.new()
	prep_content.add_theme_constant_override("separation", 10)
	prep_panel.add_child(prep_content)
	prep_content.add_child(_label("進貨與定價", 23))
	prep_content.add_child(_label("每點一次進貨按鈕買入 1 份；每份售價可用 −／＋ 調整 5 元。", 16))
	prep_list = VBoxContainer.new()
	prep_list.add_theme_constant_override("separation", 8)
	prep_content.add_child(prep_list)
	var open_button := _button("開始營業（45 秒）")
	open_button.pressed.connect(_start_business)
	prep_content.add_child(open_button)
	business_panel = _panel(page, Color("#263d4c"))
	var business_content := VBoxContainer.new()
	business_content.add_theme_constant_override("separation", 10)
	business_panel.add_child(business_content)
	business_content.add_child(_label("營業中｜點擊客人的「出餐」按鈕", 23))
	business_label = _label("", 17)
	business_content.add_child(business_label)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 310)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	business_content.add_child(scroll)
	queue_list = VBoxContainer.new()
	queue_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	queue_list.add_theme_constant_override("separation", 8)
	scroll.add_child(queue_list)
	var close_button := _button("提早結束營業並結算")
	close_button.pressed.connect(_finish_night)
	business_content.add_child(close_button)
	summary_panel = _panel(page, Color("#334355"))
	var summary_content := VBoxContainer.new()
	summary_content.add_theme_constant_override("separation", 12)
	summary_panel.add_child(summary_content)
	summary_content.add_child(_label("第一晚結算", 25))
	summary_label = _label("", 19)
	summary_content.add_child(summary_label)
	summary_content.add_child(_label("第一階段到此結束；後續階段才會加入七晚、事件與升級。", 16))
	var restart_button := _button("重新玩第一晚")
	restart_button.pressed.connect(_restart)
	summary_content.add_child(restart_button)


func _label(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#f6f4ee"))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(value: String) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(90, 42)
	button.add_theme_font_size_override("font_size", 17)
	return button


func _panel(parent: Control, color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.content_margin_left = 18
	style.content_margin_top = 16
	style.content_margin_right = 18
	style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return panel


func _refresh() -> void:
	phase_label.text = "階段：" + ("準備" if phase == "prep" else "營業" if phase == "business" else "結算")
	cash_label.text = "現金：%d 元　｜　進貨支出：%d 元　｜　營業收入：%d 元" % [cash, purchases, revenue]
	notice_label.text = notice
	prep_panel.visible = phase == "prep"
	business_panel.visible = phase == "business"
	summary_panel.visible = phase == "summary"
	if phase == "prep":
		_refresh_prep()
	elif phase == "business":
		_refresh_business()


func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _refresh_prep() -> void:
	_clear_children(prep_list)
	for index in products.size():
		var product: Dictionary = products[index]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		prep_list.add_child(row)
		var swatch := ColorRect.new()
		swatch.color = Color.html(str(product["color"]))
		swatch.custom_minimum_size = Vector2(22, 42)
		row.add_child(swatch)
		var details := _label("%s｜成本 %d｜庫存 %d｜售價 %d" % [product["name"], product["cost"], product["stock"], product["price"]], 17)
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		var buy := _button("進貨 +1")
		buy.disabled = cash < int(product["cost"])
		buy.pressed.connect(_buy.bind(index))
		row.add_child(buy)
		var lower := _button("售價 −5")
		lower.disabled = int(product["price"]) <= 5
		lower.pressed.connect(_change_price.bind(index, -5))
		row.add_child(lower)
		var raise := _button("售價 +5")
		raise.pressed.connect(_change_price.bind(index, 5))
		row.add_child(raise)


func _buy(index: int) -> void:
	if phase != "prep":
		return
	var product: Dictionary = products[index]
	var cost := int(product["cost"])
	if cash < cost:
		return
	cash -= cost
	purchases += cost
	product["stock"] = int(product["stock"]) + 1
	products[index] = product
	notice = "已買入 1 份%s。" % product["name"]
	_refresh()


func _change_price(index: int, amount: int) -> void:
	if phase != "prep":
		return
	var product: Dictionary = products[index]
	product["price"] = max(5, int(product["price"]) + amount)
	products[index] = product
	notice = "%s售價設為 %d 元。" % [product["name"], product["price"]]
	_refresh()


func _start_business() -> void:
	if phase != "prep":
		return
	phase = "business"
	notice = "客人來了！庫存不足或售價超過預算時無法出餐。"
	_spawn_customer()
	_refresh()


func _process(delta: float) -> void:
	if phase != "business":
		return
	elapsed += delta
	spawn_clock += delta
	redraw_clock += delta
	for index in range(active_customers.size() - 1, -1, -1):
		var customer: Dictionary = active_customers[index]
		customer["patience"] = float(customer["patience"]) - delta
		if float(customer["patience"]) <= 0.0:
			active_customers.remove_at(index)
			missed += 1
			notice = "%s等太久離開了。" % customer["name"]
		else:
			active_customers[index] = customer
	if elapsed >= NIGHT_SECONDS:
		_finish_night()
		return
	if spawn_clock >= CUSTOMER_INTERVAL and arrivals < MAX_CUSTOMERS:
		spawn_clock -= CUSTOMER_INTERVAL
		_spawn_customer()
	if redraw_clock >= 0.25:
		redraw_clock = 0.0
		_refresh()


func _spawn_customer() -> void:
	if customer_types.is_empty() or products.is_empty():
		return
	var kind: Dictionary = customer_types[rng.randi_range(0, customer_types.size() - 1)]
	var product: Dictionary = products[rng.randi_range(0, products.size() - 1)]
	active_customers.append({
		"id": next_customer_id,
		"name": str(kind["name"]),
		"product_id": str(product["id"]),
		"budget": rng.randi_range(int(kind["budget_min"]), int(kind["budget_max"])),
		"patience": float(rng.randi_range(int(kind["patience_min"]), int(kind["patience_max"])))
	})
	next_customer_id += 1
	arrivals += 1


func _refresh_business() -> void:
	business_label.text = "剩餘 %d 秒｜已到店 %d／%d｜成功出餐 %d｜離開 %d" % [ceili(NIGHT_SECONDS - elapsed), arrivals, MAX_CUSTOMERS, served, missed]
	_clear_children(queue_list)
	if active_customers.is_empty():
		queue_list.add_child(_label("目前沒有等待中的客人。", 18))
		return
	for customer in active_customers:
		var product_index := _product_index(str(customer["product_id"]))
		if product_index < 0:
			continue
		var product: Dictionary = products[product_index]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		queue_list.add_child(row)
		var swatch := ColorRect.new()
		swatch.color = Color("#f1c76d")
		swatch.custom_minimum_size = Vector2(22, 48)
		row.add_child(swatch)
		var details := _label("%s要%s｜預算 %d｜耐心 %d 秒｜售價 %d｜庫存 %d" % [customer["name"], product["name"], customer["budget"], ceili(float(customer["patience"])), product["price"], product["stock"]], 17)
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		var serve_button := _button("出餐")
		serve_button.disabled = int(product["stock"]) <= 0 or int(product["price"]) > int(customer["budget"])
		serve_button.pressed.connect(_serve.bind(int(customer["id"])))
		row.add_child(serve_button)


func _product_index(product_id: String) -> int:
	for index in products.size():
		if str(products[index]["id"]) == product_id:
			return index
	return -1


func _serve(customer_id: int) -> void:
	if phase != "business":
		return
	for index in active_customers.size():
		var customer: Dictionary = active_customers[index]
		if int(customer["id"]) != customer_id:
			continue
		var product_index := _product_index(str(customer["product_id"]))
		if product_index < 0:
			return
		var product: Dictionary = products[product_index]
		var price := int(product["price"])
		if int(product["stock"]) <= 0 or price > int(customer["budget"]):
			return
		product["stock"] = int(product["stock"]) - 1
		products[product_index] = product
		cash += price
		revenue += price
		served += 1
		active_customers.remove_at(index)
		notice = "已賣出%s，收入 %d 元。" % [product["name"], price]
		_refresh()
		return


func _finish_night() -> void:
	if phase != "business":
		return
	missed += active_customers.size()
	active_customers.clear()
	phase = "summary"
	var remaining := 0
	for product in products:
		remaining += int(product["stock"])
	summary_label.text = "起始現金：%d 元\n進貨支出：%d 元\n營業收入：%d 元\n結餘現金：%d 元\n成功出餐：%d 人｜未成交：%d 人\n剩餘庫存：%d 份" % [STARTING_CASH, purchases, revenue, cash, served, missed, remaining]
	notice = "第一晚營業結束。"
	_refresh()


func _restart() -> void:
	get_tree().reload_current_scene()
