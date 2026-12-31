extends Control

const StallSave = preload("res://scripts/stall_save.gd")
const GameState = preload("res://scripts/game_state.gd")
const StallFeedback = preload("res://scripts/stall_feedback.gd")
const STALL_ART = preload("res://art/night_market.png")
const PREP_PAPER = preload("res://art/prep-paper.png")
const PAPER_INK := Color("#332b23")
const PAPER_MUTED := Color("#594938")
const APP_ICON = preload("res://art/night-market-icon-v2.svg")

var game: RefCounted
var saves: RefCounted
var screen := "menu"
var tutorial_return := "menu"
var page: VBoxContainer
var background: TextureRect
var header: PanelContainer
var game_title: Label
var paper_prepared := false
var shell_panel: PanelContainer
var shell_list: VBoxContainer
var investment_buttons: Dictionary = {}
var save_clock := 0.0
var save_dirty := false
var save_failed := false
var save_now_button: Button
var budget_label: Label
var last_forecast_event := ""
var redraw_clock := 0.0
var status_label: Label
var notice_label: Label
var prep_panel: PanelContainer
var prep_list: VBoxContainer
var prep_rows: Array[HBoxContainer] = []
var upgrades_drawn := false
var event_label: Label
var upgrades_owned_label: Label
var business_panel: PanelContainer
var business_heading: Label
var business_label: Label
var order_label: Label
var station_bars: Array[ProgressBar] = []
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
	if DisplayServer.get_name() != "headless":
		DisplayServer.set_icon(APP_ICON.get_image())
	get_window().min_size = Vector2i(550, 390)
	saves = StallSave.new()
	_build_interface()
	game = GameState.new()
	for product in game.products:
		_art(str(product["id"]))
	for customer_type in game.customer_types:
		_art(str(customer_type["id"]))
	_show_screen("menu")


func _connect_game() -> void:
	game.changed.connect(_game_changed)
	game.order_completed.connect(_on_order_completed)
	game.customer_left.connect(_on_customer_left)
	game.victory.connect(_on_victory)


func _game_changed() -> void:
	save_dirty = true
	saves.observe(game)
	_refresh()
	if screen == "invest":
		_refresh_investments()


func _process(delta: float) -> void:
	if screen == "play" and game.phase == "business":
		game.tick(delta)
		_update_progress()
		save_dirty = true
		redraw_clock += delta
		if redraw_clock >= 0.15 and game.phase == "business":
			redraw_clock = 0.0
			_refresh_business()
	save_clock += delta
	if save_dirty and save_clock >= 1.0:
		_save()


func _save() -> void:
	if not save_dirty:
		return
	save_clock = 0.0
	save_failed = not saves.write(game)
	save_dirty = save_failed
	save_now_button.text = "暫停・存檔失敗" if save_failed else "暫停"


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and saves != null:
		_save()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		match screen:
			"play": _pause()
			"pause", "invest": _show_screen("play")
			"tutorial": _close_tutorial()
			"confirm": _show_screen("menu")
		get_viewport().set_input_as_handled()


