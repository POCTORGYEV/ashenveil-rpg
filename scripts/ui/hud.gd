extends CanvasLayer
## HUD: статы, квесты, скиллы (десктоп-кнопки + кулдауны), тач-джойстик, диалоги.

signal pause_requested

const SKILL_BUTTONS := [
	["fireball", "Огонь\n[Q]"],
	["frost_nova", "Лёд\n[F]"],
	["chain_lightning", "Молния\n[R]"],
	["heal", "Исцеление\n[T]"],
	["shield", "Щит\n[G]"],
	["meteor", "Метеор\n[Y]"],
]

var world: Node2D = null

# узлы UI (создаются в _ready)
var level_label: Label
var hp_bar: ProgressBar
var mp_bar: ProgressBar
var xp_bar: ProgressBar
var hp_label: Label
var mp_label: Label
var xp_label: Label
var res_label: Label
var quest_box: VBoxContainer
var boss_bar: ProgressBar
var boss_label: Label
var toast_label: Label
var action_btn: Button
var dialogue_panel: PanelContainer
var dlg_name: Label
var dlg_text: RichTextLabel
var dlg_options: HBoxContainer
var dlg_next: Button
var skill_panel: PanelContainer
var skill_rows: VBoxContainer
var artifacts_box: VBoxContainer
var alch_box: VBoxContainer
var inv_panel: PanelContainer
var inv_box: VBoxContainer
var potion_heal_btn: Button
var potion_mana_btn: Button
var points_label: Label
var _skill_buttons := {}   # id -> Button
var _cd_labels := {}       # id -> Label
var _skill_lvl_labels := {}  # id -> Label (уровень в панели)
var _skill_up_btns := {}     # id -> Button (+1)

# состояние диалога
var _dlg_lines: Array = []
var _dlg_idx := 0
var _dlg_options: Array = []

# тосты
var _toast_queue: Array = []
var _toast_timer := 0.0

class Joystick extends Control:
	var base_r := 54.0
	var knob_r := 32.0
	var vec := Vector2.ZERO
	var _knob_pos := Vector2.ZERO
	var _touch_id := -1
	var _mouse_down := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE

	func _gui_input(event: InputEvent) -> void:
		# .position у GUI-событий — в координатах окна; переводим в локальные
		if event is InputEventScreenTouch:
			var t := event as InputEventScreenTouch
			if t.pressed and _touch_id < 0:
				_touch_id = t.index
				_update(t.position - global_position)
			elif not t.pressed and t.index == _touch_id:
				_release()
		elif event is InputEventScreenDrag:
			var d := event as InputEventScreenDrag
			if d.index == _touch_id:
				_update(d.position - global_position)
		elif event is InputEventMouseButton:
			# мышь (десктоп/браузер): левая кнопка — «палец»
			var m := event as InputEventMouseButton
			if m.button_index == MOUSE_BUTTON_LEFT:
				if m.pressed and not _mouse_down:
					_mouse_down = true
					_update(m.position - global_position)
				elif not m.pressed and _mouse_down:
					_release()
		elif event is InputEventMouseMotion:
			if _mouse_down:
				_update((event as InputEventMouseMotion).position - global_position)

	func _update(pos: Vector2) -> void:
		var c := size / 2.0
		var off := pos - c
		if off.length() > base_r:
			off = off.normalized() * base_r
		_knob_pos = c + off
		vec = (off / base_r) if off.length() > 4.0 else Vector2.ZERO
		Game.touch_move = vec
		queue_redraw()

	func _release() -> void:
		_touch_id = -1
		_mouse_down = false
		_knob_pos = size / 2.0
		vec = Vector2.ZERO
		Game.touch_move = Vector2.ZERO
		queue_redraw()

	func _draw() -> void:
		var c := size / 2.0 if size != Vector2.ZERO else Vector2(130, 130)
		draw_circle(c, base_r, Color(1, 1, 1, 0.1))
		draw_arc(c, base_r, 0, TAU, 48, Color(1, 1, 1, 0.25), 2.0)
		var kp := _knob_pos if _touch_id >= 0 else c
		if kp == Vector2.ZERO:
			kp = c
		draw_circle(kp, knob_r, Color(1, 1, 1, 0.3))

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	Game.game_message.connect(_push_toast)
	Game.leveled_up.connect(func(l): _push_toast("Уровень %d! +1 очко навыка" % l))
	Game.quest_accepted.connect(func(q):
		_push_toast("Задание принято: %s" % _quest_title(q))
		_rebuild_quest_box())
	Game.quest_progress.connect(func(_id, _done, _total): _rebuild_quest_box())
	Game.quest_completed.connect(func(q):
		_push_toast("Задание выполнено: %s (+%d XP)" % [_quest_title(q), int(q.get("reward_xp", 0))])
		_rebuild_quest_box())
	Game.quest_failed.connect(func(q):
		_push_toast("Время вышло: %s" % _quest_title(q))
		_rebuild_quest_box())
	Game.artifact_gained.connect(func(_id): _rebuild_artifacts_section())
	Game.alchemy_upgraded.connect(func(_id, _lvl): _rebuild_alch_section())
	Game.potion_changed.connect(func(_k, _c): _refresh_potion_buttons())
	_build_ui()

