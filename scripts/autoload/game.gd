extends Node
## Game — глобальное состояние: прогресс героя, скиллы, золото, квесты, сюжет.
## Автозагрузка (autoload), доступна из любого места как `Game`.

signal stats_changed
signal leveled_up(new_level: int)
signal gold_changed(gold: int)
signal skill_points_changed(points: int)
signal potion_used(kind: String)
signal potion_changed(kind: String, count: int)
signal quest_accepted(quest: Dictionary)
signal quest_progress(quest_id: String, done: int, total: int)
signal quest_completed(quest: Dictionary)
signal quest_failed(quest: Dictionary)
signal story_advanced(act: int, stage: int)
signal game_message(text: String)
signal materials_changed
signal artifact_gained(artifact_id: String)
signal alchemy_upgraded(id: String, level: int)

const MAX_ACTIVE_QUESTS := 3
const MAX_LEVEL := 60

# --- Прогресс героя ---
var level := 1
var xp := 0
var gold := 50
var skill_points := 0
var potions_heal := 2
var potions_mana := 1
var playtime_seconds := 0.0
var kills := 0

# --- Сюжет: акт (1..4) и шаг внутри акта ---
var act := 1
var story_stage := 0
var story_flags := {}

# --- Скиллы: id -> выученный уровень (0 = не выучено, 1..3) ---
var skill_levels := {
	"fireball": 1, "frost_nova": 0, "chain_lightning": 0,
	"heal": 0, "shield": 0, "meteor": 0,
}

# --- Квесты ---
var active_quests: Array = []      # массив Dictionary
var completed_quest_ids: Array = []
var quest_counter := 0

# Виртуальный джойстик (мобильный ввод) — пишет HUD, читает Player.
var touch_move := Vector2.ZERO

# --- Материалы (дроп с врагов): id -> количество ---
const MATERIAL_SELL_PRICE := {"essence_shard": 6, "relic": 10, "ember_core": 14, "void_essence": 20}
var materials := {"essence_shard": 0, "relic": 0, "ember_core": 0, "void_essence": 0}

# --- Артефакты: список id (уникальные), эффекты складываются ---
var artifacts: Array = []

# --- Алхимия: id -> уровень прокачки у алхимика ---
var alch := {"vitality": 0, "manaflow": 0, "wisdom": 0, "fortune": 0}

## Данные заклинаний. dmg/mana/cd — массивы по уровням (индекс 0 = уровень 1).
const SKILLS := {
	"fireball": {
		"name": "Огненный шар",
		"desc": "Классическая огненная стрела. Быстро и надёжно.",
		"max_level": 3,
		"mana": [5, 6, 7], "cd": [0.45, 0.4, 0.35], "dmg": [16, 26, 40],
	},
	"frost_nova": {
		"name": "Ледяная волна",
		"desc": "Взрыв холода вокруг вас: урон и замедление врагов.",
		"max_level": 3,
		"mana": [18, 22, 26], "cd": [7.0, 6.5, 6.0], "dmg": [14, 22, 34],
	},
	"chain_lightning": {
		"name": "Цепная молния",
		"desc": "Молния бьёт ближайших врагов и перескакивает между ними.",
		"max_level": 3,
		"mana": [22, 26, 30], "cd": [8.0, 7.5, 7.0], "dmg": [18, 28, 42],
	},
	"heal": {
		"name": "Исцеление",
		"desc": "Восстанавливает здоровье.",
		"max_level": 3,
		"mana": [16, 20, 24], "cd": [9.0, 8.5, 8.0], "dmg": [30, 50, 75],
	},
	"shield": {
		"name": "Аркановый щит",
		"desc": "На время действия поглощает 60% входящего урона.",
		"max_level": 3,
		"mana": [24, 28, 32], "cd": [14.0, 13.0, 12.0], "dmg": [],
	},
	"meteor": {
		"name": "Метеор",
		"desc": "Призывает метеор в точку перед собой. Мощно и зрелищно.",
		"max_level": 3,
		"mana": [35, 42, 50], "cd": [16.0, 15.0, 14.0], "dmg": [45, 70, 100],
	},
}

const _KEY_ACTIONS := {
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"interact": [KEY_E, KEY_ENTER],
	"skill_1": [KEY_Q],
	"skill_2": [KEY_F],
	"skill_3": [KEY_R],
	"skill_4": [KEY_T],
	"skill_5": [KEY_G],
	"skill_6": [KEY_Y],
	"pause_menu": [KEY_ESCAPE, KEY_P],
}