func _build_interface() -> void:
	background = TextureRect.new()
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.texture = STALL_ART
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.modulate = Color("#918292")
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)
	page = VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)
	header = _panel(page, Color("#231b2b"))
	var header_content := _column(header)
	header_content.add_theme_constant_override("separation", 4)
	var masthead := HBoxContainer.new()
	header_content.add_child(masthead)
	game_title = _label("夜市人生｜七晚挑戰", 30)
	game_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	masthead.add_child(game_title)
	save_now_button = _button("暫停")
	save_now_button.pressed.connect(_pause)
	masthead.add_child(save_now_button)
	status_label = _label("", 19)
	header_content.add_child(status_label)
	notice_label = _label("", 17)
	notice_label.add_theme_color_override("font_color", Color("#ffe39a"))
	header_content.add_child(notice_label)
	prep_panel = _panel(page, Color("#2c2336"))
	prep_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var prep_content := _column(prep_panel)
	var prep_heading := _label("備貨單", 25)
	prep_content.add_child(prep_heading)
	var shop_sign: Texture2D = _art("hand_drawn/stall_sign")
	if shop_sign != null:
		var sign := _sprite(52)
		sign.custom_minimum_size.x = 180
		sign.texture = shop_sign
		prep_content.add_child(sign)
	event_label = _label("", 19)
	event_label.add_theme_color_override("font_color", Color("#ffd891"))
	prep_content.add_child(event_label)
	upgrades_owned_label = _label("", 15)
	prep_content.add_child(upgrades_owned_label)
	budget_label = _label("", 16)
	prep_content.add_child(budget_label)
	var prep_scroll := ScrollContainer.new()
	prep_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	prep_scroll.custom_minimum_size = Vector2(0, 170)
	prep_content.add_child(prep_scroll)
	prep_list = VBoxContainer.new()
	prep_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prep_list.add_theme_constant_override("separation", 8)
	prep_scroll.add_child(prep_list)
	var prep_actions := HBoxContainer.new()
	prep_actions.add_theme_constant_override("separation", 10)
	prep_content.add_child(prep_actions)
	prep_panel.add_theme_stylebox_override("panel", _paper_panel(Color("#f2e9d5")))
	var invest_button := _button("投資攤位")
	invest_button.pressed.connect(_show_screen.bind("invest"))
	prep_actions.add_child(invest_button)
	_paper_button(invest_button)
	var start_button := _button("開始營業")
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button.pressed.connect(_start_business)
	prep_actions.add_child(start_button)
	_paper_button(start_button, true)
	for label in [prep_heading, event_label, upgrades_owned_label, budget_label]:
		label.add_theme_color_override("font_color", PAPER_INK)
	business_panel = _panel(page, Color("#2c2336"))
	business_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var business_content := _column(business_panel)
	business_heading = _label("營業中｜點擊出餐開始製作", 23)
	business_content.add_child(business_heading)
	business_label = _label("", 17)
	business_content.add_child(business_label)
	order_label = _label("", 17)
	order_label.add_theme_color_override("font_color", Color("#ffe39a"))
	business_content.add_child(order_label)
	for slot in 2:
		var bar := ProgressBar.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.custom_minimum_size.y = 19
		bar.show_percentage = true
		bar.add_theme_stylebox_override("background", _track_style(Color("#423549")))
		bar.add_theme_stylebox_override("fill", _track_style(Color("#258275") if slot == 0 else Color("#905532")))
		business_content.add_child(bar)
		station_bars.append(bar)
	var queue_scroll := ScrollContainer.new()
	queue_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	queue_scroll.custom_minimum_size = Vector2(0, 190)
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
	summary_panel = _panel(page, Color("#382941"))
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
	upgrade_panel = _panel(page, Color("#34263d"))
	upgrade_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var upgrade_content := _column(upgrade_panel)
	upgrade_content.add_child(_label("三選一升級｜效果延續至第七晚", 24))
	upgrade_list = VBoxContainer.new()
	upgrade_list.add_theme_constant_override("separation", 12)
	upgrade_content.add_child(upgrade_list)
	shell_panel = _panel(margin, Color("#251c2b"))
	shell_list = _column(shell_panel)
	shell_list.add_theme_constant_override("separation", 14)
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
	button.add_theme_stylebox_override("pressed", _track_style(Color("#a6625b")))
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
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
	status_label.text = "第 %d／%d 晚｜現金 %d 元／目標 %d 元｜庫存 %d／%d 份｜%s" % [game.night, game.config["total_nights"], game.cash, game.config["target_cash"], game.total_stock(), game.storage_capacity(), _phase_name()]
	notice_label.text = game.notice
	prep_panel.visible = game.phase == "prep"
	_apply_prep_palette(game.phase == "prep" and screen == "play")
	if game.phase != "business" and not customer_rows.is_empty():
		for row in customer_rows.values():
			queue_list.remove_child(row)
			row.queue_free()
		customer_rows.clear()
	business_panel.visible = game.phase == "business"
	summary_panel.visible = game.phase == "summary" or game.phase == "victory" or game.phase == "defeat"
	upgrade_panel.visible = game.phase == "upgrade"
	if not upgrade_panel.visible:
		upgrades_drawn = false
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
	var event_id := str(game.event.get("id", "?"))
	if last_forecast_event != event_id:
		last_forecast_event = event_id
		var forecast: Vector2i = game.budget_forecast()
		budget_label.text = "今晚常見預算 %d–%d 元（一般客人約中間八成；特殊客人另計）" % [forecast.x, forecast.y]
	upgrades_owned_label.text = "已獲升級：" + ("、".join(PackedStringArray(game.owned_upgrades)) if not game.owned_upgrades.is_empty() else "尚無")
	if prep_rows.is_empty():
		for index in game.products.size():
			_build_product_row(index)
	for index in game.products.size():
		var row := prep_rows[index]
		var product: Dictionary = game.products[index]
		var cost: int = game.current_cost(index)
		var details: Label = row.get_child(1)
		details.text = "%s｜成本 %d｜售價 %d｜製作 %.1f 秒｜庫存 %d" % [product["name"], cost, product["price"], game.service_seconds(index), product["stock"]]
		row.get_child(2).disabled = game.cash < cost or game.total_stock() + 1 > game.storage_capacity()
		row.get_child(3).disabled = game.cash < cost * 5 or game.total_stock() + 5 > game.storage_capacity()
		row.get_child(4).disabled = int(product["price"]) <= 5


