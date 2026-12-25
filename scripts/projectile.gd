extends Area2D
## Снаряд: летит, наносит урон по первой цели (враг или игрок).

var dir := Vector2.RIGHT
var speed := 500.0
var dmg := 10.0
var friendly := true
var radius := 6.0
var color := Color(1.0, 0.6, 0.3)
var life := 1.8

@onready var world: Node2D = get_parent()

func _ready() -> void:
	z_index = 4
	var body := Polygon2D.new()
	body.polygon = _circle(radius)
	body.color = color
	add_child(body)
	var glow := Polygon2D.new()
	glow.polygon = _circle(radius * 1.8)
	glow.color = Color(color.r, color.g, color.b, 0.25)
	add_child(glow)

	var cs := CollisionShape2D.new()
	var shp := CircleShape2D.new()
	shp.radius = radius
	cs.shape = shp
	add_child(cs)

	body_entered.connect(_on_body_entered)

func _circle(r: float, n := 10) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts

func _physics_process(delta: float) -> void:
	position += dir * speed * delta
	life -= delta
	if life <= 0.0:
		queue_free()

func _on_body_entered(body: Node2D) -> void:
	if not is_instance_valid(world):
		queue_free()
		return
	var hit := false
	if friendly and body.is_in_group("enemies") and body.has_method("take_damage"):
		body.take_damage(dmg, "projectile")
		world.fx_ring(global_position, color, 10.0)
		hit = true
	elif not friendly and body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(dmg)
		hit = true
	if hit or body is StaticBody2D:
		queue_free()
