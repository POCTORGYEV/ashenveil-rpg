extends Node2D
## NPC: диалоговая точка акта. Визуал — hooded figure, зона — Area2D.

var npc_act := 1
var name_text := "???"
var color := Color(0.5, 0.7, 0.5)

func _ready() -> void:
	add_to_group("npcs")
	z_index = 3
	_build_visuals()

	var zone := Area2D.new()
	var cs := CollisionShape2D.new()
	var shp := CircleShape2D.new()
	shp.radius = 60.0
	cs.shape = shp
	zone.add_child(cs)
	add_child(zone)

func _build_visuals() -> void:
	# мантия
	var robe := Polygon2D.new()
	robe.polygon = PackedVector2Array([Vector2(-13, 18), Vector2(-9, -14), Vector2(9, -14), Vector2(13, 18)])
	robe.color = color
	add_child(robe)
	# голова
	var head := Polygon2D.new()
	head.polygon = _circle(7.5)
	head.position = Vector2(0, -19)
	head.color = Color(0.9, 0.82, 0.7)
	add_child(head)
	# имя над головой
	var label := Label.new()
	label.text = name_text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(-80, -46)
	label.size = Vector2(160, 16)
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.8))
	add_child(label)

static func _circle(r: float, n := 12) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts
