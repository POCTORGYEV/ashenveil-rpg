extends SceneTree
## Интеграционный тест полного цикла: босс -> сюжет -> портал, смерть игрока.
## Запуск: godot --headless -s res://tests/integration.gd

var main_node: Node = null
var world: Node2D = null
var fails := 0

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
	create_timer(1.2).timeout.connect(_step_boss)

func _world_ref() -> Node:
	return main_node.get_node_or_null("World") if main_node != null else null

func _step_boss() -> void:
	world = _world_ref()
	if world == null:
		print("FAIL world node not found")
		quit(1)
		return
	var player := get_nodes_in_group("player")[0] as Node2D
	_check(player != null, "player exists in scene tree")

	# имитируем прохождение: квесты этапов 0 и 1 выполнены, сюжет на этапе 2 (босс)
	var game = root.get_node("Game")
	var qgen = root.get_node("QuestGen")
	game.completed_quest_ids.append("act1_s0")
	game.completed_quest_ids.append("act1_s1")
	qgen.try_advance_story()
	_check(int(game.story_stage) == 2, "story at boss stage (2), got %d" % int(game.story_stage))

	# спавн босса акта 1 (как через диалог NPC)
	world.spawn_story_boss()
	_check(bool(world.boss_active), "boss spawned (boss_active)")
	var enemies := get_nodes_in_group("enemies")
	var boss: Node = null
	for e in enemies:
		if bool(e.is_boss):
			boss = e
			break
	_check(boss != null, "boss node found among enemies")
	if boss == null:
		quit(1)
		return

	# убиваем босса
	boss.take_damage(99999.0)
	create_timer(1.0).timeout.connect(_step_after_boss)

func _step_after_boss() -> void:
	var game = root.get_node("Game")
	var qgen = root.get_node("QuestGen")
	_check(bool(game.story_flags.get("boss_dead_1", false)), "flag boss_dead_1 set after boss death")
	# игрок возвращается к NPC -> диалог продвигает сюжет
	qgen.try_advance_story()
	_check(int(game.story_stage) == 3, "story advanced to stage 3 (epilogue), got %d" % int(game.story_stage))

	# портал должен появиться на следующем кадре мира
	create_timer(0.8).timeout.connect(_step_portal)

func _step_portal() -> void:
	var portal = world._portal if "_portal" in world else null
	_check(portal != null, "portal to next act spawned")

	# смерть игрока -> экран поражения
	var player = get_nodes_in_group("player")[0]
	player.take_damage(99999.0)
	create_timer(0.8).timeout.connect(_step_death)

func _step_death() -> void:
	var panel = main_node.gameover_panel if "gameover_panel" in main_node else null
	_check(panel != null and bool(panel.visible), "game over screen shown after player death")

	print("")
	if fails == 0:
		print("INTEGRATION TEST PASSED")
	else:
		print("INTEGRATION FAILED (%d)" % fails)
	quit(1 if fails > 0 else 0)
