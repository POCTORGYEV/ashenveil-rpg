extends Node
## Главное меню: новая игра / продолжить / справка.

const MAIN_PATH := "res://scenes/main.tscn"

var continue_btn: Button = null
var help_label: Label = null

func _ready() -> void:
	_build_ui()

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.04, 0.1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# декоративные «звёзды»
	for i in 24:
		var dot := Polygon2D.new()
		dot.polygon = _circle(randf_range(1.0, 3.0))
		dot.position = Vector2(randf_range(0, 1280), randf_range(0, 720))
		dot.color = Color(1, 1, 1, randf_range(0.15, 0.5))
		add_child(dot)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(460, 380)
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)

	var title := Label.new()
	title.text = "ПЕПЕЛЬНАЯ ВУАЛЬ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color(0.85, 0.75, 1.0))
	box.add_child(title)

	var sub := Label.new()
	sub.text = "Магия мира выцветает. Ты — последний маг Ордена Пепла."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_color_override("font_color", Color(0.7, 0.68, 0.8))
	box.add_child(sub)

	var b_new := Button.new()
	b_new.text = "Новая игра"
	b_new.custom_minimum_size = Vector2(0, 44)
	b_new.pressed.connect(_on_new_game)
	box.add_child(b_new)

	continue_btn = Button.new()
	continue_btn.text = "Продолжить"
	continue_btn.custom_minimum_size = Vector2(0, 44)
	continue_btn.disabled = not SaveSys.has_save()
	continue_btn.pressed.connect(_on_continue)
	box.add_child(continue_btn)

	var b_help := Button.new()
	b_help.text = "Как играть"
	b_help.custom_minimum_size = Vector2(0, 40)
	b_help.pressed.connect(func(): help_label.visible = not help_label.visible)
	box.add_child(b_help)

	help_label = Label.new()
	help_label.text = (
		"Управление: WASD / стрелки — движение (на телефоне — джойстик).\n" +
		"Q, F, R, T, G, Y — заклинания (или кнопки справа внизу).\n" +
		"E — разговор с NPC. Esc — пауза.\n\n" +
		"Убивайте врагов за опыт: каждый уровень даёт очко навыка.\n" +
		"Тратьте очки в панели «Скиллы» (6 заклинаний, 3 уровня каждое).\n" +
		"Выполняйте задания у NPC — сюжетные и динамические («Штурмы» со временем).\n" +
		"4 акта, 4 босса. Зелья падают с врагов или покупаются у хранителей."
	)
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_label.add_theme_font_size_override("font_size", 13)
	help_label.add_theme_color_override("font_color", Color(0.75, 0.73, 0.82))
	help_label.visible = false
	box.add_child(help_label)

static func _circle(r: float, n := 8) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts

func _on_new_game() -> void:
	Game.reset_run()
	SaveSys.delete_save()
	get_tree().change_scene_to_file(MAIN_PATH)

func _on_continue() -> void:
	if SaveSys.load_game():
		get_tree().change_scene_to_file(MAIN_PATH)
