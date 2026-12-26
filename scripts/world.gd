extends Node2D
## World: арена акта — стены, препятствия, волны врагов, босс, пикапы, портал, эффекты.

signal dialogue_requested(act: int, kind: String)
signal player_died
signal victory(stats: Dictionary)
signal act_transition(next_act: int)

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const PROJECTILE_SCENE := preload("res://scenes/projectile.tscn")
const NPC_SCENE := preload("res://scenes/npc.tscn")

## Арены: мирная зона (x < split_x) — NPC и безопасность; боевая — справа.
const ZONES := {
	1: {"floor": Color(0.15, 0.23, 0.14), "wall_c": Color(0.34, 0.26, 0.2), "size": Vector2(2600, 1400),
		"split_x": 950.0,
		"obstacles": [[1300, 300, 120, 90], [1800, 700, 140, 100], [1500, 1050, 110, 90], [2150, 400, 130, 100], [2300, 950, 120, 120]],
		"npc_pos": Vector2(380, 450), "merchant_pos": Vector2(380, 750), "alch_pos": Vector2(380, 1050)},
	2: {"floor": Color(0.2, 0.17, 0.26), "wall_c": Color(0.4, 0.35, 0.3), "size": Vector2(2800, 1500),
		"split_x": 1000.0,
		"obstacles": [[1400, 350, 130, 100], [1950, 750, 150, 110], [1600, 1150, 120, 100], [2300, 450, 140, 110], [2450, 1050, 130, 130]],
		"npc_pos": Vector2(380, 470), "merchant_pos": Vector2(380, 790), "alch_pos": Vector2(380, 1110)},
	3: {"floor": Color(0.26, 0.19, 0.14), "wall_c": Color(0.45, 0.35, 0.28), "size": Vector2(3000, 1600),
		"split_x": 1050.0,
		"obstacles": [[1500, 400, 140, 110], [2100, 800, 160, 120], [1700, 1250, 130, 110], [2500, 500, 150, 120], [2650, 1150, 140, 140]],
		"npc_pos": Vector2(380, 490), "merchant_pos": Vector2(380, 830), "alch_pos": Vector2(380, 1170)},
	4: {"floor": Color(0.12, 0.1, 0.2), "wall_c": Color(0.35, 0.25, 0.5), "size": Vector2(3200, 1700),
		"split_x": 1100.0,
		"obstacles": [[1600, 450, 150, 120], [2250, 850, 170, 130], [1800, 1350, 140, 120], [2700, 550, 160, 130], [2850, 1250, 150, 150]],
		"npc_pos": Vector2(380, 510), "merchant_pos": Vector2(380, 870), "alch_pos": Vector2(380, 1230)},
}

const ENEMY_STATS := {
	"slime": {"hp": 34.0, "speed": 75.0, "dmg": 8.0, "xp": 9, "gold": [2, 5], "range": 26.0},
	"golem": {"hp": 60.0, "speed": 55.0, "dmg": 12.0, "xp": 14, "gold": [3, 7], "range": 30.0},
	"wraith": {"hp": 42.0, "speed": 95.0, "dmg": 10.0, "xp": 18, "gold": [4, 9], "range": 170.0},
}

const PICKUP_COLORS := {
	"heal": Color(0.95, 0.45, 0.4),
	"essence_shard": Color(0.4, 0.9, 1.0),
	"relic": Color(1.0, 0.85, 0.35),
	"ember_core": Color(1.0, 0.55, 0.2),
	"void_essence": Color(0.75, 0.4, 1.0),
}

var world_size := Vector2(2600, 1400)
var player: CharacterBody2D
var camera: Camera2D
var npc_node: Node2D
var merchant_node: Node2D = null
var alch_node: Node2D = null
var boss_node: Node2D = null
var boss_active := false
var _spawn_timer := 1.0
var _grace_timer := 2.0
var _portal: Area2D = null
var _victory_sent := false

func _ready() -> void:
	_build_terrain()
	_place_npc()
	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	add_child(camera)
	_apply_camera_limits()

