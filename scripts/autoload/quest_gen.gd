extends Node
## QuestGen — данные сюжета, диалоги NPC и генератор динамических миссий.

const ENEMY_NAMES := {
	"slime": "Слизень",
	"golem": "Каменный страж",
	"wraith": "Призрак",
}

const ITEM_NAMES := {
	"essence_shard": "Осколок эссенции",
	"relic": "Реликвия храма",
	"ember_core": "Ядро угля",
	"void_essence": "Искра Пустоты",
}

## Пул врагов по актам (для динамических миссий).
const ACT_ENEMIES := {
	1: ["slime", "golem"],
	2: ["golem", "wraith"],
	3: ["golem", "wraith"],
	4: ["wraith", "golem"],
}

## Основной материал-дроп по актам (для алхимии и продажи).
const ACT_MATERIALS := {
	1: "essence_shard",
	2: "relic",
	3: "ember_core",
	4: "void_essence",
}

## Артефакты: выпадают с врагов (боссы — гарантированно редкие и выше).
## rarity: 1 = обычный, 2 = редкий, 3 = эпический.
const ARTIFACTS := {
	"ash_feather": {"name": "Пепельное перо", "rarity": 1, "effect": "speed", "value": 0.08, "desc": "+8% к скорости"},
	"old_coin": {"name": "Монета Ордена", "rarity": 1, "effect": "gold", "value": 0.15, "desc": "+15% золота с врагов"},
	"sage_eye": {"name": "Око мудреца", "rarity": 1, "effect": "xp", "value": 0.10, "desc": "+10% опыта"},
	"comet_shard": {"name": "Осколок кометы", "rarity": 2, "effect": "dmg", "value": 0.10, "desc": "+10% урона заклинаний"},
	"heartstone": {"name": "Камень сердца", "rarity": 2, "effect": "max_hp", "value": 30.0, "desc": "+30 макс. HP"},
	"moon_dew": {"name": "Лунная роса", "rarity": 2, "effect": "mana_regen", "value": 0.40, "desc": "+40% регенерации маны"},
	"ember_heart": {"name": "Сердце уголька", "rarity": 3, "effect": "dmg", "value": 0.20, "desc": "+20% урона заклинаний"},
	"void_crown": {"name": "Корона Пустоты", "rarity": 3, "effect": "xp", "value": 0.25, "desc": "+25% опыта"},
}

## Алхимия: постоянные улучшения у алхимика (золото + материал акта).
const ALCHEMY := {
	"vitality": {"name": "Жизненная сила", "desc": "+20 макс. HP за уровень", "max": 5},
	"manaflow": {"name": "Поток маны", "desc": "+30% регенерации маны за уровень", "max": 4},
	"wisdom": {"name": "Мудрость архимага", "desc": "+10% опыта за уровень", "max": 5},
	"fortune": {"name": "Счастливый талисман", "desc": "+12% золота за уровень", "max": 4},
}

const MERCHANT_NAME := "Мира, Торговка каравана"
const ALCHEMIST_NAME := "Гранн, Алхимик Ордена"

## Сюжетные задания по актам: stage 0 и 1 — квесты, stage 2 — босс.
const STORY_QUESTS := {
	1: [
		{"type": "collect", "target": "essence_shard", "count": 3},
		{"type": "kill", "target": "golem", "count": 4},
	],
	2: [
		{"type": "kill", "target": "wraith", "count": 5},
		{"type": "collect", "target": "relic", "count": 4},
	],
	3: [
		{"type": "kill", "target": "golem", "count": 6},
		{"type": "collect", "target": "ember_core", "count": 3},
	],
	4: [
		{"type": "kill", "target": "wraith", "count": 6},
		{"type": "collect", "target": "void_essence", "count": 5},
	],
}

const BOSSES := {
	1: {"name": "Корневой Страж", "color": Color(0.45, 0.32, 0.18), "radius": 26.0, "hp_mult": 1.0, "speed": 85.0, "dmg": 14.0, "xp": 150, "gold": 70},
	2: {"name": "Костяной Жрец", "color": Color(0.85, 0.8, 0.68), "radius": 24.0, "hp_mult": 1.35, "speed": 95.0, "dmg": 12.0, "xp": 240, "gold": 100, "ranged": true},
	3: {"name": "Пепельный Голем", "color": Color(0.52, 0.4, 0.34), "radius": 30.0, "hp_mult": 1.9, "speed": 70.0, "dmg": 20.0, "xp": 380, "gold": 140},
	4: {"name": "Сердце Выцветания", "color": Color(0.62, 0.3, 0.95), "radius": 32.0, "hp_mult": 2.6, "speed": 100.0, "dmg": 18.0, "xp": 600, "gold": 220, "ranged": true},
}