# Геймпад: кнопки (стандартная раскладка Godot).
const _JOY_BUTTONS := {
	"interact": 0,   # A / Cross — взаимодействие и подтверждение
	"skill_1": 1,    # B / Circle
	"skill_2": 2,    # X / Square
	"skill_3": 3,    # Y / Triangle
	"skill_4": 4,    # LB / L1
	"skill_5": 5,    # RB / R1
	"skill_6": 8,    # Start — «ультиматка» (Метеор)
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input_map()

func _process(delta: float) -> void:
	playtime_seconds += delta

# ---------------------------------------------------------------- ввод

func _setup_input_map() -> void:
	for action in _KEY_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var keys: Array = _KEY_ACTIONS[action]
		for k in keys:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)

	# Геймпад (если подключён): левый стик — движение.
	_bind_joypad_axis("move_left", 0)
	_bind_joypad_axis("move_right", 0)
	_bind_joypad_axis("move_up", 1)
	_bind_joypad_axis("move_down", 1)

	# Геймпад: кнопки для скиллов и взаимодействия.
	for action in _JOY_BUTTONS:
		var ev := InputEventJoypadButton.new()
		ev.button_index = int(_JOY_BUTTONS[action])
		ev.pressed = true
		InputMap.action_add_event(action, ev)

func _bind_joypad_axis(action: StringName, axis: int) -> void:
	if not InputMap.has_action(action):
		return
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	InputMap.action_add_event(action, ev)

# ---------------------------------------------------------------- прогресс

func xp_to_next(lvl: int = -1) -> int:
	if lvl < 0:
		lvl = level
	return 40 + (lvl - 1) * 30

func gain_xp(amount: int) -> void:
	amount = maxi(1, int(round(float(amount) * xp_mult())))
	xp += amount
	var leveled := false
	while level < MAX_LEVEL and xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		skill_points += 1
		leveled = true
	if leveled:
		leveled_up.emit(level)
	stats_changed.emit()

func add_gold(amount: int) -> void:
	gold = maxi(0, gold + amount)
	gold_changed.emit(gold)

# ---------------------------------------------------------------- скиллы

func skill_level(skill_id: String) -> int:
	return int(skill_levels.get(skill_id, 0))

func spend_skill_point(skill_id: String) -> bool:
	var info: Dictionary = SKILLS.get(skill_id, {})
	if skill_points <= 0 or not info.has("max_level"):
		return false
	var cur := skill_level(skill_id)
	if cur >= int(info["max_level"]):
		return false
	skill_points -= 1
	skill_levels[skill_id] = cur + 1
	skill_points_changed.emit(skill_points)
	stats_changed.emit()
	game_message.emit("Выучено: %s (ур. %d)" % [info["name"], cur + 1])
	return true

# ---------------------------------------------------------------- зелья

func use_potion(kind: String) -> bool:
	if kind == "heal" and potions_heal > 0:
		potions_heal -= 1
	elif kind == "mana" and potions_mana > 0:
		potions_mana -= 1
	else:
		return false
	potion_changed.emit(kind, _potion_count(kind))
	potion_used.emit(kind)
	return true

func buy_potion(kind: String) -> bool:
	var cost := 25 if kind == "heal" else 35
	if gold < cost:
		game_message.emit("Не хватает золота")
		return false
	add_gold(-cost)
	if kind == "heal":
		potions_heal += 1
	else:
		potions_mana += 1
	potion_changed.emit(kind, _potion_count(kind))
	return true

func _potion_count(kind: String) -> int:
	return potions_heal if kind == "heal" else potions_mana

# ---------------------------------------------------------------- артефакты / алхимия / материалы

## Множитель урона заклинаний (артефакты).
func dmg_mult() -> float:
	var m := 1.0
	for id in artifacts:
		var a: Dictionary = QuestGen.ARTIFACTS.get(id, {})
		if str(a.get("effect", "")) == "dmg":
			m *= 1.0 + float(a.get("value", 0.0))
	return m

## Множитель опыта (алхимия «мудрость» + артефакты).
func xp_mult() -> float:
	var m := 1.0 + 0.10 * int(alch.get("wisdom", 0))
	for id in artifacts:
		var a: Dictionary = QuestGen.ARTIFACTS.get(id, {})
		if str(a.get("effect", "")) == "xp":
			m *= 1.0 + float(a.get("value", 0.0))
	return m