# ---------------------------------------------------------------- построение мира

func _build_terrain() -> void:
	var z: Dictionary = ZONES[Game.act]
	world_size = z["size"]

	var floor := ColorRect.new()
	floor.position = Vector2.ZERO
	floor.size = world_size
	floor.color = z["floor"]
	floor.z_index = -10
	add_child(floor)

	# декоративные пятна
	for i in 26:
		var dot := Polygon2D.new()
		dot.polygon = _circle_poly(randf_range(4.0, 14.0))
		dot.position = Vector2(randf_range(80, world_size.x - 80), randf_range(80, world_size.y - 80))
		dot.color = Color(0.0, 0.0, 0.0, 0.16)
		dot.z_index = -9
		add_child(dot)

	var wall_c: Color = z["wall_c"]
	# внешние стены
	for w in [
		[Vector2(0, -40), Vector2(world_size.x, 80)],
		[Vector2(0, world_size.y - 40), Vector2(world_size.x, 80)],
		[Vector2(-40, 0), Vector2(80, world_size.y)],
		[Vector2(world_size.x - 40, 0), Vector2(80, world_size.y)],
	]:
		_add_wall(w[0], w[1], wall_c)

	# препятствия внутри
	for o in z["obstacles"]:
		var pos := Vector2(o[0], o[1])
		var sz := Vector2(o[2], o[3])
		_add_wall(pos, sz, wall_c)
		var rock := Polygon2D.new()
		rock.polygon = PackedVector2Array([pos + Vector2(6, 6), pos + Vector2(sz.x - 4, 10), pos + Vector2(sz.x - 8, sz.y - 6), pos + Vector2(10, sz.y - 4)])
		rock.color = wall_c.lightened(0.15)
		rock.z_index = -5
		add_child(rock)

func _add_wall(pos: Vector2, size: Vector2, color: Color) -> void:
	var body := StaticBody2D.new()
	body.position = pos + size / 2.0
	var cs := CollisionShape2D.new()
	var shp := RectangleShape2D.new()
	shp.size = size
	cs.shape = shp
	body.add_child(cs)
	add_child(body)
	var vis := ColorRect.new()
	vis.position = -size / 2.0
	vis.size = size
	vis.color = color
	vis.z_index = -6
	body.add_child(vis)

func _apply_camera_limits() -> void:
	if camera == null:
		return
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(world_size.x)
	camera.limit_bottom = int(world_size.y)

# ---------------------------------------------------------------- игрок / NPC

## Точка спавна игрока: в мирной зоне (левая часть арены), в обход препятствий.
func _player_spawn_pos() -> Vector2:
	var split := float(ZONES[Game.act].get("split_x", world_size.x * 0.4))
	var candidates := [
		Vector2(split * 0.5, world_size.y * 0.4),
		Vector2(split * 0.5, world_size.y * 0.6),
		Vector2(split * 0.3, world_size.y * 0.5),
		Vector2(split * 0.7, world_size.y * 0.45),
	]
	for c in candidates:
		if not is_point_blocked(c):
			return c
	return Vector2(split * 0.5, world_size.y * 0.6)

func set_player(p: CharacterBody2D) -> void:
	player = p
	p.position = _player_spawn_pos()
	add_child(p)
	_apply_camera_limits()
	p.died.connect(func(): player_died.emit())
	if Game.act == 1 and Game.story_stage == 0:
		get_tree().create_timer(1.5).timeout.connect(func():
			if is_instance_valid(self) and Game.act == 1 and Game.story_stage == 0:
				_open_dialogue("story")
		)

