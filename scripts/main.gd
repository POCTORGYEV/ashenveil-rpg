extends Node
## Main: мир + HUD + сервисные экраны (пауза, поражение, победа), смена актов.

const WORLD_SCENE := preload("res://scenes/world.tscn")
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const HUD_SCENE := preload("res://scenes/hud.tscn")
const MENU_PATH := "res://scenes/main_menu.tscn"

var world: Node2D = null
var hud: CanvasLayer = null
var _paused := false

var screens: CanvasLayer
var pause_panel: PanelContainer
var gameover_panel: PanelContainer
var victory_panel: PanelContainer
var victory_stats: Label

const ACT_NAMES := {1: "Лес Шёпотов", 2: "Руины Старого Храма", 3: "Пепельные Пики", 4: "Святилище Пустоты"}

func _ready() -> void:
	hud = HUD_SCENE.instantiate()
	add_child(hud)
	_build_world()
	hud.setup(world)
	hud.pause_requested.connect(_toggle_pause)
	_build_screens()
	_build_debug_overlay()

## Создаёт мир и подключает его сигналы. ВАЖНО: при смене акта старый мир
## освобождается вместе со всеми подключениями, поэтому каждый НОВЫЙ мир
## должен получать свои — иначе со 2-го акта не работают диалоги NPC,
## экран поражения и порталы (баг «Действие» в актах 2/3).
func _build_world() -> void:
	world = WORLD_SCENE.instantiate()
	add_child(world)
	var p := PLAYER_SCENE.instantiate()
	world.set_player(p)
	_connect_world_signals()

func _connect_world_signals() -> void:
	if world == null or not is_instance_valid(world):
		return
	world.dialogue_requested.connect(_on_dialogue_requested)
	world.player_died.connect(_on_player_died)
	world.victory.connect(_on_victory)
	world.act_transition.connect(_on_act_transition)

func _on_dialogue_requested(act: int, kind: String) -> void:
	if hud != null and is_instance_valid(hud):
		hud.open_dialogue(act, kind)

# ---------------------------------------------------------------- экраны

func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.11, 0.97)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.5, 0.4, 0.85, 0.9)
	sb.set_corner_radius_all(10)
	return sb

func _make_centered_panel(w: float, h: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _panel_style())
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.position = Vector2(-w / 2.0, -h / 2.0)
	p.size = Vector2(w, h)
	p.visible = false
	screens.add_child(p)
	return p

func _build_screens() -> void:
	screens = CanvasLayer.new()
	screens.layer = 20
	screens.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(screens)

	# --- пауза ---
	pause_panel = _make_centered_panel(420, 300)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 12)
	pause_panel.add_child(pv)
	var pt := Label.new()
	pt.text = "Пауза"
	pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pt.add_theme_font_size_override("font_size", 24)
	pv.add_child(pt)
	var b_resume := Button.new()
	b_resume.text = "Продолжить"
	b_resume.pressed.connect(_toggle_pause)
	pv.add_child(b_resume)
	var b_save := Button.new()
	b_save.text = "Сохранить игру"
	b_save.pressed.connect(func(): SaveSys.save_game())
	pv.add_child(b_save)
	var b_menu := Button.new()
	b_menu.text = "В главное меню"
	b_menu.pressed.connect(_to_menu)
	pv.add_child(b_menu)

	# --- поражение ---
	gameover_panel = _make_centered_panel(460, 280)
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 12)
	gameover_panel.add_child(gv)
	var gt := Label.new()
	gt.text = "Вы пали..."
	gt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gt.add_theme_font_size_override("font_size", 26)
	gt.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	gv.add_child(gt)
	var gs := Label.new()
	gs.text = "Пепел Ордену — и снова в бой."
	gs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gs.add_theme_color_override("font_color", Color(0.75, 0.72, 0.8))
	gv.add_child(gs)
	var b_respawn := Button.new()
	b_respawn.text = "Воскреснуть"
	b_respawn.pressed.connect(_respawn)
	gv.add_child(b_respawn)
	var b_menu2 := Button.new()
	b_menu2.text = "В главное меню"
	b_menu2.pressed.connect(_to_menu)
	gv.add_child(b_menu2)

	# --- победа ---
	victory_panel = _make_centered_panel(540, 380)
	var vv := VBoxContainer.new()
	vv.add_theme_constant_override("separation", 12)
	victory_panel.add_child(vv)
	var vt := Label.new()
	vt.text = "Пустота закрыта!"
	vt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vt.add_theme_font_size_override("font_size", 26)
	vt.add_theme_color_override("font_color", Color(0.7, 1.0, 0.8))
	vv.add_child(vt)
	var vs := Label.new()
	vs.text = "Магия возвращается в мир.\nОрден Пепла запомнит твоё имя."
	vs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vs.add_theme_color_override("font_color", Color(0.8, 0.78, 0.9))
	vv.add_child(vs)
	victory_stats = Label.new()
	victory_stats.text = ""
	victory_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	victory_stats.add_theme_font_size_override("font_size", 14)
	vv.add_child(victory_stats)
	var b_more := Button.new()
	b_more.text = "Играть дальше (бесконечный режим)"
	b_more.pressed.connect(func():
		get_tree().paused = false
		victory_panel.visible = false
		Game.game_message.emit("Бесконечный режим: враги становятся сильнее с каждым актом")
	)
	vv.add_child(b_more)
	var b_menu3 := Button.new()
	b_menu3.text = "В главное меню"
	b_menu3.pressed.connect(_to_menu)
	vv.add_child(b_menu3)

