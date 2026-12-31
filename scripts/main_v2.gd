extends Control

const GameState = preload("res://scripts/game_state.gd")
const StallFeedback = preload("res://scripts/stall_feedback.gd")
const STALL_ART = preload("res://art/night_market.png")

var game: RefCounted
var redraw_clock := 0.0
var status_label: Label
var notice_label: Label
var prep_panel: PanelContainer
var prep_list: VBoxContainer
var event_label: Label
var upgrades_owned_label: Label
var business_panel: PanelContainer
var business_heading: Label
var business_label: Label
var order_label: Label
var order_progress: ProgressBar
var order_duration := 0.0
var feedback: Control
var art_cache: Dictionary = {}
var queue_list: VBoxContainer
var empty_queue_label: Label
var customer_rows: Dictionary = {}
var summary_panel: PanelContainer
var summary_label: Label
var next_button: Button
var restart_button: Button
var upgrade_panel: PanelContainer
var upgrade_list: VBoxContainer


func _ready() -> void:
	game = GameState.new()
	_build_interface()
	game.changed.connect(_refresh)
	game.order_started.connect(_on_order_started)
	game.order_completed.connect(_on_order_completed)
	game.customer_left.connect(_on_customer_left)
	game.victory.connect(_on_victory)
	_refresh()


func _process(delta: float) -> void:
	if game.phase != "business":
		return
	game.tick(delta)
	_update_progress()
	redraw_clock += delta
	if redraw_clock >= 0.2 or game.phase != "business":
		redraw_clock = 0.0
		_refresh()


func _build_interface() -> void:
	var background := TextureRect.new()
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.texture = STALL_ART
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)
	page.add_child(_label("夜市人生｜七晚挑戰", 30))
	status_label = _label("", 19)
	page.add_child(status_label)
	notice_label = _label("", 17)
	notice_label.add_theme_color_override("font_color", Color("#ffe39a"))
	page.add_child(notice_label)
	prep_panel = _panel(page, Color("#2c2336e8"))
	prep_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var prep_content := _column(prep_panel)
	prep_content.add_child(_label("開店前｜進貨與定價", 23))
	event_label = _label("", 19)
	event_label.add_theme_color_override("font_color", Color("#ffd891"))
	prep_content.add_child(event_label)
	upgrades_owned_label = _label("", 15)
	prep_content.add_child(upgrades_owned_label)
	prep_content.add_child(_label("進貨立即扣款。售價可每次調整 5 元；資金與庫存會延續到下一晚。", 15))
	var prep_scroll := ScrollContainer.new()
	prep_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	prep_scroll.custom_minimum_size = Vector2(0, 350)
	prep_content.add_child(prep_scroll)
	prep_list = VBoxContainer.new()
	prep_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prep_list.add_theme_constant_override("separation", 8)
	prep_scroll.add_child(prep_list)
	var start_button := _button("開始營業")
	start_button.pressed.connect(_start_business)
	prep_content.add_child(start_button)
	business_panel = _panel(page, Color("#2c2336dc"))
	business_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var business_content := _column(business_panel)
	business_heading = _label("營業中｜點擊出餐開始製作", 23)
	business_content.add_child(business_heading)
	business_label = _label("", 17)
	business_content.add_child(business_label)
	order_label = _label("", 17)
	order_label.add_theme_color_override("font_color", Color("#ffe39a"))
	business_content.add_child(order_label)
	order_progress = ProgressBar.new()
	order_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	order_progress.custom_minimum_size.y = 20
	order_progress.show_percentage = true
	order_progress.add_theme_stylebox_override("background", _track_style(Color("#423549")))
	order_progress.add_theme_stylebox_override("fill", _track_style(Color("#258275")))
	business_content.add_child(order_progress)
	var queue_scroll := ScrollContainer.new()
	queue_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	queue_scroll.custom_minimum_size = Vector2(0, 295)
	business_content.add_child(queue_scroll)
	queue_list = VBoxContainer.new()
	queue_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	queue_list.add_theme_constant_override("separation", 8)
	queue_scroll.add_child(queue_list)
	empty_queue_label = _label("目前沒有等待中的客人。", 18)
	queue_list.add_child(empty_queue_label)
	var close_button := _button("提早結束本晚並結算")
	close_button.pressed.connect(_finish_night)
	business_content.add_child(close_button)
	summary_panel = _panel(page, Color("#382941e8"))
	summary_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var summary_content := _column(summary_panel)
	summary_content.add_child(_label("今晚結算", 25))
	summary_label = _label("", 20)
	summary_content.add_child(summary_label)
	next_button = _button("選擇升級")
	next_button.pressed.connect(_show_upgrades)
	summary_content.add_child(next_button)
	restart_button = _button("重新開始七晚挑戰")
	restart_button.pressed.connect(_restart)
	summary_content.add_child(restart_button)
	upgrade_panel = _panel(page, Color("#34263de8"))
	upgrade_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var upgrade_content := _column(upgrade_panel)
	upgrade_content.add_child(_label("三選一升級｜效果延續至第七晚", 24))
	upgrade_list = VBoxContainer.new()
	upgrade_list.add_theme_constant_override("separation", 12)
	upgrade_content.add_child(upgrade_list)
	feedback = StallFeedback.new()
	feedback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(feedback)


