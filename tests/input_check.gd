extends SceneTree
## Проверка связки клавиатура -> InputMap -> Input.get_vector (headless).

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame
	await process_frame

	var ok := true

	# 1) действие зарегистрировано?
	if not InputMap.has_action("move_left"):
		printerr("FAIL: action move_left missing")
		ok = false
	else:
		print("OK   actions registered (", _action_count("move_left"), " event(s) on move_left)")

	# 2) нажатие A (physical_keycode) -> is_action_pressed + get_vector
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_A
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	var pressed_a: bool = Input.is_action_pressed("move_left")
	var vec_a: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	print(("OK  " if pressed_a and vec_a.x < -0.9 else "FAIL"), " key A -> move_left (pressed=", pressed_a, " vec=", vec_a, ")")
	if not (pressed_a and vec_a.x < -0.9):
		ok = false

	ev.pressed = false
	Input.parse_input_event(ev)
	await process_frame

	# 3) стрелка влево -> move_left
	var ev2 := InputEventKey.new()
	ev2.physical_keycode = KEY_LEFT
	ev2.pressed = true
	Input.parse_input_event(ev2)
	await process_frame
	var pressed_l: bool = Input.is_action_pressed("move_left")
	print(("OK  " if pressed_l else "FAIL"), " key LEFT -> move_left (pressed=", pressed_l, ")")
	if not pressed_l:
		ok = false

	ev2.pressed = false
	Input.parse_input_event(ev2)

	# 4) W -> move_up
	var ev3 := InputEventKey.new()
	ev3.physical_keycode = KEY_W
	ev3.pressed = true
	Input.parse_input_event(ev3)
	await process_frame
	var pressed_w: bool = Input.is_action_pressed("move_up")
	print(("OK  " if pressed_w else "FAIL"), " key W -> move_up (pressed=", pressed_w, ")")
	if not pressed_w:
		ok = false

	ev3.pressed = false
	Input.parse_input_event(ev3)

	print("INPUT CHECK ", "PASSED" if ok else "FAILED")
	quit(0 if ok else 1)

func _action_count(action: StringName) -> int:
	return InputMap.action_get_events(action).size()