## Диалоги: [act][stage] = массив реплик. Stage 2 — вызов босса, stage 3 — эпилог.
const DIALOGUES := {
	1: [
		[
			"Ты пришёл... из Ордена Пепла? Мы почти потеряли надежду.",
			"Магия мира выцветает — Пустота просачивается сквозь сломанные якоря. Первый якорь здесь, в Лесу Шёпотов.",
			"Собери три осколка эссенции из светящихся кристаллов по лесу и принеси мне. Они питают якорь.",
		],
		[
			"Осколки приняты... Я чувствую, как древняя сила просыпается под корнями.",
			"Но тень уже здесь: каменные стражи древа осквернены. Убери четырёх из них, пока они не дошли до святилища.",
		],
		[
			"Якорь стабилен... но Корневой Страж поднялся из-под земли. Он — сердце тени этого леса.",
			"Сразись с ним, маг. Покажи Пустоте, что Орден ещё жив.",
		],
		[
			"Ты одолел его... Лес снова дышит магией. Спасибо тебе.",
			"Дальше — Руины Старого Храма. Там второй якорь, и там тебя ждёт Варен. Иди, пока дорога открыта.",
		],
	],
	2: [
		[
			"Молодой маг из Пепла... Храм помнит таких, как ты. Но время не ждёт.",
			"Призраки осквернили залы — они пьют магию якоря. Убери пятерых, и мы начнём очищение.",
		],
		[
			"Хорошо. Теперь найди четыре реликвии в руинах — без них ритуал не завершить.",
			"Они светятся тусклым золотом. Не дай Пустоте их поглотить.",
		],
		[
			"Реликвии на месте... Но из глубин поднимается Костяной Жрец. Он служил Пустоте тысячу лет назад — и всё ещё служит.",
			"Останови его, маг. Храм будет смотреть.",
		],
		[
			"Жрец пал. Второй якорь горит снова — я чувствую тепло камня.",
			"Пепельные Пики впереди. Там стоит дозорная Кесса: не доверяй ей сразу, но слушай всё, что скажет.",
		],
	],
	3: [
		[
			"Маг? Ну и ладно. На пиках пепел оживляет каменных стражей — их уже шестеро за сегодня.",
			"Убери шесть. Я не люблю, когда глыбы таскают мои башни.",
		],
		[
			"Чисто. Теперь три ядра угля из жерл — без них маяки не зажечь.",
			"Бери и тащи. Спину держи прямо, маг.",
		],
		[
			"Маяки горят... И Пустота прислала своего лучшего: Пепельного Голема. Он собран из всего, что пал на этих горах.",
			"Разбей его в пыль, от которой он и сделан.",
		],
		[
			"Голем — куча песка. Ты... не так плох, маг.",
			"Впереди Святилище Пустоты. Там всё кончится — или начнётся заново. Элара уже ждёт.",
		],
	],
	4: [
		[
			"Ты прошёл так далеко... Я видела твой путь в якорях, как свет в воде.",
			"Стражи Пустоты держат святилище. Убери шестерых — и мы подойдём к сердцу Выцветания.",
		],
		[
			"Пять искр Пустоты спрятаны здесь, в камнях. Собери их — это ключи, которые оно не хочет отдавать.",
			"Берегись: чем ближе сердце, тем сильнее тянет в пустоту.",
		],
		[
			"Сердце открыто... Выходи, маг. То, что стоит перед тобой, — и есть Выцветание само.",
			"Вспомни всё, чему научился на этом пути. Орден смотрит на тебя.",
		],
		[
			"Пустота закрылась. Магия возвращается в мир — я чувствую её во всех якорях сразу.",
			"Спасибо тебе, маг Пепла. История этого мира продолжится — и ты будешь в ней.",
		],
	],
}

const NPC_NAMES := {
	1: "Элара, Хранительница якоря",
	2: "Варен, Жрец Храма",
	3: "Кесса, Дозорная Пиков",
	4: "Элара, Хранительница якоря",
}

const NPC_COLORS := {
	1: Color(0.5, 0.75, 0.5),
	2: Color(0.8, 0.65, 0.35),
	3: Color(0.55, 0.55, 0.65),
	4: Color(0.5, 0.75, 0.5),
}

# ---------------------------------------------------------------- сюжет

func _story_quest_id(act: int, stage: int) -> String:
	return "act%d_s%d" % [act, stage]

func _story_quest_done(act: int, stage: int) -> bool:
	return Game.completed_quest_ids.has(_story_quest_id(act, stage))

## Пытается продвинуть сюжет, если условия выполнены. Вызывается при разговоре с NPC и после смерти босса.
func try_advance_story() -> void:
	var a := Game.act
	while true:
		match Game.story_stage:
			0:
				if _story_quest_done(a, 0):
					Game.advance_story()
					continue
				break
			1:
				if _story_quest_done(a, 1):
					Game.advance_story()
					continue
				break
			2:
				if bool(Game.story_flags.get("boss_dead_%d" % a, false)):
					Game.advance_story()
					continue
				break
			_:
				break

func story_quest_for_stage(act: int, stage: int) -> Dictionary:
	var arr: Array = STORY_QUESTS[act]
	var base: Dictionary = arr[stage].duplicate(true)
	base["id"] = _story_quest_id(act, stage)
	base["npc_act"] = act
	return base

func story_quest_text(q: Dictionary) -> String:
	match str(q.get("type", "")):
		"kill":
			var n: String = str(ENEMY_NAMES.get(str(q.get("target", "")), "врагов"))
			return "Убейте %d: %s." % [int(q["count"]), n]
		"collect":
			var it: String = str(ITEM_NAMES.get(str(q.get("target", "")), "предметы"))
			return "Соберите %d шт.: %s." % [int(q["count"]), it]
	return ""

## Диалог NPC с учётом текущего этапа сюжета.
func get_npc_dialogue(act: int) -> Dictionary:
	try_advance_story()
	var st := Game.story_stage
	var lines: Array = DIALOGUES[act][st] if st < 4 else DIALOGUES[act][3]
	var options: Array = []

	if st == 0 or st == 1:
		var qid := _story_quest_id(act, st)
		if not Game.has_active_quest(qid) and not Game.completed_quest_ids.has(qid):
			options.append({"text": "Взять задание", "action": "accept_story"})
	elif st == 2:
		if not bool(Game.story_flags.get("boss_dead_%d" % act, false)):
			options.append({"text": "В бой!", "action": "spawn_boss"})

	options.append({"text": "Купить зелье лечения (25 зол.)", "action": "buy_heal"})
	options.append({"text": "Купить эликсир маны (35 зол.)", "action": "buy_mana"})
	options.append({"text": "Пока", "action": "close"})

	return {"lines": lines, "options": options}

# ---------------------------------------------------------------- динамические миссии

## Генерирует случайную динамическую миссию для акта.
func generate_dynamic(act: int) -> Dictionary:
	var pool: Array = ACT_ENEMIES.get(act, ["slime"])
	var target: String = str(pool[randi() % pool.size()])
	var is_rush := randf() < 0.3

	if is_rush:
		var count := 4 + act
		return {
			"id": "", "type": "rush", "target": target,
			"title": "Штурм",
			"desc": "Убейте %d врагов за %d секунд. Награда увеличена!" % [count, 45 + act * 10],
			"count": count, "done": 0,
			"time_limit": float(45 + act * 10),
			"reward_xp": int(count * (6 + 3 * act) * 1.5),
			"reward_gold": randi_range(12, 18) + act * 5,
		}

	var count := randi_range(3, 4 + act)
	return {
		"id": "", "type": "kill", "target": target,
		"title": "Охота на %s" % ENEMY_NAMES[target],
		"desc": "Убейте %d: %s." % [count, ENEMY_NAMES[target]],
		"count": count, "done": 0,
		"reward_xp": count * (6 + 3 * act),
		"reward_gold": randi_range(8, 14) + act * 4,
}

func enemy_name(id: String) -> String:
	return ENEMY_NAMES.get(id, id)

# ---------------------------------------------------------------- артефакты / алхимия

## Бросок артефакта. Боссы — только редкие/эпические; обычные враги — с весом по редкости.
func roll_artifact(boss: bool = false) -> String:
	var ids: Array = ARTIFACTS.keys()
	if boss:
		var epics: Array = []
		for id in ids:
			if int(ARTIFACTS[id]["rarity"]) >= 2:
				epics.append(id)
		if not epics.is_empty():
			return str(epics[randi() % epics.size()])
	var pool: Array = []
	for id in ids:
		var r := int(ARTIFACTS[id]["rarity"])
		for i in (4 - r):
			pool.append(id)
	return str(pool[randi() % pool.size()])

## Стоимость следующего уровня алхимии: золото + 1 материал.
func alch_cost(cur_level: int) -> Dictionary:
	var mats := ["essence_shard", "relic", "ember_core", "void_essence"]
	return {"gold": 15 + cur_level * 20, "mat": str(mats[mini(cur_level, 3)])}

func get_merchant_dialogue() -> Dictionary:
	var lines := [
		"О, маг! Караван привёз свежее. Зелья — по-честному, материалы — за хорошие деньги.",
	]
	var options := [
		{"text": "Зелье лечения (25 зол.)", "action": "buy_heal"},
		{"text": "Эликсир маны (35 зол.)", "action": "buy_mana"},
		{"text": "Продать все материалы", "action": "sell_materials"},
		{"text": "Пока", "action": "close"},
	]
	return {"lines": lines, "options": options}

func get_alch_dialogue() -> Dictionary:
	var lines := [
		"Смеси? По моей части. Скажи, что укрепить — и я смешаю. Материалы бери с врагов.",
	]
	var options: Array = []
	for id in ALCHEMY.keys():
		var info: Dictionary = ALCHEMY[id]
		var cur := int(Game.alch.get(id, 0))
		if cur >= int(info["max"]):
			options.append({"text": "%s — МАКСИМУМ" % str(info["name"]), "action": "close"})
			continue
		var cost: Dictionary = alch_cost(cur)
		options.append({
			"text": "%s (ур. %d→%d): %d зол. + 1×%s" % [
				str(info["name"]), cur, cur + 1,
				int(cost["gold"]), str(ITEM_NAMES.get(str(cost["mat"]), "материал")),
			],
			"action": "alch:%s" % id,
		})
	options.append({"text": "Пока", "action": "close"})
	return {"lines": lines, "options": options}