func _column(parent: Node) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	parent.add_child(column)
	return column


func _label(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#f6f4ee"))
	return label


func _button(value: String) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(92, 44)
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_stylebox_override("normal", _track_style(Color("#493349")))
	button.add_theme_stylebox_override("hover", _track_style(Color("#6b4353")))
	button.add_theme_stylebox_override("pressed", _track_style(Color("#80535c")))
	button.add_theme_stylebox_override("disabled", _track_style(Color("#302836")))
	button.add_theme_color_override("font_disabled_color", Color("#c3a9bb"))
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
	status_label.text = "第 %d／%d 晚　｜　現金 %d 元／目標 %d 元　｜　庫存 %d 份　｜　階段：%s" % [game.night, game.config["total_nights"], game.cash, game.config["target_cash"], game.total_stock(), _phase_name()]
	notice_label.text = game.notice
	prep_panel.visible = game.phase == "prep"
	if game.phase != "business" and not customer_rows.is_empty():
		for row in customer_rows.values():
			queue_list.remove_child(row)
			row.queue_free()
		customer_rows.clear()
	business_panel.visible = game.phase == "business"
	summary_panel.visible = game.phase == "summary" or game.phase == "victory" or game.phase == "defeat"
	upgrade_panel.visible = game.phase == "upgrade"
	if game.phase == "prep":
		_refresh_prep()
	elif game.phase == "business":
		_refresh_business()
	elif game.phase == "upgrade":
		_refresh_upgrades()
	else:
		_refresh_summary()


func _phase_name() -> String:
	match game.phase:
		"prep": return "準備"
		"business": return "營業"
		"summary": return "結算"
		"upgrade": return "選升級"
		"victory": return "過關"
		_: return "失敗"


func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _refresh_prep() -> void:
	event_label.text = "今晚事件：%s｜%s" % [game.event.get("name", "無"), game.event.get("description", "")]
	upgrades_owned_label.text = "已獲升級：" + ("、".join(PackedStringArray(game.owned_upgrades)) if not game.owned_upgrades.is_empty() else "尚無")
	_clear_children(prep_list)
	for index in game.products.size():
		var product: Dictionary = game.products[index]
		var cost: int = game.current_cost(index)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		prep_list.add_child(row)
		var icon := _sprite(48)
		icon.texture = _art(str(product["id"]))
		row.add_child(icon)
		var details := _label("%s｜成本 %d｜售價 %d｜製作 %.1f 秒｜庫存 %d" % [product["name"], cost, product["price"], product["prepare_seconds"], product["stock"]], 16)
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		var buy_one := _button("進貨 +1")
		buy_one.disabled = game.cash < cost
		buy_one.pressed.connect(_buy.bind(index, 1))
		row.add_child(buy_one)
		var buy_five := _button("進貨 +5")
		buy_five.disabled = game.cash < cost * 5
		buy_five.pressed.connect(_buy.bind(index, 5))
		row.add_child(buy_five)
		var lower := _button("售價 −5")
		lower.disabled = int(product["price"]) <= 5
		lower.pressed.connect(_price.bind(index, -5))
		row.add_child(lower)
		var raise := _button("售價 +5")
		raise.pressed.connect(_price.bind(index, 5))
		row.add_child(raise)


func _refresh_business() -> void:
	business_label.text = "今晚：%s｜剩餘 %d 秒｜到店 %d／%d｜出餐 %d｜未成交 %d｜連續出餐 %d" % [game.event.get("name", "無"), ceili(float(game.config["night_seconds"]) - game.elapsed), game.arrivals, game.config["max_customers"], game.night_served, game.night_missed, game.streak]
	order_label.text = "每連續成功 %d 次獲得小費。" % game.config["streak_for_tip"]
	if game.active_order_id >= 0:
		order_label.text = "製作剩餘 %.1f 秒｜待製作 %d 筆｜%s" % [game.order_remaining, game.order_queue.size(), order_label.text]
	_update_progress()
	empty_queue_label.visible = game.customers.is_empty()
	var visible_ids := {}
	for customer in game.customers:
		var customer_id := int(customer["id"])
		visible_ids[customer_id] = true
		if not customer_rows.has(customer_id):
			customer_rows[customer_id] = _make_customer_row(customer_id)
		var row: HBoxContainer = customer_rows[customer_id]
		var portrait: TextureRect = row.get_child(0)
		var item_icon: TextureRect = row.get_child(3)
		var details: Label = row.get_child(1)
		var serve_button: Button = row.get_child(2)
		var index: int = game.product_index(str(customer["product_id"]))
		var product: Dictionary = game.products[index] if index >= 0 else {}
		var available: int = game.available_stock(index) if index >= 0 else 0
		portrait.texture = _art(str(customer.get("type_id", "student")))
		item_icon.texture = _art(str(customer["product_id"]))
		portrait.modulate = Color("#ffaaa0") if float(customer["patience"]) < 3.0 else Color.WHITE
		details.text = "%s想買%s｜預算 %d｜剩餘耐心 %d 秒｜售價 %d｜可用庫存 %d" % [customer["name"], product.get("name", "未上架商品"), customer["budget"], ceili(float(customer["patience"])), product.get("price", 0), available]
		var reason: String = game.serve_block_reason(customer)
		serve_button.text = "出餐" if reason.is_empty() else reason
		if serve_button.disabled != (not reason.is_empty()):
			serve_button.disabled = not reason.is_empty()
	for customer_id in customer_rows.keys():
		if not visible_ids.has(customer_id):
			var row: HBoxContainer = customer_rows[customer_id]
			queue_list.remove_child(row)
			row.queue_free()
			customer_rows.erase(customer_id)


func _make_customer_row(customer_id: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	queue_list.add_child(row)
	row.add_child(_sprite(48))
	var details := _label("", 17)
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(details)
	var serve_button := _button("出餐")
	serve_button.custom_minimum_size.x = 230
	serve_button.pressed.connect(_serve.bind(customer_id))
	row.add_child(serve_button)
	var item_icon := _sprite(40)
	row.add_child(item_icon)
	return row


func _refresh_summary() -> void:
	var result := ""
	if game.phase == "victory":
		result = "第七晚達到目標，過關！"
	elif game.phase == "defeat":
		result = "挑戰失敗。"
	summary_label.text = "第 %d 晚\n進貨支出：%d 元\n營業收入：%d 元\n連續出餐小費：%d 元\n攤位費：%d 元\n結餘現金：%d 元\n成功出餐：%d 人｜未成交：%d 人\n剩餘庫存：%d 份\n%s" % [game.night, game.night_spent, game.night_revenue, game.night_tips, game.rent_paid, game.cash, game.night_served, game.night_missed, game.total_stock(), result]
	next_button.visible = game.phase == "summary"
	restart_button.visible = game.phase == "victory" or game.phase == "defeat"


func _refresh_upgrades() -> void:
	_clear_children(upgrade_list)
	for upgrade in game.upgrade_choices:
		var button := _button("%s｜%s" % [upgrade["name"], upgrade["description"]])
		button.custom_minimum_size = Vector2(0, 66)
		button.pressed.connect(_choose_upgrade.bind(str(upgrade["id"])))
		upgrade_list.add_child(button)


func _buy(index: int, count: int) -> void:
	game.buy(index, count)


func _price(index: int, amount: int) -> void:
	game.change_price(index, amount)


func _start_business() -> void:
	game.start_business()


func _serve(customer_id: int) -> void:
	game.serve(customer_id)


func _finish_night() -> void:
	game.finish_night()


func _show_upgrades() -> void:
	game.show_upgrades()


func _choose_upgrade(upgrade_id: String) -> void:
	game.choose_upgrade(upgrade_id)


func _restart() -> void:
	get_tree().reload_current_scene()


func _art(id: String) -> Texture2D:
	if not art_cache.has(id):
		var path := "res://art/%s.png" % id
		art_cache[id] = load(path) if ResourceLoader.exists(path) else null
	return art_cache[id]


func _sprite(side: float) -> TextureRect:
	var sprite := TextureRect.new()
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.custom_minimum_size = Vector2(side, side)
	return sprite


func _track_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(7)
	return style


func _update_progress() -> void:
	var cooking: bool = game.active_order_id >= 0 and order_duration > 0.0
	order_progress.value = 100.0 * clampf(1.0 - game.order_remaining / order_duration, 0.0, 1.0) if cooking else 0.0


func _on_order_started(_customer_id: int) -> void:
	order_duration = game.order_remaining
	_update_progress()


func _on_order_completed(_customer_id: int, product_id: String, paid: int) -> void:
	var index: int = game.product_index(product_id)
	var dish: String = game.products[index]["name"]
	var at := _business_feedback_origin()
	feedback.play(&"serve", "%s出餐！" % dish, at, _art(product_id))
	feedback.play(&"cash", "+%d 元" % paid, at + Vector2(185, 0))


func _on_customer_left(_customer_id: int) -> void:
	feedback.play(&"angry", "等太久了！", _business_feedback_origin())


func _on_victory() -> void:
	feedback.play(&"victory", "七晚挑戰過關！", size * Vector2(0.5, 0.43))


func _business_feedback_origin() -> Vector2:
	var bounds := business_heading.get_global_rect()
	return Vector2(bounds.end.x - 390.0, bounds.get_center().y + 8.0)