func _place_npc() -> void:
	var z: Dictionary = ZONES[Game.act]
	npc_node = NPC_SCENE.instantiate()
	npc_node.npc_act = Game.act
	npc_node.name_text = QuestGen.NPC_NAMES[Game.act]
	npc_node.color = QuestGen.NPC_COLORS[Game.act]
	npc_node.position = z["npc_pos"]
	add_child(npc_node)

	merchant_node = NPC_SCENE.instantiate()
	merchant_node.npc_act = Game.act
	merchant_node.name_text = QuestGen.MERCHANT_NAME
	merchant_node.color = Color(0.9, 0.62, 0.3)
	merchant_node.position = z["merchant_pos"]
	add_child(merchant_node)

	alch_node = NPC_SCENE.instantiate()
	alch_node.npc_act = Game.act
	alch_node.name_text = QuestGen.ALCHEMIST_NAME
	alch_node.color = Color(0.4, 0.8, 0.75)
	alch_node.position = z["alch_pos"]
	add_child(alch_node)

## Ближайший NPC в радиусе: "story" | "merchant" | "alch" | "".
func _npc_nearby() -> String:
	if player == null or not is_instance_valid(player):
		return ""
	var best := ""
	var bd := 95.0
	for pair in [["story", npc_node], ["merchant", merchant_node], ["alch", alch_node]]:
		var n: Node2D = pair[1]
		if n != null and is_instance_valid(n):
			var d := player.global_position.distance_to(n.global_position)
			if d < bd:
				bd = d
				best = str(pair[0])
	return best

func can_interact() -> bool:
	return _npc_nearby() != ""

func try_interact() -> void:
	var k := _npc_nearby()
	if k != "":
		_open_dialogue(k)

func _open_dialogue(kind: String) -> void:
	dialogue_requested.emit(Game.act, kind)

# ---------------------------------------------------------------- диалог/опции

func handle_option(opt: Dictionary) -> void:
	match str(opt.get("action", "")):
		"accept_story":
			var q := QuestGen.story_quest_for_stage(Game.act, Game.story_stage)
			var qid := str(q["id"])
			if not Game.has_active_quest(qid) and not Game.completed_quest_ids.has(qid):
				Game.offer_quest(q)
				spawn_story_items(Game.act, Game.story_stage)
		"spawn_boss":
			spawn_story_boss()
		"buy_heal":
			if not Game.buy_potion("heal"):
				Game.game_message.emit("Не хватает золота (25 зол.)")
		"buy_mana":
			if not Game.buy_potion("mana"):
				Game.game_message.emit("Не хватает золота (35 зол.)")
		"sell_materials":
			var n := Game.sell_materials()
			Game.game_message.emit(
				("Продано материалов на %d зол." % n) if n > 0 else "Материалов не осталось — убивайте врагов в боевой зоне")

	if str(opt.get("action", "")).begins_with("alch:"):
		Game.buy_alchemy(str(opt["action"]).substr(5))

# ---------------------------------------------------------------- спавн врагов

func _process(delta: float) -> void:
	if camera != null and player != null and is_instance_valid(player):
		camera.global_position = player.global_position

	# таймеры «штурмовых» квестов
	for q in Game.active_quests.duplicate():
		if str(q.get("type", "")) == "rush" and q.has("time_left"):
			q["time_left"] = float(q["time_left"]) - delta
			if float(q["time_left"]) <= 0.0:
				Game.fail_quest(str(q["id"]))

	# смерть босса
	if boss_active and (boss_node == null or not is_instance_valid(boss_node)):
		boss_active = false
		Game.story_flags["boss_dead_%d" % Game.act] = true
		QuestGen.try_advance_story()
		Game.game_message.emit("Босс повержен!")
		if Game.act >= 4 and not _victory_sent:
			_victory_sent = true
			get_tree().create_timer(1.6).timeout.connect(_send_victory)

	# волны врагов
	if player == null or not is_instance_valid(player):
		return
	_grace_timer -= delta
	if _grace_timer > 0.0:
		return
	var target_alive := (2 if boss_active else 4 + Game.act)
	target_alive = mini(target_alive, 9)
	var alive := get_tree().get_nodes_in_group("enemies").size()
	_spawn_timer -= delta
	if alive < target_alive and _spawn_timer <= 0.0:
		_spawn_timer = randf_range(1.2, 2.4)
		spawn_random_enemy(find_free_spot())

	# мирная зона остаётся мирной: враги не заходят левее split_x
	var split := float(ZONES[Game.act].get("split_x", 0.0)) + 50.0
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e.global_position.x < split:
			e.global_position.x = split

	_maybe_spawn_portal()

