class_name Enemy
extends CharacterBody2D
## Враг: простой ИИ (преследование + атака), урон, дроп, боссы.

enum Kind { SLIME, GOLEM, WRAITH, BOSS }

var kind := Kind.SLIME
var hp := 30.0
var max_hp := 30.0
var speed := 75.0
var contact_dmg := 8.0
var attack_range := 26.0
var attack_cd_max := 1.4
var xp_reward := 10
var gold_min := 2
var gold_max := 5
var drop_heal_chance := 0.12
var is_boss := false
var boss_name := ""
var boss_radius := 26.0
var quest_type_id := "slime"

var slow_timer := 0.0
var _attack_cd := 0.8
var _flash := 0.0
var _enraged := false

var _body: Polygon2D
var _bar_bg: ColorRect
var _bar_fg: ColorRect
var _bar_w := 24.0

@onready var world: Node2D = get_parent()

func _ready() -> void:
	add_to_group("enemies")
	_build_visuals()
	var cs := CollisionShape2D.new()
	var shp := CircleShape2D.new()
	shp.radius = maxf(10.0, body_radius() * 0.8)
	cs.shape = shp
	add_child(cs)

func body_radius() -> float:
	match kind:
		Kind.SLIME: return 12.0
		Kind.GOLEM: return 13.5
		Kind.WRAITH: return 12.0
		_: return boss_radius

# ---------------------------------------------------------------- визуал

static func _circle_poly(r: float, n := 14) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts

func _body_color() -> Color:
	match kind:
		Kind.SLIME: return Color(0.45, 0.8, 0.4)
		Kind.GOLEM: return Color(0.62, 0.57, 0.5)
		Kind.WRAITH: return Color(0.72, 0.45, 0.92)
		_: return boss_color()

var _boss_col := Color(0.5, 0.35, 0.2)

func set_boss_color(c: Color) -> void:
	_boss_col = c

func boss_color() -> Color:
	return _boss_col

func _build_visuals() -> void:
	var r := body_radius()
	if kind == Kind.WRAITH and not is_boss:
		_body = Polygon2D.new()
		_body.polygon = PackedVector2Array([Vector2(-r, r * 0.8), Vector2(0, -r), Vector2(r, r * 0.8)])
	else:
		_body = Polygon2D.new()
		_body.polygon = _circle_poly(r)
	_body.color = _body_color()
	add_child(_body)

	# глаза
	for ex in [-1.0, 1.0]:
		var eye := Polygon2D.new()
		eye.polygon = _circle_poly(maxf(1.5, r * 0.14))
		eye.position = Vector2(ex * r * 0.35, -r * 0.15)
		eye.color = Color(1.0, 0.9, 0.8)
		add_child(eye)

	if is_boss:
		var ring := Polygon2D.new()
		ring.polygon = _circle_poly(r + 6.0)
		ring.color = Color(1.0, 0.85, 0.4, 0.35)
		add_child(ring)

	# полоска здоровья (появляется после первого урона)
	_bar_bg = ColorRect.new()
	_bar_bg.size = Vector2(_bar_w, 3.0)
	_bar_bg.position = Vector2(-_bar_w / 2.0, -r - 14.0)
	_bar_bg.color = Color(0.0, 0.0, 0.0, 0.65)
	_bar_bg.visible = false
	add_child(_bar_bg)
	_bar_fg = ColorRect.new()
	_bar_fg.size = Vector2(_bar_w, 3.0)
	_bar_fg.position = Vector2(-_bar_w / 2.0, -r - 14.0)
	_bar_fg.color = Color(0.9, 0.25, 0.25)
	_bar_fg.visible = false
	add_child(_bar_fg)

# ---------------------------------------------------------------- цикл

func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash -= delta
		_body.modulate = Color(3.0, 3.0, 3.0) if _flash > 0.0 else Color.WHITE
	else:
		_body.modulate = Color.WHITE