# ---------------------------------------------------------------- построение UI

func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.06, 0.12, 0.94)
	sb.set_border_width_all(1)
	sb.border_color = Color(0.45, 0.35, 0.7, 0.8)
	sb.set_corner_radius_all(8)
	return sb

func _build_ui() -> void:
	# --- верх слева: статы (абсолютные координаты) ---
	level_label = Label.new()
	level_label.text = "Ур. 1 — Маг Пепла"
	level_label.position = Vector2(14, 8)
	level_label.add_theme_font_size_override("font_size", 15)
	level_label.add_theme_color_override("font_color", Color(1, 0.95, 0.8))
	add_child(level_label)

	hp_bar = _make_bar(Color(0.85, 0.25, 0.3))
	hp_bar.position = Vector2(14, 36)
	hp_label = _bar_label("HP", Vector2(262, 37))
	mp_bar = _make_bar(Color(0.3, 0.5, 0.95))
	mp_bar.position = Vector2(14, 58)
	mp_label = _bar_label("MP", Vector2(262, 59))
	xp_bar = _make_bar(Color(0.9, 0.75, 0.3))
	xp_bar.position = Vector2(14, 80)
	xp_bar.custom_minimum_size = Vector2(240, 10)
	xp_label = _bar_label("XP", Vector2(262, 79))

	res_label = Label.new()
	res_label.text = "Золото: 0 | Зелья: 0 | Мана-зелья: 0"
	res_label.position = Vector2(14, 96)
	res_label.add_theme_font_size_override("font_size", 12)
	res_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	add_child(res_label)

	# --- босс-бар (верх по центру) ---
	boss_label = Label.new()
	boss_label.text = ""
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_label.position = Vector2(440, 8)
	boss_label.size = Vector2(400, 18)
	add_child(boss_label)
	boss_bar = ProgressBar.new()
	boss_bar.position = Vector2(440, 26)
	boss_bar.size = Vector2(400, 12)
	boss_bar.show_percentage = false
	boss_bar.add_theme_color_override("fill_color", Color(0.9, 0.3, 0.5))
	add_child(boss_bar)

	# --- тост (верх по центру ниже босс-бара) ---
	toast_label = Label.new()
	toast_label.text = ""
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.position = Vector2(340, 52)
	toast_label.size = Vector2(600, 22)
	toast_label.add_theme_font_size_override("font_size", 15)
	toast_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	add_child(toast_label)

	# --- верх справа: кнопки + квесты ---
	var top_right := VBoxContainer.new()
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.position = Vector2(-330, 10)
	top_right.size = Vector2(316, 40)
	add_child(top_right)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	top_right.add_child(row)

	var inv_btn := Button.new()
	inv_btn.text = "Рюкзак"
	inv_btn.custom_minimum_size = Vector2(90, 34)
	inv_btn.pressed.connect(_toggle_inventory)
	row.add_child(inv_btn)

	var skills_btn := Button.new()
	skills_btn.text = "Скиллы"
	skills_btn.custom_minimum_size = Vector2(90, 34)
	skills_btn.pressed.connect(_toggle_skill_panel)
	row.add_child(skills_btn)

	var pause_btn := Button.new()
	pause_btn.text = "Пауза"
	pause_btn.custom_minimum_size = Vector2(70, 34)
	pause_btn.pressed.connect(func(): pause_requested.emit())
	row.add_child(pause_btn)

	# --- зелья: кнопки активации (работают в любой момент) ---
	var pot_row := HBoxContainer.new()
	pot_row.alignment = BoxContainer.ALIGNMENT_END
	top_right.add_child(pot_row)

	potion_heal_btn = Button.new()
	potion_heal_btn.text = "Зелье ×%d" % int(Game.potions_heal)
	potion_heal_btn.custom_minimum_size = Vector2(104, 34)
	potion_heal_btn.pressed.connect(func(): _use_potion("heal"))
	pot_row.add_child(potion_heal_btn)

	potion_mana_btn = Button.new()
	potion_mana_btn.text = "Мана ×%d" % int(Game.potions_mana)
	potion_mana_btn.custom_minimum_size = Vector2(104, 34)
	potion_mana_btn.pressed.connect(func(): _use_potion("mana"))
	pot_row.add_child(potion_mana_btn)

	_refresh_potion_buttons()

	var quest_panel := PanelContainer.new()
	quest_panel.add_theme_stylebox_override("panel", _panel_style())
	top_right.add_child(quest_panel)
	quest_box = VBoxContainer.new()
	quest_box.add_theme_constant_override("separation", 2)
	quest_panel.add_child(quest_box)
	_rebuild_quest_box()

	# --- джойстик (низ слева, тач) ---
	var joy := Joystick.new()
	joy.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joy.position = Vector2(16, -250)
	joy.size = Vector2(240, 230)
	add_child(joy)

	# --- кнопка «Действие» (контекстная, рядом с джойстиком) ---
	action_btn = Button.new()
	action_btn.text = "Действие"
	action_btn.custom_minimum_size = Vector2(110, 44)
	action_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	action_btn.position = Vector2(268, -96)
	action_btn.visible = false
	action_btn.pressed.connect(func():
		if world != null and is_instance_valid(world):
			world.try_interact()
	)
	add_child(action_btn)

	# --- кнопки скиллов (низ справа) ---
	var skills_row := HBoxContainer.new()
	skills_row.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	skills_row.position = Vector2(-700, -84)
	skills_row.size = Vector2(690, 70)
	add_child(skills_row)

	for sb in SKILL_BUTTONS:
		var id := str(sb[0])
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_END
		skills_row.add_child(col)
		var cd_label := Label.new()
		cd_label.text = ""
		cd_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cd_label.custom_minimum_size = Vector2(0, 14)
		cd_label.add_theme_font_size_override("font_size", 12)
		cd_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
		col.add_child(cd_label)
		var btn := Button.new()
		btn.text = str(sb[1])
		btn.custom_minimum_size = Vector2(96, 48)
		btn.pressed.connect(func(): _cast(id))
		col.add_child(btn)
		_skill_buttons[id] = btn
		_cd_labels[id] = cd_label

	# --- диалог (низ по центру) ---
	dialogue_panel = PanelContainer.new()
	dialogue_panel.add_theme_stylebox_override("panel", _panel_style())
	dialogue_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dialogue_panel.offset_left = 140
	dialogue_panel.offset_right = -140
	dialogue_panel.offset_top = -260
	dialogue_panel.offset_bottom = 0
	dialogue_panel.visible = false
	add_child(dialogue_panel)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 8)
	dialogue_panel.add_child(dv)

	dlg_name = Label.new()
	dlg_name.text = ""
	dlg_name.add_theme_font_size_override("font_size", 16)
	dlg_name.add_theme_color_override("font_color", Color(0.9, 0.8, 1.0))
	dv.add_child(dlg_name)

	dlg_text = RichTextLabel.new()
	dlg_text.bbcode_enabled = false
	dlg_text.scroll_active = false
	dlg_text.custom_minimum_size = Vector2(0, 70)
	dv.add_child(dlg_text)

	var drow := HBoxContainer.new()
	drow.alignment = BoxContainer.ALIGNMENT_END
	dv.add_child(drow)

	dlg_options = HBoxContainer.new()
	dlg_options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dlg_options.visible = false
	drow.add_child(dlg_options)

	dlg_next = Button.new()
	dlg_next.text = "Далее"
	dlg_next.custom_minimum_size = Vector2(100, 36)
	dlg_next.pressed.connect(_dlg_advance)
	drow.add_child(dlg_next)

	# --- панель скиллов (центр) ---
	skill_panel = PanelContainer.new()
	skill_panel.add_theme_stylebox_override("panel", _panel_style())
	skill_panel.set_anchors_preset(Control.PRESET_CENTER)
	skill_panel.position = Vector2(-320, -290)
	skill_panel.size = Vector2(640, 580)
	skill_panel.visible = false
	add_child(skill_panel)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 10)
	skill_panel.add_child(sv)

	var srow := HBoxContainer.new()
	sv.add_child(srow)
	points_label = Label.new()
	points_label.text = "Очки навыков: 0"
	points_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	points_label.add_theme_font_size_override("font_size", 15)
	points_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	srow.add_child(points_label)
	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.pressed.connect(_toggle_skill_panel)
	srow.add_child(close_btn)

	skill_rows = VBoxContainer.new()
	skill_rows.add_theme_constant_override("separation", 8)
	sv.add_child(skill_rows)
	_build_skill_rows()

	# --- артефакты (постоянные бонусы) ---
	var art_header := Label.new()
	art_header.text = "Артефакты"
	art_header.add_theme_font_size_override("font_size", 14)
	art_header.add_theme_color_override("font_color", Color(0.85, 0.7, 1.0))
	sv.add_child(art_header)
	artifacts_box = VBoxContainer.new()
	artifacts_box.add_theme_constant_override("separation", 2)
	sv.add_child(artifacts_box)

	# --- алхимия (улучшения у Гранн) ---
	var alch_header := Label.new()
	alch_header.text = "Алхимия"
	alch_header.add_theme_font_size_override("font_size", 14)
	alch_header.add_theme_color_override("font_color", Color(0.5, 0.85, 0.75))
	sv.add_child(alch_header)
	alch_box = VBoxContainer.new()
	alch_box.add_theme_constant_override("separation", 2)
	sv.add_child(alch_box)

	# --- инвентарь (центр, по кнопке «Рюкзак») ---
	inv_panel = PanelContainer.new()
	inv_panel.add_theme_stylebox_override("panel", _panel_style())
	inv_panel.set_anchors_preset(Control.PRESET_CENTER)
	inv_panel.position = Vector2(-300, -270)
	inv_panel.size = Vector2(600, 540)
	inv_panel.visible = false
	add_child(inv_panel)

	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 10)
	inv_panel.add_child(iv)

	var irow := HBoxContainer.new()
	iv.add_child(irow)
	var ititle := Label.new()
	ititle.text = "Инвентарь"
	ititle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ititle.add_theme_font_size_override("font_size", 16)
	irow.add_child(ititle)
	var iclose := Button.new()
	iclose.text = "Закрыть"
	iclose.pressed.connect(_toggle_inventory)
	irow.add_child(iclose)

	inv_box = VBoxContainer.new()
	iv.add_child(inv_box)