func spawn_random_enemy(pos: Vector2) -> void:
	var pool: Array = QuestGen.ACT_ENEMIES.get(Game.act, ["slime"])
	var id := str(pool[randi() % pool.size()])
	_make_enemy(id, pos)

func _make_enemy(id: String, pos: Vector2) -> Node2D:
	var e := ENEMY_SCENE.instantiate()
	e.position = pos
	add_child(e)
	var st: Dictionary = ENEMY_STATS[id]
	var act_mult := 1.0 + 0.3 * (Game.act - 1)
	match id:
		"slime":
			e.kind = Enemy.Kind.SLIME
			e.quest_type_id = "slime"
		"golem":
			e.kind = Enemy.Kind.GOLEM
			e.quest_type_id = "golem"
		"wraith":
			e.kind = Enemy.Kind.WRAITH
			e.quest_type_id = "wraith"
	e.hp = float(st["hp"]) * act_mult
	e.max_hp = e.hp
	e.speed = float(st["speed"])
	e.contact_dmg = float(st["dmg"]) * act_mult
	e.attack_range = float(st["range"])
	e.xp_reward = int(float(st["xp"]) * (1.0 + 0.5 * (Game.act - 1)))
	e.gold_min = int(st["gold"][0]) + Game.act
	e.gold_max = int(st["gold"][1]) + Game.act
	return e

func spawn_story_boss() -> void:
	if boss_active:
		return
	var b: Dictionary = QuestGen.BOSSES[Game.act]
	var e := ENEMY_SCENE.instantiate()
	e.kind = Enemy.Kind.BOSS
	e.is_boss = true
	e.boss_name = str(b["name"])
	e.quest_type_id = "boss_act%d" % Game.act
	e.set_boss_color(b["color"])
	e.boss_radius = float(b["radius"])
	var hpv := int(160.0 * float(b["hp_mult"]) * (1.0 + 0.12 * (Game.level - 1)))
	e.hp = float(hpv)
	e.max_hp = float(hpv)
	e.speed = float(b["speed"])
	e.contact_dmg = float(b["dmg"])
	e.xp_reward = int(b["xp"])
	e.gold_min = int(b["gold"])
	e.gold_max = int(b["gold"]) + 20
	e.attack_range = float(b["radius"]) + 18.0
	e.attack_cd_max = 1.6
	var pos := find_free_spot()
	if player != null and is_instance_valid(player):
		pos = player.global_position + Vector2(320, 0)
	# босс всегда в боевой зоне
	pos.x = maxf(pos.x, float(ZONES[Game.act].get("split_x", 0.0)) + 160.0)
	e.position = clamp_to_world(pos)
	add_child(e)
	boss_node = e
	boss_active = true
	Game.game_message.emit("Появляется: %s!" % str(b["name"]))

# ---------------------------------------------------------------- пикапы и портал

func spawn_pickup(pos: Vector2, kind: String) -> void:
	var p := Area2D.new()
	p.position = clamp_to_world(pos)

	# артефакты ("art:<id>") — крупнее и в цвете редкости
	var base_c: Color = PICKUP_COLORS.get(kind, Color.WHITE)
	var sc := 1.0
	if kind.begins_with("art:"):
		var aid := kind.substr(4)
		var a: Dictionary = QuestGen.ARTIFACTS.get(aid, {})
		match int(a.get("rarity", 1)):
			2:
				base_c = Color(0.4, 0.7, 1.0)
			3:
				base_c = Color(0.8, 0.4, 1.0)
			_:
				base_c = Color(0.85, 0.85, 0.92)
		sc = 1.3

	var body := Polygon2D.new()
	body.polygon = PackedVector2Array([Vector2(0, -9), Vector2(7, 0), Vector2(0, 9), Vector2(-7, 0)])
	body.color = base_c
	body.scale = Vector2.ONE * sc
	p.add_child(body)
	var glow := Polygon2D.new()
	glow.polygon = _circle_poly(13.0)
	glow.color = Color(base_c.r, base_c.g, base_c.b, 0.25 if kind.begins_with("art:") else 0.2)
	glow.scale = Vector2.ONE * sc
	p.add_child(glow)

	var cs := CollisionShape2D.new()
	var shp := CircleShape2D.new()
	shp.radius = 16.0
	cs.shape = shp
	p.add_child(cs)

	p.body_entered.connect(func(b: Node2D):
		if b.is_in_group("player"):
			_collect_pickup(p, kind)
	)
	add_child(p) # в сцену — только когда все дети готовы (без смены физ. состояния во время flush запросов)