## Множитель золота с врагов (алхимия «удача» + артефакты).
func gold_mult() -> float:
	var m := 1.0 + 0.12 * int(alch.get("fortune", 0))
	for id in artifacts:
		var a: Dictionary = QuestGen.ARTIFACTS.get(id, {})
		if str(a.get("effect", "")) == "gold":
			m *= 1.0 + float(a.get("value", 0.0))
	return m

## Множитель скорости (артефакты).
func speed_mult() -> float:
	var m := 1.0
	for id in artifacts:
		var a: Dictionary = QuestGen.ARTIFACTS.get(id, {})
		if str(a.get("effect", "")) == "speed":
			m *= 1.0 + float(a.get("value", 0.0))
	return m

## Бонус к регенерации маны (доля: 0.3 = +30%).
func mana_regen_bonus() -> float:
	var b := 0.30 * int(alch.get("manaflow", 0))
	for id in artifacts:
		var a: Dictionary = QuestGen.ARTIFACTS.get(id, {})
		if str(a.get("effect", "")) == "mana_regen":
			b += float(a.get("value", 0.0))
	return b

## Бонус к макс. HP (алхимия «жизненная сила» + артефакты).
func max_hp_bonus() -> float:
	var b := 20.0 * int(alch.get("vitality", 0))
	for id in artifacts:
		var a: Dictionary = QuestGen.ARTIFACTS.get(id, {})
		if str(a.get("effect", "")) == "max_hp":
			b += float(a.get("value", 0.0))
	return b

## Подбор артефакта (дубликат превращается в золото).
func collect_artifact(id: String) -> void:
	if artifacts.has(id):
		add_gold(15)
		game_message.emit("Артефакт уже собран: +15 зол.")
		return
	artifacts.append(id)
	var a: Dictionary = QuestGen.ARTIFACTS.get(id, {})
	stats_changed.emit()
	artifact_gained.emit(id)
	game_message.emit("Артефакт: %s (%s)" % [str(a.get("name", id)), str(a.get("desc", ""))])

## Покупка улучшения у алхимика.
func buy_alchemy(id: String) -> bool:
	if not QuestGen.ALCHEMY.has(id):
		return false
	var info: Dictionary = QuestGen.ALCHEMY[id]
	var cur := int(alch.get(id, 0))
	if cur >= int(info["max"]):
		game_message.emit("Уже максимум")
		return false
	var cost: Dictionary = QuestGen.alch_cost(cur)
	var mat_id := str(cost["mat"])
	if gold < int(cost["gold"]):
		game_message.emit("Не хватает золота (%d зол.)" % int(cost["gold"]))
		return false
	if int(materials.get(mat_id, 0)) < 1:
		game_message.emit("Нужен материал: %s (падает с врагов)" % str(QuestGen.ITEM_NAMES.get(mat_id, mat_id)))
		return false
	gold -= int(cost["gold"])
	materials[mat_id] = int(materials[mat_id]) - 1
	alch[id] = cur + 1
	gold_changed.emit(gold)
	materials_changed.emit()
	alchemy_upgraded.emit(id, cur + 1)
	stats_changed.emit()
	game_message.emit("Алхимия: %s (ур. %d)" % [str(info["name"]), cur + 1])
	return true

## Продажа всех материалов у торговца. Возвращает полученное золото.
func sell_materials() -> int:
	var total := 0
	for k in materials.keys():
		total += int(materials[k]) * int(MATERIAL_SELL_PRICE.get(k, 5))
		materials[k] = 0
	if total > 0:
		add_gold(total)
	materials_changed.emit()
	return total

# ---------------------------------------------------------------- квесты

func _next_quest_id() -> String:
	quest_counter += 1
	return "q%d_%d" % [quest_counter, int(Time.get_ticks_msec())]

func offer_quest(template: Dictionary) -> Dictionary:
	var q := template.duplicate(true)
	if str(q.get("id", "")) == "":
		q["id"] = _next_quest_id()
	active_quests.append(q)
	quest_accepted.emit(q)
	return q

func get_quest(id: String) -> Dictionary:
	for q in active_quests:
		if str(q.get("id", "")) == id:
			return q
	return {}

func has_active_quest(id: String) -> bool:
	return not get_quest(id).is_empty()

func remove_quest(id: String) -> void:
	var i := 0
	while i < active_quests.size():
		if str(active_quests[i].get("id", "")) == id:
			active_quests.remove_at(i)
			break
		i += 1

