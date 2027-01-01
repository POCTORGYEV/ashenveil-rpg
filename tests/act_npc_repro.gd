extends SceneTree
## End-to-end проверка цепочки main.gd -> world -> HUD для актов 2 и 3:
## диалог NPC («Действие») через РЕАЛЬНЫЕ сигналы main.gd (без ручного подключения),
## экран поражения после смерти. Ловит баг «сигналы не переподключаются при смене акта».
## Запуск: godot --headless -s res://tests/act_npc_repro.gd

var fails := 0
var main_node: Node = null
var _act := 2

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("OK   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)

func _initialize() -> void:
	var s = load("res://scenes/main.tscn").instantiate()
	root.add_child(s)
	main_node = s
	create_timer(1.0).timeout.connect(_rebuild_and_test)

func _player() -> Node2D:
	return get_nodes_in_group("player")[0] as Node2D

func _rebuild(act_num: int) -> void:
	var game = root.get_node("Game")
	game.set_act(act_num)
	if is_instance_valid(main_node.world):
		main_node.world.free()
	main_node.world = null
	main_node._build_world()
	main_node.hud.setup(main_node.world)

func _rebuild_and_test() -> void:
	_rebuild(2)
	create_timer(0.8).timeout.connect(_step_dialogue)

## 1) Диалог NPC через реальную цепочку main.gd (try_interact -> dialogue_requested -> hud.open_dialogue)
func _step_dialogue() -> void:
	var world: Node2D = main_node.world
	var npc: Node2D = world.npc_node
	_check(npc != null and is_instance_valid(npc), "act%d: story NPC exists" % _act)
	if npc == null or not is_instance_valid(npc):
		_finish()
		return
	var p := _player()
	p.global_position = npc.global_position + Vector2(60, 0)
	_check(str(world._npc_nearby()) == "story", "act%d: NPC в радиусе взаимодействия" % _act)
	world.try_interact()
	create_timer(0.4).timeout.connect(func():
		var panel: PanelContainer = main_node.hud.dialogue_panel
		_check(bool(panel.visible), "act%d: диалог NPC открывается (цепочка main.gd)" % _act)
		main_node.hud._choose_option({"action": "close"})
		create_timer(0.3).timeout.connect(_step_death)
	)

## 2) Экран поражения во 2-м/3-м акте (сигнал player_died тоже должен быть подключён)
func _step_death() -> void:
	var p := _player()
	p.take_damage(99999.0)
	create_timer(0.6).timeout.connect(func():
		var panel: PanelContainer = main_node.gameover_panel
		_check(bool(panel.visible), "act%d: экран поражения показан" % _act)
		main_node._respawn()
		if _act == 2:
			_act = 3
			_rebuild(3)
			create_timer(0.8).timeout.connect(_step_dialogue)
		else:
			_finish()
	)

func _finish() -> void:
	print("")
	if fails == 0:
		print("ACT NPC REPRO PASSED")
	else:
		print("ACT NPC REPRO FAILED (%d)" % fails)
	quit(1 if fails > 0 else 0)
