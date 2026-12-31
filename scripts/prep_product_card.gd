extends PanelContainer

var buy_one: Button
var buy_five: Button
var lower: Button
var raise: Button
var refund_button: Button
var price: Label
var stock: Label
var details: Label


func _init(product: Dictionary, texture: Texture2D) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var panel_style := _button_box(Color("#262439"))
	panel_style.border_color = Color("#655061").lerp(Color.html(str(product.get("color", "#ed8b62"))), 0.42)
	panel_style.set_border_width_all(1)
	panel_style.border_width_top = 2
	panel_style.content_margin_left = 12
	panel_style.content_margin_right = 12
	panel_style.content_margin_top = 8
	panel_style.content_margin_bottom = 8
	add_theme_stylebox_override("panel", panel_style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	add_child(column)
	var display := HBoxContainer.new()
	display.add_theme_constant_override("separation", 12)
	column.add_child(display)
	var icon := TextureRect.new()
	icon.texture = texture
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(70, 70)
	display.add_child(icon)
	var information := VBoxContainer.new()
	information.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	information.add_theme_constant_override("separation", 0)
	display.add_child(information)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 6)
	information.add_child(heading)
	var title := _text(str(product["name"]), 23, Color("#fff1de"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	details = _text("", 17, Color("#eee0ed"))
	heading.add_child(details)
	var figures := HBoxContainer.new()
	figures.add_theme_constant_override("separation", 18)
	information.add_child(figures)
	price = _text("", 23, Color("#ffcd80"))
	price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	figures.add_child(price)
	stock = _text("", 22, Color("#94ddc4"))
	stock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	figures.add_child(stock)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 7)
	column.add_child(controls)
	buy_one = _action("進貨 +1", controls)
	buy_five = _action("進貨 +5", controls)
	lower = _action("售價 −5", controls)
	raise = _action("售價 +5", controls)
	refund_button = _action("退貨", controls)
	for button in [buy_one, buy_five]:
		paint(button, Color("#a95329"), Color("#ce7139"), Color("#743920"))
	for button in [lower, raise, refund_button]:
		paint(button, Color("#393345"), Color("#54415a"), Color("#694655"))


func update(product: Dictionary, cost: int, seconds: float, cash: int, free_space: int, receipt: Dictionary = {}) -> void:
	price.text = "售價 %d 元" % product["price"]
	stock.text = "庫存 %d 份" % product["stock"]
	details.text = "成本 %d 元　・　製作 %.1f 秒" % [cost, seconds]
	buy_one.disabled = cash < cost or free_space < 1
	buy_five.disabled = cash < cost * 5 or free_space < 5
	lower.disabled = int(product["price"]) <= 5
	refund_button.disabled = receipt.is_empty()
	refund_button.tooltip_text = "只能退回今晚尚未開店的進貨" if receipt.is_empty() else "退回 %d 份，原價退 %d 元" % [receipt["units"], receipt["paid"]]


func _action(title: String, parent: HBoxContainer) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 32
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 15)
	parent.add_child(button)
	return button


func _text(value: String, size_px: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = value
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	return label


static func _button_box(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(7)
	return style


static func paint(button: Button, normal: Color, hover: Color, pressed: Color) -> void:
	button.add_theme_stylebox_override("normal", _button_box(normal))
	button.add_theme_stylebox_override("hover", _button_box(hover))
	button.add_theme_stylebox_override("pressed", _button_box(pressed))
	button.add_theme_stylebox_override("disabled", _button_box(Color("#38313d")))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color("#fff4e4"))
	button.add_theme_color_override("font_disabled_color", Color("#9a8da1"))
