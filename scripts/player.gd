extends CharacterBody2D
## Маг-игрок: движение, мана/здоровье, каст шести заклинаний.

signal died

const BASE_MAX_HP := 100.0
const BASE_MAX_MP := 60.0
const SPEED := 250.0
const IFRAMES := 0.7
const SHIELD_REDUCTION := 0.4

var hp: float = BASE_MAX_HP
var mp: float = BASE_MAX_MP
var max_hp: float = BASE_MAX_HP
var max_mp: float = BASE_MAX_MP
var facing := Vector2.RIGHT
var invuln_timer := 0.0
var shield_time := 0.0

# Кулдауны заклинаний (id -> оставшиеся секунды). HUD читает это для индикации.
var skill_cd := {}

var _regen_hp_t := 3.0
var _regen_mp_t := 1.5
var _meteor_pending: Dictionary = {}
var _meteor_timer := 0.0
var _shield_visual: Polygon2D

@onready var world: Node2D = get_parent()

func _ready() -> void:
	add_to_group("player")
	_build_visuals()
	Game.stats_changed.connect(_on_stats_changed)
	Game.potion_used.connect(_on_potion_used)
	hp = max_hp
	mp = max_mp

# ---------------------------------------------------------------- визуал

static func _circle_poly(r: float, n := 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts

func _build_visuals() -> void:
	z_index = 5
	# мантия (треугольник)
	var body := Polygon2D.new()
	body.polygon = PackedVector2Array([Vector2(-14, 16), Vector2(0, -22), Vector2(14, 16)])
	body.color = Color(0.55, 0.45, 0.9)
	add_child(body)
	# голова
	var head := Polygon2D.new()
	head.polygon = _circle_poly(8.5)
	head.position = Vector2(0, -16)
	head.color = Color(0.9, 0.82, 0.7)
	add_child(head)
	# посох
	var staff := Line2D.new()
	staff.add_point(Vector2(14, 14))
	staff.add_point(Vector2(21, -20))
	staff.width = 3.0
	staff.default_color = Color(0.5, 0.36, 0.2)
	add_child(staff)
	var orb := Polygon2D.new()
	orb.polygon = _circle_poly(4.0)
	orb.position = Vector2(21, -20)
	orb.color = Color(1.0, 0.75, 0.35)
	add_child(orb)
	# щит (виден при активном заклинании)
	_shield_visual = Polygon2D.new()
	_shield_visual.polygon = _circle_poly(26.0)
	_shield_visual.color = Color(0.4, 0.7, 1.0, 0.25)
	_shield_visual.visible = false
	add_child(_shield_visual)
	# коллизия
	var cs := CollisionShape2D.new()
	var shp := CircleShape2D.new()
	shp.radius = 14.0
	cs.shape = shp
	add_child(cs)

# ---------------------------------------------------------------- цикл

func _physics_process(delta: float) -> void:
	if hp <= 0.0:
		return

	# движение (клавиатура или виртуальный джойстик)
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if v == Vector2.ZERO and Game.touch_move.length_squared() > 0.01:
		v = Game.touch_move.limit_length(1.0)
	if v != Vector2.ZERO:
		facing = v.normalized()
	velocity = v * SPEED * Game.speed_mult()
	move_and_slide()

	# таймеры
	if invuln_timer > 0.0:
		invuln_timer -= delta
	if shield_time > 0.0:
		shield_time -= delta
	_shield_visual.visible = shield_time > 0.0
	for k in skill_cd.keys():
		if skill_cd[k] > 0.0:
			skill_cd[k] = maxf(0.0, skill_cd[k] - delta)

	# регенерация
	_regen_hp_t -= delta
	if _regen_hp_t <= 0.0 and hp < max_hp:
		hp = minf(max_hp, hp + max_hp * 0.02)
		_regen_hp_t = 3.0
	_regen_mp_t -= delta
	if _regen_mp_t <= 0.0 and mp < max_mp:
		mp = minf(max_mp, mp + max_mp * 0.06 * (1.0 + Game.mana_regen_bonus()))
		_regen_mp_t = 1.5

	# задержка метеора
	if _meteor_timer > 0.0:
		_meteor_timer -= delta
		if _meteor_timer <= 0.0:
			_meteor_impact()

func _process(_delta: float) -> void:
	# мигание при неуязвимости
	var blink := invuln_timer > 0.0 and fmod(invuln_timer, 0.2) < 0.1
	modulate.a = 0.45 if blink else 1.0

# ---------------------------------------------------------------- урон

func take_damage(amount: float) -> void:
	if hp <= 0.0 or invuln_timer > 0.0:
		return
	if shield_time > 0.0:
		amount *= SHIELD_REDUCTION
	hp -= amount
	invuln_timer = IFRAMES
	world.floating_text(global_position + Vector2(0, -36), "-%d" % int(amount), Color(1.0, 0.35, 0.3))
	if hp <= 0.0:
		hp = 0.0
		died.emit()

func _on_potion_used(kind: String) -> void:
	if kind == "heal":
		var amount := max_hp * 0.4
		hp = minf(max_hp, hp + amount)
		world.floating_text(global_position + Vector2(0, -36), "+%d" % int(amount), Color(0.4, 1.0, 0.5))
	else:
		var amount := max_mp * 0.5
		mp = minf(max_mp, mp + amount)
		world.floating_text(global_position + Vector2(0, -36), "+%d маны" % int(amount), Color(0.4, 0.7, 1.0))

func _on_stats_changed() -> void:
	var nhp := BASE_MAX_HP + (Game.level - 1) * 8.0 + Game.max_hp_bonus()
	var nmp := BASE_MAX_MP + (Game.level - 1) * 5.0
	hp = minf(nhp, hp + maxf(0.0, nhp - max_hp))
	mp = minf(nmp, mp + maxf(0.0, nmp - max_mp))
	max_hp = nhp
	max_mp = nmp

# ---------------------------------------------------------------- заклинания

func can_cast(skill_id: String) -> bool:
	return Game.skill_level(skill_id) > 0 and skill_cd.get(skill_id, 0.0) <= 0.0

func try_cast(skill_id: String) -> void:
	if hp <= 0.0 or not is_instance_valid(world):
		return
	var lvl := Game.skill_level(skill_id)
	if lvl <= 0:
		Game.game_message.emit("Заклинание ещё не выучено")
		return
	if skill_cd.get(skill_id, 0.0) > 0.0:
		return
	var info: Dictionary = Game.SKILLS[skill_id]
	var mana_cost := float(info["mana"][lvl - 1])
	if mp < mana_cost:
		Game.game_message.emit("Недостаточно маны")
		return
	mp -= mana_cost
	skill_cd[skill_id] = float(info["cd"][lvl - 1])

	match skill_id:
		"fireball":
			_cast_fireball(lvl)
		"frost_nova":
			_cast_frost_nova(lvl)
		"chain_lightning":
			_cast_chain_lightning(lvl)
		"heal":
			_cast_heal(lvl)
		"shield":
			shield_time = 4.0 + float(lvl) * 1.5
			Game.game_message.emit("Аркановый щит активен")
		"meteor":
			_schedule_meteor(lvl)

func _enemies_in_range(radius: float) -> Array:
	var out: Array = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e.global_position.distance_to(global_position) <= radius:
			out.append(e)
	return out

func _cast_fireball(lvl: int) -> void:
	var dmg := float(Game.SKILLS["fireball"]["dmg"][lvl - 1]) * Game.dmg_mult()
	world.spawn_projectile(global_position + facing * 24.0, facing, {
		"friendly": true, "dmg": dmg, "color": Color(1.0, 0.55, 0.2),
		"radius": 7.0, "speed": 560.0,
	})

func _cast_frost_nova(lvl: int) -> void:
	var dmg := float(Game.SKILLS["frost_nova"]["dmg"][lvl - 1]) * Game.dmg_mult()
	var radius := 130.0 + float(lvl) * 15.0
	world.fx_ring(global_position, Color(0.5, 0.8, 1.0), 24.0 + float(lvl) * 6.0)
	for e in _enemies_in_range(radius):
		e.take_damage(dmg, "frost")
		if e.has_method("apply_slow"):
			e.apply_slow(1.5 + 0.3 * lvl)

func _cast_chain_lightning(lvl: int) -> void:
	var dmg := float(Game.SKILLS["chain_lightning"]["dmg"][lvl - 1]) * Game.dmg_mult()
	var targets := _enemies_in_range(240.0 + float(lvl) * 20.0)
	targets.sort_custom(func(a, b):
		return a.global_position.distance_squared_to(global_position) < b.global_position.distance_squared_to(global_position))
	var max_hits := mini(2 + lvl, targets.size())
	var from := global_position
	for i in max_hits:
		var e = targets[i]
		e.take_damage(dmg * (1.0 - 0.15 * float(i)), "lightning")
		world.fx_lightning(from, e.global_position)
		from = e.global_position

func _cast_heal(lvl: int) -> void:
	var amount := float(Game.SKILLS["heal"]["dmg"][lvl - 1]) * Game.dmg_mult()
	hp = minf(max_hp, hp + amount)
	world.fx_ring(global_position, Color(0.4, 1.0, 0.5), 20.0)
	world.floating_text(global_position + Vector2(0, -36), "+%d" % int(amount), Color(0.4, 1.0, 0.5))

func _schedule_meteor(lvl: int) -> void:
	var dmg := float(Game.SKILLS["meteor"]["dmg"][lvl - 1]) * Game.dmg_mult()
	var target_pos: Vector2 = world.clamp_to_world(global_position + facing * 260.0)
	_meteor_pending = {"pos": target_pos, "dmg": dmg}
	_meteor_timer = 0.9
	world.fx_target_mark(target_pos)

func _meteor_impact() -> void:
	var d := _meteor_pending
	_meteor_pending = {}
	if d.is_empty():
		return
	var pos: Vector2 = d["pos"]
	var dmg: float = d["dmg"]
	world.shake_camera(8.0)
	world.fx_ring(pos, Color(1.0, 0.6, 0.2), 34.0)
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e.global_position.distance_to(pos) <= 150.0:
			e.take_damage(dmg, "fire")