func _collect_pickup(p: Area2D, kind: String) -> void:
	if kind == "heal":
		Game.potions_heal += 1
		Game.potion_changed.emit("heal", Game.potions_heal)
		floating_text(p.global_position + Vector2(0, -20), "+1 зелье", Color(0.95, 0.6, 0.5))
	elif kind.begins_with("art:"):
		var aid := kind.substr(4)
		Game.collect_artifact(aid)
		var a: Dictionary = QuestGen.ARTIFACTS.get(aid, {})
		floating_text(p.global_position + Vector2(0, -20), "Артефакт: %s" % str(a.get("name", aid)), Color(0.85, 0.6, 1.0))
	else:
		var name: String = str(QuestGen.ITEM_NAMES.get(kind, kind))
		Game.report_item(kind)
		floating_text(p.global_position + Vector2(0, -20), "+1 %s" % name, Color(0.7, 0.95, 1.0))
	p.queue_free()

func spawn_story_items(act: int, stage: int) -> void:
	var q := QuestGen.story_quest_for_stage(act, stage)
	if str(q.get("type", "")) != "collect":
		return
	for i in int(q["count"]):
		spawn_pickup(find_free_spot(), str(q["target"]))

func _maybe_spawn_portal() -> void:
	if Game.act >= 4 or Game.story_stage < 3:
		return
	if _portal != null and is_instance_valid(_portal):
		return
	var pos := Vector2(world_size.x - 100.0, world_size.y / 2.0)
	_portal = Area2D.new()
	_portal.position = pos
	add_child(_portal)
	var ring := Polygon2D.new()
	ring.polygon = _circle_poly(34.0)
	ring.color = Color(0.5, 1.0, 0.8, 0.35)
	_portal.add_child(ring)
	var core := Polygon2D.new()
	core.polygon = _circle_poly(16.0)
	core.color = Color(0.7, 1.0, 0.9, 0.8)
	_portal.add_child(core)
	var label := Label.new()
	label.text = "Дальше"
	label.position = Vector2(-40, -58)
	label.size = Vector2(80, 16)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color(0.7, 1.0, 0.8))
	_portal.add_child(label)
	var cs := CollisionShape2D.new()
	var shp := CircleShape2D.new()
	shp.radius = 34.0
	cs.shape = shp
	_portal.add_child(cs)
	_portal.body_entered.connect(func(b: Node2D):
		if b.is_in_group("player") and Game.story_stage >= 3 and Game.act < 4:
			act_transition.emit(Game.act + 1)
	)

# ---------------------------------------------------------------- утилиты/эффекты

