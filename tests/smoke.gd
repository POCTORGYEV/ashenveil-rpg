extends SceneTree
## Смоук-тест логики: godot --headless -s res://tests/smoke.gd (из папки проекта)

var _fails := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("OK   ", msg)
	else:
		_fails += 1
		print("FAIL ", msg)

func _initialize() -> void:
	var game = root.get_node_or_null("Game")
	var qgen = root.get_node_or_null("QuestGen")
	var save = root.get_node_or_null("SaveSys")
	if game == null or qgen == null or save == null:
		print("FAIL autoloads not found in -s mode")
		quit(1)
		return

	# --- опыт и уровни ---
	game.reset_run()
	var lvl0: int = game.level
	game.gain_xp(game.xp_to_next())
	_check(int(game.level) == lvl0 + 1, "level up after xp threshold (lvl %d -> %d)" % [lvl0, int(game.level)])
	_check(int(game.skill_points) >= 1, "skill point granted on level up")

	# --- скиллы ---
	var before: int = game.skill_level("frost_nova")
	game.spend_skill_point("frost_nova")
	_check(game.skill_level("frost_nova") == before + 1, "spend skill point -> frost_nova lvl %d" % game.skill_level("frost_nova"))

	# --- квесты: kill ---
	var q: Dictionary = game.offer_quest({"id": "", "type": "kill", "target": "slime", "count": 2, "done": 0, "reward_xp": 10, "reward_gold": 5})
	_check(game.active_quests.size() == 1, "quest accepted")
	game.report_kill("slime")
	_check(int(q["done"]) == 1, "kill progress 1/2")
	var gold_before: int = game.gold
	game.report_kill("slime")
	_check(game.active_quests.is_empty(), "quest auto-completed at 2/2")
	_check(int(game.gold) >= gold_before + 5, "gold reward applied (+%d)" % (int(game.gold) - gold_before))

	# --- квесты: collect ---
	var q2: Dictionary = game.offer_quest({"id": "", "type": "collect", "target": "relic", "count": 1, "done": 0, "reward_xp": 5, "reward_gold": 0})
	game.report_item("relic")
	_check(game.active_quests.is_empty(), "collect quest completed on pickup")

	# --- динамическая генерация ---
	for act in [1, 2, 3, 4]:
		var dq: Dictionary = qgen.generate_dynamic(act)
		_check(dq.has("type") and dq.has("count") and int(dq["count"]) > 0, "dynamic quest gen act %d: %s" % [act, str(dq.get("title", ""))])

	# --- сюжетные диалоги по актам ---
	game.reset_run()
	for act in [1, 2, 3, 4]:
		var d: Dictionary = qgen.get_npc_dialogue(act)
		_check(not (d["lines"] as Array).is_empty(), "dialogue act %d has lines" % act)

	# --- сохранение/загрузка ---
	game.gold = 777
	game.level = 5
	save.save_game()
	var loaded: bool = save.load_game()
	_check(loaded, "save + load roundtrip")
	_check(int(game.gold) == 777 and int(game.level) == 5, "state restored after load (gold=%d lvl=%d)" % [int(game.gold), int(game.level)])

	print("")
	if _fails == 0:
		print("SMOKE TEST PASSED")
	else:
		print("SMOKE TEST FAILED (%d failures)" % _fails)
	quit(1 if _fails > 0 else 0)