# ---------------------------------------------------------------- логика

func _toggle_pause() -> void:
	_paused = not _paused
	get_tree().paused = _paused
	pause_panel.visible = _paused

func _on_player_died() -> void:
	get_tree().paused = true
	gameover_panel.visible = true

func _respawn() -> void:
	get_tree().paused = false
	gameover_panel.visible = false
	_rebuild_world_now()
	Game.game_message.emit("Вы очнулись у якоря. Враги запомнили ваш запах.")

func _on_victory(stats: Dictionary) -> void:
	get_tree().paused = true
	var t := float(int(stats.get("playtime_seconds", 0))) / 60.0
	victory_stats.text = "Уровень: %d | Убийств: %d\nЗаданий выполнено: %d\nВремя в пути: %.1f мин" % [
		int(stats.get("level", 1)), int(stats.get("kills", 0)),
		int(stats.get("quests_done", 0)), t,
	]
	victory_panel.visible = true

func _on_act_transition(next_act: int) -> void:
	Game.set_act(next_act)
	SaveSys.save_game()
	get_tree().create_timer(0.35).timeout.connect(_rebuild_world_now)

func _rebuild_world_now() -> void:
	if world != null and is_instance_valid(world):
		world.free()
	world = null
	_build_world()
	hud.setup(world)
	Game.game_message.emit("Акт %d — %s" % [Game.act, ACT_NAMES[Game.act]])

func _to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_PATH)

# ---------------------------------------------------------------- диагностика ввода (временно)

var _dbg_label: Label = null
var _ev_key := 0
var _ev_mbtn := 0
var _ev_mmov := 0
var _ev_touch := 0
var _ev_drag := 0

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		_ev_key += 1
	elif event is InputEventMouseButton:
		_ev_mbtn += 1
	elif event is InputEventMouseMotion:
		_ev_mmov += 1
	elif event is InputEventScreenTouch:
		_ev_touch += 1
	elif event is InputEventScreenDrag:
		_ev_drag += 1

func _build_debug_overlay() -> void:
	if screens == null:
		return
	_dbg_label = Label.new()
	_dbg_label.position = Vector2(8, 4)
	_dbg_label.add_theme_font_size_override("font_size", 13)
	_dbg_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.55))
	screens.add_child(_dbg_label)

func _process(_delta: float) -> void:
	if _dbg_label == null:
		return
	var pv := Vector2.ZERO
	var ppos := Vector2(-999, -999)
	if world != null and is_instance_valid(world) and world.player != null and is_instance_valid(world.player):
		pv = (world.player.velocity as Vector2)
		ppos = (world.player.global_position as Vector2)
	var mv: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	_dbg_label.text = "DBG keys=%d mbtn=%d mmov=%d touch=%d drag=%d | vec=(%s) touch_move=(%s) vel=(%s) pos=(%s)" % [
		_ev_key, _ev_mbtn, _ev_mmov, _ev_touch, _ev_drag,
		str(Vector2i(int(mv.x * 100), int(mv.y * 100))),
		str(Vector2i(int(Game.touch_move.x * 100), int(Game.touch_move.y * 100))),
		str(Vector2i(int(pv.x), int(pv.y))),
		str(Vector2i(int(ppos.x), int(ppos.y))),
	]
