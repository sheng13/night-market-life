extends Control

const CUES := {
	&"serve": "res://audio/serve.wav",
	&"cash": "res://audio/cash.wav",
	&"angry": "res://audio/angry.wav",
	&"victory": "res://audio/victory.wav",
}
const COLORS := {
	&"serve": Color("#86e2cd"),
	&"cash": Color("#ffd575"),
	&"angry": Color("#ff9587"),
	&"victory": Color("#ffc769"),
}

var players: Dictionary = {}
var font: Font
var effects: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = get_theme_default_font()
	for cue in CUES:
		var player := AudioStreamPlayer.new()
		player.stream = load(CUES[cue])
		player.volume_db = -7.0
		player.max_polyphony = 4
		add_child(player)
		players[cue] = player
	set_process(false)


func play(cue: StringName, text: String, at: Vector2, sprite: Texture2D = null) -> void:
	var player: AudioStreamPlayer = players[cue]
	player.play()
	effects.append({
		"cue": cue, "text": text, "origin": at, "elapsed": 0.0, "sprite": sprite,
		"duration": 2.4 if cue == &"victory" else 1.15,
	})
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	for i in range(effects.size() - 1, -1, -1):
		effects[i]["elapsed"] += delta
		if effects[i]["elapsed"] >= effects[i]["duration"]:
			effects.remove_at(i)
	queue_redraw()
	set_process(not effects.is_empty())


func _draw() -> void:
	for effect in effects:
		var cue: StringName = effect["cue"]
		var victory := cue == &"victory"
		var angry := cue == &"angry"
		var t := float(effect["elapsed"]) / float(effect["duration"])
		var origin: Vector2 = effect["origin"]
		var tint: Color = COLORS[cue]
		tint.a = 1.0 - smoothstep(0.50, 1.0, t)
		var offset := Vector2(sin(t * 38.0) * 10.0 if angry else 0.0, (-28.0 if victory else -12.0) * t)
		var font_size := 42 if victory else 21
		var label: String = effect["text"]
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var at := origin + offset - Vector2(width * 0.5, 0)
		draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 7, Color(0.09, 0.05, 0.08, tint.a))
		draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, tint)
		var sprite: Texture2D = effect["sprite"]
		if sprite != null:
			var icon_at := at + Vector2(-47, -32 - 12 * sin(PI * t))
			draw_texture_rect(sprite, Rect2(icon_at, Vector2(38, 38)), false, Color(1.0, 1.0, 1.0, tint.a))
		for i in (24 if victory else 6):
			var direction := Vector2.from_angle(float(i) * 2.4)
			var distance := (20.0 + 120.0 * t) if victory else (12.0 + 29.0 * t)
			var point := origin + direction * distance - Vector2(0, 9)
			var dot_color := tint if i % 2 == 0 else Color(0.99, 0.53, 0.52, tint.a)
			if cue == &"cash":
				draw_circle(point + offset, 3.5, Color(1.0, 0.8, 0.4, dot_color.a))
			else:
				draw_line(point, point + direction * (8.0 if victory else 4.0), dot_color, 2.5)