static func _circle_poly(r: float, n := 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts

func is_point_blocked(pos: Vector2, margin := 40.0) -> bool:
	var z: Dictionary = ZONES[Game.act]
	for o in z["obstacles"]:
		var rect := Rect2(float(o[0]) - margin, float(o[1]) - margin, float(o[2]) + margin * 2.0, float(o[3]) + margin * 2.0)
		if rect.has_point(pos):
			return true
	return false

func clamp_to_world(pos: Vector2) -> Vector2:
	pos.x = clampf(pos.x, 60.0, world_size.x - 60.0)
	pos.y = clampf(pos.y, 60.0, world_size.y - 60.0)
	return pos

## Свободная точка ТОЛЬКО в боевой зоне (справа от split_x).
func find_free_spot() -> Vector2:
	var player_pos := player.global_position if (player != null and is_instance_valid(player)) else world_size / 2.0
	var x_min := maxf(140.0, float(ZONES[Game.act].get("split_x", 0.0)) + 140.0)
	for i in 18:
		var p := Vector2(randf_range(x_min, world_size.x - 140), randf_range(140, world_size.y - 140))
		if p.distance_to(player_pos) < 280.0:
			continue
		var ok := true
		for o in ZONES[Game.act]["obstacles"]:
			var rect := Rect2(o[0] - 30, o[1] - 30, o[2] + 60, o[3] + 60)
			if rect.has_point(p):
				ok = false
				break
		if ok:
			return p
	return Vector2(world_size.x * 0.75, world_size.y / 2.0)

func fx_ring(pos: Vector2, color: Color, max_r: float) -> void:
	var ring := Polygon2D.new()
	ring.polygon = _circle_poly(1.0)
	ring.position = pos
	ring.color = Color(color.r, color.g, color.b, 0.5)
	add_child(ring)
	var tw := create_tween()
	tw.tween_property(ring, "scale", Vector2.ONE * max_r, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(ring, "modulate:a", 0.0, 0.35)
	tw.tween_callback(ring.queue_free)

func fx_lightning(a: Vector2, b: Vector2) -> void:
	var line := Line2D.new()
	var steps := 6
	for i in steps + 1:
		var t := float(i) / float(steps)
		var jitter := 0.0 if (i == 0 or i == steps) else randf_range(-14.0, 14.0)
		line.add_point(a.lerp(b, t) + Vector2(jitter, -jitter * 0.6))
	line.width = 3.0
	line.default_color = Color(0.75, 0.9, 1.0, 0.9)
	add_child(line)
	var tw := create_tween()
	tw.tween_property(line, "modulate:a", 0.0, 0.2)
	tw.tween_callback(line.queue_free)

func fx_target_mark(pos: Vector2) -> void:
	var mark := Polygon2D.new()
	mark.polygon = _circle_poly(150.0)
	mark.position = pos
	mark.color = Color(1.0, 0.6, 0.2, 0.18)
	add_child(mark)
	var tw := create_tween()
	tw.tween_property(mark, "modulate:a", 0.0, 0.9)
	tw.tween_callback(mark.queue_free)

func floating_text(pos: Vector2, text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", 14)
	add_child(l)
	l.position = pos + Vector2(-50, -34)
	l.size = Vector2(100, 18)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var tw := create_tween()
	tw.tween_property(l, "position:y", l.position.y - 36.0, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.9)
	tw.tween_callback(l.queue_free)

func shake_camera(amount: float) -> void:
	if camera == null:
		return
	camera.offset = Vector2(randf_range(-amount, amount), randf_range(-amount, amount))
	var tw := create_tween()
	tw.tween_property(camera, "offset", Vector2.ZERO, 0.35).set_trans(Tween.TRANS_CUBIC)

func spawn_projectile(pos: Vector2, dir: Vector2, data: Dictionary) -> Node2D:
	var pr := PROJECTILE_SCENE.instantiate()
	pr.position = pos
	add_child(pr)
	pr.dir = dir.normalized()
	pr.speed = float(data.get("speed", 500.0))
	pr.dmg = float(data.get("dmg", 10.0))
	pr.friendly = bool(data.get("friendly", true))
	pr.radius = float(data.get("radius", 6.0))
	var c: Color = data.get("color", Color(1.0, 0.6, 0.3))
	pr.color = c
	return pr

func _send_victory() -> void:
	victory.emit({
		"level": Game.level,
		"playtime_seconds": Game.playtime_seconds,
		"kills": Game.kills,
		"quests_done": Game.completed_quest_ids.size(),
	})