func _make_bar(color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(240, 16)
	bar.show_percentage = false
	bar.max_value = 100.0
	bar.value = 100.0
	bar.add_theme_color_override("fill_color", color)
	add_child(bar)
	return bar

func _bar_label(prefix: String, pos: Vector2) -> Label:
	var l := Label.new()
	l.text = prefix
	l.position = pos
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	add_child(l)
	return l

func _cast(id: String) -> void:
	var p := _player()
	if p != null and is_instance_valid(p):
		p.try_cast(id)

func _player() -> CharacterBody2D:
	return get_tree().get_first_node_in_group("player") as CharacterBody2D

# ---------------------------------------------------------------- привязка к миру

func setup(w: Node2D) -> void:
	world = w
	dialogue_panel.visible = false
	_dlg_lines = []
	_rebuild_quest_box()

# ---------------------------------------------------------------- цикл

func _process(delta: float) -> void:
	var p := _player()
	if p != null and is_instance_valid(p):
		hp_bar.max_value = p.max_hp
		hp_bar.value = p.hp
		hp_label.text = "HP %d/%d" % [int(p.hp), int(p.max_hp)]
		mp_bar.max_value = p.max_mp
		mp_bar.value = p.mp
		mp_label.text = "MP %d/%d" % [int(p.mp), int(p.max_mp)]
		level_label.text = "Ур. %d — Маг Пепла" % Game.level
		var mats_total := 0
		for k in Game.materials.keys():
			mats_total += int(Game.materials[k])
		res_label.text = "Золото: %d | Зелья: %d | Мана-зелья: %d | Материалы: %d" % [Game.gold, Game.potions_heal, Game.potions_mana, mats_total]

	xp_bar.max_value = float(Game.xp_to_next())
	xp_bar.value = float(mini(Game.xp, Game.xp_to_next()))
	xp_label.text = "XP %d/%d" % [Game.xp, Game.xp_to_next()]

	# босс-бар
	if world != null and is_instance_valid(world) and world.boss_active and world.boss_node != null and is_instance_valid(world.boss_node):
		var b: Node2D = world.boss_node
		boss_bar.visible = true
		boss_label.visible = true
		boss_bar.max_value = b.max_hp
		boss_bar.value = b.hp
		boss_label.text = str(b.boss_name)
	else:
		boss_bar.visible = false
		boss_label.visible = false

	# кулдауны скиллов
	for id in _skill_buttons.keys():
		var btn: Button = _skill_buttons[id]
		var cd_label: Label = _cd_labels[id]
		if p == null or not is_instance_valid(p):
			cd_label.text = ""
			continue
		var lvl := Game.skill_level(id)
		var cd := float(p.skill_cd.get(id, 0.0))
		if lvl <= 0:
			btn.modulate = Color(0.55, 0.55, 0.6)
			cd_label.text = "не выучено"
		elif cd > 0.0:
			btn.modulate = Color(0.75, 0.75, 0.8)
			cd_label.text = "%.1f" % cd
		else:
			btn.modulate = Color.WHITE
			cd_label.text = ""

	# контекстная кнопка действия
	if world != null and is_instance_valid(world):
		action_btn.visible = world.can_interact()

	# тосты
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.text = ""
			_next_toast()

	# ввод (не во время паузы — кроме самой паузы)
	var paused := get_tree().paused
	if Input.is_action_just_pressed("pause_menu"):
		pause_requested.emit()
	if not paused and dialogue_panel.visible == false and skill_panel.visible == false:
		for i in 6:
			if Input.is_action_just_pressed("skill_%d" % (i + 1)):
				_cast(str(SKILL_BUTTONS[i][0]))
		if Input.is_action_just_pressed("interact") and world != null and is_instance_valid(world):
			world.try_interact()

# ---------------------------------------------------------------- квесты

func _quest_title(q: Dictionary) -> String:
	var t := str(q.get("title", ""))
	if t != "":
		return t
	return QuestGen.story_quest_text(q)

func _rebuild_quest_box() -> void:
	for c in quest_box.get_children():
		c.queue_free()
	var title := Label.new()
	title.text = "Задания"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.7))
	quest_box.add_child(title)

	if Game.active_quests.is_empty():
		var none := Label.new()
		none.text = "— нет активных —"
		none.add_theme_font_size_override("font_size", 12)
		none.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
		quest_box.add_child(none)
		return

	for q in Game.active_quests:
		var l := Label.new()
		l.text = "%s — %d/%d" % [_quest_title(q), int(q.get("done", 0)), int(q.get("count", 0))]
		l.add_theme_font_size_override("font_size", 12)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		quest_box.add_child(l)