func _build_product_row(index: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	prep_list.add_child(row)
	prep_rows.append(row)
	var icon := _sprite(48)
	icon.texture = _art("hand_drawn/" + str(game.products[index]["id"]))
	icon.visible = icon.texture != null
	row.add_child(icon)
	var details := _label("", 18)
	details.add_theme_color_override("font_color", PAPER_INK)
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(details)
	var buy_one := _button("進貨 +1")
	buy_one.pressed.connect(_buy.bind(index, 1))
	row.add_child(buy_one)
	var buy_five := _button("進貨 +5")
	buy_five.pressed.connect(_buy.bind(index, 5))
	row.add_child(buy_five)
	var lower := _button("售價 −5")
	lower.pressed.connect(_price.bind(index, -5))
	row.add_child(lower)
	var raise := _button("售價 +5")
	raise.pressed.connect(_price.bind(index, 5))
	row.add_child(raise)
	for button in [buy_one, buy_five, lower, raise]:
		_paper_button(button)


func _refresh_business() -> void:
	business_label.text = "今晚：%s｜剩餘 %d 秒｜到店 %d／%d｜出餐 %d｜未成交 %d｜連續出餐 %d" % [game.event.get("name", "無"), ceili(float(game.config["night_seconds"]) - game.elapsed), game.arrivals, game.max_customers(), game.night_served, game.night_missed, game.streak]
	order_label.text = "每連續成功 %d 次獲得小費。" % game.config["streak_for_tip"]
	var cooking := PackedStringArray()
	for order in game.active_orders.values():
		cooking.append("爐%d %s %.1f 秒" % [int(order["slot"]) + 1, order["product"], order["remaining"]])
	if not cooking.is_empty():
		order_label.text = "%s｜待製作 %d 筆" % ["／".join(cooking), game.order_queue.size()]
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
		portrait.texture = _art(str(customer.get("portrait", "student")))
		item_icon.texture = _art(str(customer["product_id"]))
		portrait.modulate = Color("#ffaaa0") if float(customer["patience"]) < 3.0 else Color.WHITE
		var quantity := int(customer.get("quantity", 1))
		details.text = "%s想買%s ×%d｜預算 %d｜耐心 %d 秒｜總價 %d｜庫存 %d" % [customer["name"], product.get("name", "未上架商品"), quantity, customer["budget"], ceili(float(customer["patience"])), int(product.get("price", 0)) * quantity, available]
		var rule := str(customer.get("rule", ""))
		if not rule.is_empty():
			details.text += "\n" + rule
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
	summary_label.text = "第 %d 晚\n進貨支出：%d 元\n營業收入：%d 元\n連續出餐小費：%d 元\n特殊客人獎勵：%d 元\n攤位投資：%d 元\n攤位費：%d 元\n結餘現金：%d 元\n成功出餐：%d 人｜未成交：%d 人\n剩餘庫存：%d 份\n%s" % [game.night, game.night_spent, game.night_revenue, game.night_tips, game.night_special_rewards, game.night_investment, game.rent_paid, game.cash, game.night_served, game.night_missed, game.total_stock(), result]
	next_button.visible = game.phase == "summary"
	restart_button.visible = game.phase == "victory" or game.phase == "defeat"


func _refresh_upgrades() -> void:
	if upgrades_drawn:
		return
	upgrades_drawn = true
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
	_save()
	_show_screen("menu")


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
	station_bars[1].visible = game.station_count() > 1
	for slot in game.station_count():
		var percent := 0.0
		for order in game.active_orders.values():
			if int(order["slot"]) == slot:
				percent = 100.0 * clampf(1.0 - float(order["remaining"]) / float(order["duration"]), 0.0, 1.0)
		station_bars[slot].value = percent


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


func _new_game() -> void:
	game = GameState.new()
	_connect_game()
	_game_changed()
	_show_screen("play")


func _continue_game() -> void:
	game = GameState.new()
	saves.restore(game)
	_connect_game()
	_show_screen("play")


func _pause() -> void:
	_save()
	_show_screen("pause")


func _show_screen(destination: String) -> void:
	screen = destination
	page.visible = screen == "play"
	shell_panel.visible = not page.visible
	feedback.visible = page.visible
	feedback.process_mode = Node.PROCESS_MODE_INHERIT if page.visible else Node.PROCESS_MODE_DISABLED
	if page.visible:
		_refresh()
		return
	_apply_prep_palette(false)
	_clear_children(shell_list)
	match screen:
		"menu": _build_menu()
		"pause": _build_pause()
		"tutorial": _build_tutorial()
		"invest": _build_investments()
		"records": _build_records()
		"confirm":
			shell_list.add_child(_label("開始新的七晚挑戰？", 28))
			shell_list.add_child(_label("新挑戰會覆蓋目前的遊戲進度，歷史最高收入與成就會保留。", 19))
			_shell_button("開始新遊戲", _new_game)
			_shell_button("返回主選單", _show_screen.bind("menu"))


func _shell_button(text: String, action: Callable) -> Button:
	var button := _button(text)
	button.pressed.connect(action)
	shell_list.add_child(button)
	return button


func _build_menu() -> void:
	shell_list.add_child(_label("夜市人生", 46))
	if saves.load_failed:
		shell_list.add_child(_label("無法讀取上次的存檔。可以開始新遊戲。", 19))
	if not saves.saved_run.is_empty():
		var ended: bool = saves.saved_run["phase"] in ["victory", "defeat"]
		_shell_button("查看上局結果" if ended else "繼續遊戲｜第 %d 晚" % saves.saved_run["night"], _continue_game)
		_shell_button("新遊戲", _new_game if ended else _show_screen.bind("confirm"))
	else:
		_shell_button("新遊戲", _new_game)
	_shell_button("新手教學", _open_tutorial.bind("menu"))
	_shell_button("最高收入與成就", _show_screen.bind("records"))
	_shell_button("離開遊戲", get_tree().quit)


func _build_pause() -> void:
	shell_list.add_child(_label("遊戲已暫停", 32))
	shell_list.add_child(_label("第 %d 晚｜現金 %d 元｜庫存 %d 份" % [game.night, game.cash, game.total_stock()], 20))
	_shell_button("繼續遊戲", _show_screen.bind("play"))
	_shell_button("新手教學", _open_tutorial.bind("pause"))
	_shell_button("返回主選單", _save_and_menu)


func _save_and_menu() -> void:
	_save()
	if save_failed:
		shell_list.add_child(_label("存檔失敗，請檢查資料夾是否可寫入。", 19))
		return
	_show_screen("menu")


func _open_tutorial(back_to: String) -> void:
	tutorial_return = back_to
	_show_screen("tutorial")


func _build_tutorial() -> void:
	shell_list.add_child(_label("新手教學", 32))
	for step in [
		"1　備貨前先看今晚事件和常見預算。用現金進貨，調整售價。",
		"2　開店後，商品有庫存且價格在客人預算內，就能點出餐。請留意客人耐心和爐子的進度。",
		"3　連續成功出餐會有小費。特殊客人有各自的訂單規則與獎勵。",
		"4　結算後選一項升級。備貨時也能花現金投資攤位，投資效果會保留到第七晚。",
		"5　第七晚結算時看現金是否達標。Esc 可以暫停，遊戲會自動儲存進度。",
	]:
		shell_list.add_child(_label(step, 20))
	_shell_button("完成教學", _close_tutorial)


func _close_tutorial() -> void:
	saves.profile["tutorial_done"] = true
	if tutorial_return == "menu":
		saves.write()
	else:
		save_dirty = true
		_save()
	_show_screen(tutorial_return)


func _build_investments() -> void:
	shell_list.add_child(_label("投資攤位", 32))
	investment_buttons.clear()
	for item in game.investments:
		shell_list.add_child(_label(str(item["description"]), 19))
		investment_buttons[item["id"]] = _shell_button("", _invest.bind(str(item["id"])))
	_shell_button("返回備貨", _show_screen.bind("play"))
	_refresh_investments()


func _refresh_investments() -> void:
	for item in game.investments:
		var button: Button = investment_buttons[item["id"]]
		var owned: bool = item["id"] in game.owned_investments
		var cost := int(item["cost"])
		button.disabled = owned or game.cash < cost
		button.text = "%s｜%s" % [item["name"], "已投資" if owned else "%d 元%s" % [cost, "・現金不足" if game.cash < cost else ""]]


func _invest(id: String) -> void:
	game.buy_investment(id)


func _build_records() -> void:
	shell_list.add_child(_label("最高收入與成就", 32))
	shell_list.add_child(_label("最高單晚收入 %d 元（含小費與特殊客人獎勵）" % saves.profile["best_income"], 21))
	for id in StallSave.ACHIEVEMENTS:
		var earned: bool = id in saves.profile["achievements"]
		shell_list.add_child(_label("%s　%s" % ["已達成" if earned else "未達成", StallSave.ACHIEVEMENTS[id]], 19))
	_shell_button("返回主選單", _show_screen.bind("menu"))


func _paper_panel(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color("#88755c")
	style.set_border_width_all(1)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	return style


func _paper_button(button: Button, primary := false) -> void:
	var normal := _paper_panel(Color("#62654a") if primary else Color("#e6d8ba"))
	var hover := _paper_panel(Color("#747659") if primary else Color("#d7c5a0"))
	var pressed := _paper_panel(Color("#4a4d37") if primary else Color("#c6b18a"))
	var disabled := _paper_panel(Color("#e4ddcc"))
	for style in [normal, hover, pressed, disabled]:
		style.content_margin_top = 5
		style.content_margin_bottom = 5
		style.content_margin_left = 8
		style.content_margin_right = 8
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color("#fffbe9") if primary else PAPER_INK)
	button.add_theme_color_override("font_disabled_color", Color("#756b5d"))


func _apply_prep_palette(enabled: bool) -> void:
	if enabled == paper_prepared:
		return
	paper_prepared = enabled
	background.texture = PREP_PAPER if enabled else STALL_ART
	background.modulate = Color.WHITE if enabled else Color("#918292")
	if enabled:
		header.add_theme_stylebox_override("panel", _paper_panel(Color("#f2e9d5")))
		_paper_button(save_now_button)
	else:
		var style := _paper_panel(Color("#231b2b"))
		style.set_corner_radius_all(12)
		style.set_border_width_all(0)
		header.add_theme_stylebox_override("panel", style)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var colors := {"normal": "#493349", "hover": "#6b4353", "pressed": "#a6625b", "disabled": "#302836"}
			save_now_button.add_theme_stylebox_override(state, _track_style(Color(colors[state])))
		for state in ["font_color", "font_hover_color", "font_focus_color"]:
			save_now_button.remove_theme_color_override(state)
		save_now_button.add_theme_color_override("font_pressed_color", Color.WHITE)
		save_now_button.add_theme_color_override("font_disabled_color", Color("#c3a9bb"))
	game_title.add_theme_color_override("font_color", PAPER_INK if enabled else Color("#f6f4ee"))
	status_label.add_theme_color_override("font_color", PAPER_INK if enabled else Color("#f6f4ee"))
	notice_label.add_theme_color_override("font_color", PAPER_MUTED if enabled else Color("#ffe39a"))
