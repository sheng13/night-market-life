extends Control

const GameState = preload("res://scripts/game_state.gd")

var game: RefCounted
var redraw_clock := 0.0
var status_label: Label
var notice_label: Label
var prep_panel: PanelContainer
var prep_list: VBoxContainer
var event_label: Label
var upgrades_owned_label: Label
var business_panel: PanelContainer
var business_label: Label
var order_label: Label
var queue_list: VBoxContainer
var summary_panel: PanelContainer
var summary_label: Label
var next_button: Button
var restart_button: Button
var upgrade_panel: PanelContainer
var upgrade_list: VBoxContainer


func _ready() -> void:
	game = GameState.new()
	_build_interface()
	_refresh()


func _process(delta: float) -> void:
	if game.phase != "business":
		return
	game.tick(delta)
	redraw_clock += delta
	if redraw_clock >= 0.2 or game.phase != "business":
		redraw_clock = 0.0
		_refresh()


func _build_interface() -> void:
	var background := ColorRect.new()
	background.color = Color("#142334")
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
	prep_panel = _panel(page, Color("#254055"))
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
	business_panel = _panel(page, Color("#263c4e"))
	business_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var business_content := _column(business_panel)
	business_content.add_child(_label("營業中｜點擊出餐開始製作", 23))
	business_label = _label("", 17)
	business_content.add_child(business_label)
	order_label = _label("", 17)
	order_label.add_theme_color_override("font_color", Color("#ffe39a"))
	business_content.add_child(order_label)
	var queue_scroll := ScrollContainer.new()
	queue_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	queue_scroll.custom_minimum_size = Vector2(0, 330)
	business_content.add_child(queue_scroll)
	queue_list = VBoxContainer.new()
	queue_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	queue_list.add_theme_constant_override("separation", 8)
	queue_scroll.add_child(queue_list)
	var close_button := _button("提早結束本晚並結算")
	close_button.pressed.connect(_finish_night)
	business_content.add_child(close_button)
	summary_panel = _panel(page, Color("#33485b"))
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
	upgrade_panel = _panel(page, Color("#344359"))
	upgrade_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var upgrade_content := _column(upgrade_panel)
	upgrade_content.add_child(_label("三選一升級｜效果延續至第七晚", 24))
	upgrade_list = VBoxContainer.new()
	upgrade_list.add_theme_constant_override("separation", 12)
	upgrade_content.add_child(upgrade_list)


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
		var swatch := ColorRect.new()
		swatch.color = Color.html(str(product["color"]))
		swatch.custom_minimum_size = Vector2(20, 48)
		row.add_child(swatch)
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
	order_label.text = "正在製作：剩餘 %.1f 秒" % game.order_remaining if game.active_order_id >= 0 else "目前可選客人出餐。每連續成功 %d 次獲得小費。" % game.config["streak_for_tip"]
	_clear_children(queue_list)
	if game.customers.is_empty():
		queue_list.add_child(_label("目前沒有等待中的客人。", 18))
		return
	for customer in game.customers:
		var product_index: int = game.product_index(str(customer["product_id"]))
		if product_index < 0:
			continue
		var product: Dictionary = game.products[product_index]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		queue_list.add_child(row)
		var swatch := ColorRect.new()
		swatch.color = Color("#f1c76d") if int(customer["id"]) != game.active_order_id else Color("#72d8c5")
		swatch.custom_minimum_size = Vector2(20, 48)
		row.add_child(swatch)
		var details := _label("%s想買%s｜預算 %d｜剩餘耐心 %d 秒｜售價 %d｜庫存 %d" % [customer["name"], product["name"], customer["budget"], ceili(float(customer["patience"])), product["price"], product["stock"]], 17)
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		var serve_button := _button("製作中" if int(customer["id"]) == game.active_order_id else "出餐")
		serve_button.disabled = game.active_order_id >= 0 or int(product["stock"]) <= 0 or int(product["price"]) > int(customer["budget"])
		serve_button.pressed.connect(_serve.bind(int(customer["id"])))
		row.add_child(serve_button)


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
	_refresh()


func _price(index: int, amount: int) -> void:
	game.change_price(index, amount)
	_refresh()


func _start_business() -> void:
	game.start_business()
	_refresh()


func _serve(customer_id: int) -> void:
	game.serve(customer_id)
	_refresh()


func _finish_night() -> void:
	game.finish_night()
	_refresh()


func _show_upgrades() -> void:
	game.show_upgrades()
	_refresh()


func _choose_upgrade(upgrade_id: String) -> void:
	game.choose_upgrade(upgrade_id)
	_refresh()


func _restart() -> void:
	get_tree().reload_current_scene()