# ---------------------------------------------------------------- диалог

func open_dialogue(act: int, kind := "story") -> void:
	var d: Dictionary
	var npc_name := ""
	match kind:
		"merchant":
			d = QuestGen.get_merchant_dialogue()
			npc_name = QuestGen.MERCHANT_NAME
		"alch":
			d = QuestGen.get_alch_dialogue()
			npc_name = QuestGen.ALCHEMIST_NAME
		_:
			d = QuestGen.get_npc_dialogue(act)
			npc_name = str(QuestGen.NPC_NAMES[act])
	_dlg_lines = d["lines"]
	_dlg_idx = 0
	_dlg_options = d["options"]
	dlg_name.text = npc_name
	for c in dlg_options.get_children():
		c.queue_free()
	dlg_options.visible = false
	dlg_next.visible = true
	dialogue_panel.visible = true
	_show_line()

func _show_line() -> void:
	if _dlg_idx < _dlg_lines.size():
		dlg_text.text = str(_dlg_lines[_dlg_idx])
	else:
		dlg_options.visible = true
		dlg_next.visible = false
		for opt in _dlg_options:
			var b := Button.new()
			b.text = str(opt["text"])
			b.custom_minimum_size = Vector2(0, 36)
			b.pressed.connect(func(): _choose_option(opt))
			dlg_options.add_child(b)