func _physics_process(delta: float) -> void:
	if slow_timer > 0.0:
		slow_timer -= delta

	var pnode := get_tree().get_first_node_in_group("player")
	if pnode == null or not is_instance_valid(pnode) or float(pnode.hp) <= 0.0:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	var ppos: Vector2 = pnode.global_position
	var to_p := ppos - global_position
	var dist := to_p.length()
	var spd := speed * (0.5 if slow_timer > 0.0 else 1.0)

	match kind:
		Kind.SLIME, Kind.GOLEM:
			if dist > attack_range:
				velocity = to_p.normalized() * spd
			else:
				velocity = Vector2.ZERO
		Kind.WRAITH:
			var desired := 170.0
			if dist > desired + 30.0:
				velocity = to_p.normalized() * spd
			elif dist < desired - 30.0:
				velocity = -to_p.normalized() * spd
			else:
				velocity = Vector2.ZERO
		Kind.BOSS:
			if dist > attack_range * 1.4:
				velocity = to_p.normalized() * spd
			else:
				velocity = Vector2.ZERO

	move_and_slide()

	_attack_cd -= delta
	var reach := attack_range + 16.0
	if _attack_cd <= 0.0 and dist < reach:
		_attack_cd = attack_cd_max
		if kind == Kind.WRAITH or is_boss:
			var n := 3 if is_boss else 1
			for i in n:
				var ang := to_p.angle() + (float(i) - float(n - 1) / 2.0) * 0.28
				world.spawn_projectile(global_position, Vector2.from_angle(ang), {
					"friendly": false, "dmg": contact_dmg, "color": Color(0.75, 0.4, 1.0),
					"radius": 6.0, "speed": 330.0,
				})
		else:
			pnode.take_damage(contact_dmg)

# ---------------------------------------------------------------- урон/смерть

func take_damage(amount: float, _kind := "") -> void:
	if not is_instance_valid(self):
		return
	hp -= amount
	_flash = 0.12
	world.floating_text(global_position + Vector2(0, -body_radius() - 24.0), "%d" % int(amount), Color.WHITE)
	_update_bar()
	if hp <= 0.0:
		die()

func apply_slow(t: float) -> void:
	slow_timer = maxf(slow_timer, t)

func _update_bar() -> void:
	var show := hp < max_hp - 0.5 and hp > 0.0
	_bar_bg.visible = show
	_bar_fg.visible = show
	if show:
		_bar_fg.size.x = _bar_w * clampf(hp / max_hp, 0.0, 1.0)

func die() -> void:
	Game.report_kill(quest_type_id)
	var g := int(round(float(randi_range(gold_min, gold_max)) * Game.gold_mult()))
	if g > 0:
		Game.add_gold(g)
		world.floating_text(global_position + Vector2(8, -body_radius() - 10.0), "+%d зол." % g, Color(1.0, 0.85, 0.3))
	Game.gain_xp(xp_reward)
	world.floating_text(global_position + Vector2(-6, -body_radius() - 26.0), "+%d XP" % xp_reward, Color(0.6, 0.9, 1.0))
	if randf() < drop_heal_chance:
		world.spawn_pickup(global_position + Vector2(randf_range(-8, 8), randf_range(-8, 8)), "heal")
	# материал для алхимии/продажи — шанс ~35%
	if randf() < 0.35:
		var mat := str(QuestGen.ACT_MATERIALS.get(Game.act, "essence_shard"))
		world.spawn_pickup(global_position + Vector2(randf_range(-14, 14), randf_range(-14, 14)), mat)
	# артефакт: босс — гарантированно редкий+, обычный враг ~7%
	var art_id := ""
	if is_boss or randf() < 0.07:
		art_id = QuestGen.roll_artifact(is_boss)
	if art_id != "":
		world.spawn_pickup(global_position + Vector2(randf_range(-18, 18), randf_range(-18, 18)), "art:" + art_id)
	world.fx_ring(global_position, Color(0.9, 0.75, 0.4), maxf(14.0, body_radius()))
	queue_free()