func report_kill(enemy_type: String) -> void:
	kills += 1
	for q in active_quests.duplicate():
		if str(q.get("type", "")) == "kill" and str(q.get("target", "")) == enemy_type:
			q["done"] = int(q.get("done", 0)) + 1
			quest_progress.emit(str(q["id"]), int(q["done"]), int(q.get("count", 0)))
			if int(q["done"]) >= int(q.get("count", 99)):
				_complete_quest(q)

func report_item(item: String) -> void:
	if materials.has(item):
		materials[item] = int(materials[item]) + 1
		materials_changed.emit()
	for q in active_quests.duplicate():
		if str(q.get("type", "")) == "collect" and str(q.get("target", "")) == item:
			q["done"] = int(q.get("done", 0)) + 1
			quest_progress.emit(str(q["id"]), int(q["done"]), int(q.get("count", 0)))
			if int(q["done"]) >= int(q.get("count", 99)):
				_complete_quest(q)

func _complete_quest(q: Dictionary) -> void:
	remove_quest(str(q.get("id", "")))
	completed_quest_ids.append(str(q.get("id", "")))
	var rx := int(q.get("reward_xp", 0))
	var rg := int(q.get("reward_gold", 0))
	if rx > 0:
		gain_xp(rx)
	if rg > 0:
		add_gold(rg)
	quest_completed.emit(q)

func fail_quest(id: String) -> void:
	var q := get_quest(id)
	if q.is_empty():
		return
	remove_quest(id)
	quest_failed.emit(q)

# ---------------------------------------------------------------- сюжет

func advance_story() -> void:
	story_stage += 1
	story_advanced.emit(act, story_stage)

func set_act(a: int) -> void:
	act = a
	story_stage = 0
	story_advanced.emit(act, story_stage)

func reset_run() -> void:
	level = 1; xp = 0; gold = 50; skill_points = 0
	potions_heal = 2; potions_mana = 1
	playtime_seconds = 0.0
	kills = 0
	act = 1; story_stage = 0; story_flags = {}
	skill_levels = {
		"fireball": 1, "frost_nova": 0, "chain_lightning": 0,
		"heal": 0, "shield": 0, "meteor": 0,
	}
	active_quests.clear()
	completed_quest_ids.clear()
	quest_counter = 0
	materials = {"essence_shard": 0, "relic": 0, "ember_core": 0, "void_essence": 0}
	artifacts.clear()
	alch = {"vitality": 0, "manaflow": 0, "wisdom": 0, "fortune": 0}
	stats_changed.emit()

# ---------------------------------------------------------------- сохранение

func to_save_dict() -> Dictionary:
	return {
		"version": 1,
		"level": level, "xp": xp, "gold": gold, "skill_points": skill_points,
		"potions_heal": potions_heal, "potions_mana": potions_mana,
		"playtime_seconds": playtime_seconds,
		"act": act, "story_stage": story_stage, "story_flags": story_flags,
		"skill_levels": skill_levels,
		"completed_quest_ids": completed_quest_ids,
		"quest_counter": quest_counter,
		"materials": materials,
		"artifacts": artifacts,
		"alch": alch,
	}

func apply_save_dict(d: Dictionary) -> void:
	level = int(d.get("level", 1))
	xp = int(d.get("xp", 0))
	gold = int(d.get("gold", 50))
	skill_points = int(d.get("skill_points", 0))
	potions_heal = int(d.get("potions_heal", 2))
	potions_mana = int(d.get("potions_mana", 1))
	playtime_seconds = float(d.get("playtime_seconds", 0.0))
	act = int(d.get("act", 1))
	story_stage = int(d.get("story_stage", 0))
	story_flags = d.get("story_flags", {})
	var sl: Dictionary = d.get("skill_levels", {})
	for k in skill_levels.keys():
		if sl.has(k):
			skill_levels[k] = int(sl[k])
	completed_quest_ids.clear()
	for id in d.get("completed_quest_ids", []):
		completed_quest_ids.append(str(id))
	quest_counter = int(d.get("quest_counter", 0))
	var mats: Dictionary = d.get("materials", {})
	for k in materials.keys():
		if mats.has(k):
			materials[k] = int(mats[k])
	artifacts.clear()
	for aid in d.get("artifacts", []):
		var s := str(aid)
		if not artifacts.has(s) and QuestGen.ARTIFACTS.has(s):
			artifacts.append(s)
	var al: Dictionary = d.get("alch", {})
	for k in alch.keys():
		if al.has(k):
			alch[k] = int(al[k])
	active_quests.clear()
	stats_changed.emit()