func _dlg_advance() -> void:
	_dlg_idx += 1
	_show_line()

func _choose_option(opt: Dictionary) -> void:
	if world != null and is_instance_valid(world):
		world.handle_option(opt)
	dialogue_panel.visible = false

# ---------------------------------------------------------------- скиллы

func _toggle_skill_panel() -> void:
	skill_panel.visible = not skill_panel.visible
	if skill_panel.visible:
		_refresh_skill_rows()
		_rebuild_artifacts_section()
		_rebuild_alch_section()

func _build_skill_rows() -> void:
	for c in skill_rows.get_children():
		c.queue_free()
	var order := ["fireball", "frost_nova", "chain_lightning", "heal", "shield", "meteor"]
	for id in order:
		var info: Dictionary = Game.SKILLS[id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		skill_rows.add_child(row)

		var txt := VBoxContainer.new()
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(txt)
		var name_l := Label.new()
		name_l.text = str(info["name"])
		name_l.add_theme_font_size_override("font_size", 14)
		txt.add_child(name_l)
		var desc_l := Label.new()
		desc_l.text = str(info["desc"])
		desc_l.add_theme_font_size_override("font_size", 11)
		desc_l.add_theme_color_override("font_color", Color(0.7, 0.7, 0.8))
		txt.add_child(desc_l)

		var lvl_l := Label.new()
		lvl_l.text = "—"
		lvl_l.custom_minimum_size = Vector2(90, 0)
		lvl_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(lvl_l)
		_skill_lvl_labels[id] = lvl_l

		var btn := Button.new()
		btn.text = "+1"
		btn.custom_minimum_size = Vector2(52, 32)
		btn.pressed.connect(func():
			if Game.spend_skill_point(id):
				_refresh_skill_rows()
		)
		row.add_child(btn)
		_skill_up_btns[id] = btn

func _refresh_skill_rows() -> void:
	points_label.text = "Очки навыков: %d" % Game.skill_points
	for id in _skill_lvl_labels.keys():
		var info: Dictionary = Game.SKILLS[id]
		var lvl := Game.skill_level(id)
		var lvl_label: Label = _skill_lvl_labels[id]
		lvl_label.text = ("ур. %d/%d" % [lvl, int(info["max_level"])]) if lvl > 0 else "не выучено"
		var btn: Button = _skill_up_btns[id]
		btn.disabled = Game.skill_points <= 0 or lvl >= int(info["max_level"])
	# подсветка кнопок скиллов
	for id in _skill_buttons.keys():
		_skill_buttons[id].modulate = Color.WHITE if Game.skill_level(id) > 0 else Color(0.55, 0.55, 0.6)

func _rebuild_artifacts_section() -> void:
	if artifacts_box == null:
		return
	for c in artifacts_box.get_children():
		c.queue_free()
	var ids: Array = Game.artifacts.duplicate()
	if ids.is_empty():
		var none := Label.new()
		none.text = "— пока нет (падают с врагов, боссы — гарантированно) —"
		none.add_theme_font_size_override("font_size", 11)
		none.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
		artifacts_box.add_child(none)
		return
	for id in ids:
		var a: Dictionary = QuestGen.ARTIFACTS.get(str(id), {})
		var l := Label.new()
		l.text = "◆ %s — %s" % [str(a.get("name", str(id))), str(a.get("desc", ""))]
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", Color(0.85, 0.75, 1.0))
		artifacts_box.add_child(l)

func _rebuild_alch_section() -> void:
	if alch_box == null:
		return
	for c in alch_box.get_children():
		c.queue_free()
	var order := ["vitality", "manaflow", "wisdom", "fortune"]
	for id in order:
		var info: Dictionary = QuestGen.ALCHEMY.get(id, {})
		if info.is_empty():
			continue
		var lvl := int(Game.alch.get(id, 0))
		var l := Label.new()
		l.text = "%s — ур. %d/%d (%s)" % [str(info["name"]), lvl, int(info["max"]), str(info["desc"])]
		l.add_theme_font_size_override("font_size", 12)
		var c: Color = Color(0.55, 0.9, 0.8) if lvl > 0 else Color(0.6, 0.6, 0.65)
		l.add_theme_color_override("font_color", c)
		alch_box.add_child(l)

# ---------------------------------------------------------------- зелья / инвентарь

func _refresh_potion_buttons() -> void:
	if potion_heal_btn == null or potion_mana_btn == null:
		return
	potion_heal_btn.text = "Зелье ×%d" % int(Game.potions_heal)
	potion_mana_btn.text = "Мана ×%d" % int(Game.potions_mana)
	potion_heal_btn.disabled = Game.potions_heal <= 0
	potion_mana_btn.disabled = Game.potions_mana <= 0

func _use_potion(kind: String) -> void:
	if not Game.use_potion(kind):
		Game.game_message.emit("Зелья закончились — купите у Миры или найдите в бою")

func _toggle_inventory() -> void:
	inv_panel.visible = not inv_panel.visible
	if inv_panel.visible:
		_rebuild_inventory()

func _inv_potion_row(name: String, count: int, kind: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = "%s — ×%d" % [name, count]
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 13)
	row.add_child(l)
	var b := Button.new()
	b.text = "Использовать"
	b.custom_minimum_size = Vector2(110, 30)
	b.disabled = count <= 0
	b.pressed.connect(func(): _use_potion(kind))
	row.add_child(b)
	return row

func _rebuild_inventory() -> void:
	for c in inv_box.get_children():
		c.queue_free()

	var gold_l := Label.new()
	gold_l.text = "Золото: %d" % int(Game.gold)
	gold_l.add_theme_font_size_override("font_size", 14)
	gold_l.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	inv_box.add_child(gold_l)

	inv_box.add_child(_inv_potion_row("Зелье лечения (+40% HP)", int(Game.potions_heal), "heal"))
	inv_box.add_child(_inv_potion_row("Мана-зелье (+50% MP)", int(Game.potions_mana), "mana"))

	var mats_l := Label.new()
	mats_l.text = "Материалы"
	mats_l.add_theme_font_size_override("font_size", 14)
	mats_l.add_theme_color_override("font_color", Color(0.85, 0.7, 1.0))
	inv_box.add_child(mats_l)
	var any_mat := false
	for k in Game.materials.keys():
		var n := int(Game.materials[k])
		if n <= 0:
			continue
		any_mat = true
		var l := Label.new()
		l.text = "• %s — ×%d (продажа: %d зол.)" % [str(QuestGen.ITEM_NAMES.get(k, k)), n, int(Game.MATERIAL_SELL_PRICE.get(k, 0))]
		l.add_theme_font_size_override("font_size", 12)
		inv_box.add_child(l)
	if not any_mat:
		var none := Label.new()
		none.text = "— пусто (падают с врагов в боевой зоне) —"
		none.add_theme_font_size_override("font_size", 11)
		none.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
		inv_box.add_child(none)

	var art_l := Label.new()
	art_l.text = "Артефакты"
	art_l.add_theme_font_size_override("font_size", 14)
	art_l.add_theme_color_override("font_color", Color(0.85, 0.7, 1.0))
	inv_box.add_child(art_l)
	if Game.artifacts.is_empty():
		var none2 := Label.new()
		none2.text = "— пока нет (падают с врагов, боссы — гарантированно) —"
		none2.add_theme_font_size_override("font_size", 11)
		none2.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
		inv_box.add_child(none2)
	for id in Game.artifacts:
		var a: Dictionary = QuestGen.ARTIFACTS.get(str(id), {})
		var l := Label.new()
		l.text = "◆ %s — %s" % [str(a.get("name", str(id))), str(a.get("desc", ""))]
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", Color(0.85, 0.75, 1.0))
		inv_box.add_child(l)

# ---------------------------------------------------------------- тосты

func _push_toast(text: String) -> void:
	_toast_queue.append(text)
	_next_toast()

func _next_toast() -> void:
	if toast_label.text != "" or _toast_queue.is_empty():
		return
	toast_label.text = str(_toast_queue.pop_front())
	_toast_timer = 2.4
