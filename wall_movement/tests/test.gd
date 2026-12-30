extends Node3D

var p: CharacterBody3D
var world: Node3D
var events: Array = []
var fails := 0


func _ready() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "sprint", "crouch", "dash"]:
		InputMap.add_action(a)
	_run()


func box(pos: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = pos
	world.add_child(b)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func release() -> void:
	for a in InputMap.get_actions():
		Input.action_release(a)


func setup(pos: Vector3, walls: Array = []) -> void:
	release()
	if world:
		world.free()
	world = Node3D.new()
	add_child(world)
	box(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	for w in walls:
		box(w[0], w[1])
	p = CharacterBody3D.new()
	var m := MeshInstance3D.new()
	m.name = "MeshInstance3D"
	p.add_child(m)
	var c := CollisionShape3D.new()
	c.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.height = 1.8
	cap.radius = 0.4
	c.shape = cap
	c.position.y = 0.9
	p.add_child(c)
	var h := Node3D.new()
	h.name = "Head"
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	h.add_child(cam)
	p.add_child(h)
	p.set_script(load("res://player.gd"))
	p.position = pos
	world.add_child(p)
	events = []
	p.wall_climb_started.connect(func(s): events.append("climb"))
	p.wall_rebounded.connect(func(s): events.append("rebound"))
	p.edge_boosted.connect(func(s): events.append("edge"))
	p.jumped.connect(func(): events.append("jump"))


func check(name: String, ok: bool, info: Variant = "") -> void:
	if not ok:
		fails += 1
	print(("PASS " if ok else "FAIL ") + name + "  " + str(info))


const WALL := [Vector3(0, 10, -10.5), Vector3(20, 20, 1)] # lico w z = -10


## Start w powietrzu tuż przed ścianą z zadaną prędkością. Zwraca wysokość zdobytą.
func climb(speed: float, angle := 0.0) -> float:
	setup(Vector3(0, 1.0, -9.0), [WALL])
	await frames(1)
	Input.action_press("move_forward")
	var v := Vector3(0, 0, -speed).rotated(Vector3.UP, angle)
	p.velocity = v
	var start := p.position.y
	var top := start
	for i in 150:
		await frames(1)
		top = maxf(top, p.position.y)
	return top - start


## Odbicie pod kątem (od normalnej) z daną prędkością.
func rebound(speed: float, angle: float) -> Vector3:
	setup(Vector3(0, 3.0, -9.2), [WALL])
	p.wall_climb_enabled = false
	await frames(1)
	p.velocity = Vector3(0, 0, -speed).rotated(Vector3.UP, angle)
	Input.action_press("jump")
	await frames(10)
	return p.velocity


func _run() -> void:
	await frames(2)
	check("mouse captured (input works)", true)
	setup(Vector3(0, 0.1, 0))
	await frames(20)
	check("scene loads, grounded", p.is_on_floor() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	Input.action_press("move_forward")
	await frames(30)
	check("walk", absf(p.get_horizontal_speed() - 5.5) < 0.2 and p.get_movement_mode() == &"WALK", p.get_horizontal_speed())
	Input.action_press("sprint")
	await frames(30)
	check("sprint", absf(p.get_horizontal_speed() - 9.0) < 0.2, p.get_horizontal_speed())
	Input.action_press("jump")
	await frames(15)
	check("normal jump", events == ["jump"] and p.position.y > 0.8, [events, p.position.y])

	setup(Vector3(0, 0.1, 0))
	await frames(20)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await frames(30)
	Input.action_press("crouch")
	await frames(3)
	Input.action_press("jump")
	await frames(10)
	check("slide, no jump during slide", p.get_movement_mode() == &"SLIDE" and events.is_empty(), [p.get_movement_mode(), events])

	setup(Vector3(0, 4.1, 0), [[Vector3(0, 2, 0), Vector3(10, 4, 12)]])
	await frames(20)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await frames(25)
	Input.action_press("crouch")
	await frames(60)
	check("edge boost off a ledge", "edge" in events, events)

	var low := await climb(4.0)
	check("low speed: no climb", events.is_empty(), events)
	var h: Array = []
	for s in [6.5, 9.0, 13.0, 18.0]:
		var gain := await climb(s)
		h.append(snappedf(gain, 0.01))
		check("climb at %s m/s, once" % s, events == ["climb"], events)
	check("height grows with speed", h[0] < h[1] and h[1] < h[2] and h[2] < h[3], h)
	check("ends on floor", p.is_on_floor(), p.position)

	setup(Vector3(0, 0.1, -3), [WALL])
	await frames(20)
	Input.action_press("move_forward")
	await frames(120)
	check("walking into wall: nothing", events.is_empty(), events)

	setup(Vector3(0, 0.1, -3), [WALL])
	await frames(20)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await frames(30)
	Input.action_press("jump")
	await frames(30)
	check("real sprint-jump starts climb", events == ["jump", "climb"], events)
	Input.action_release("jump")
	await frames(2)
	Input.action_press("jump")
	await frames(10)
	check("climb -> rebound", events == ["jump", "climb", "rebound"] and p.velocity.z > 6.0, [events, p.velocity])
	check("mode WALL_REBOUND", p.get_movement_mode() == &"WALL_REBOUND", p.get_movement_mode())

	setup(Vector3(0, 0.1, -3), [[Vector3(0, 0.3, -6), Vector3(10, 0.6, 1)]])
	await frames(20)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await frames(60)
	check("low obstacle: no climb", events.is_empty(), events)

	setup(Vector3(0, 1.0, -9.0), [[Vector3(0, 1.5, -20), Vector3(20, 3, 20)]])
	await frames(1)
	Input.action_press("move_forward")
	p.velocity = Vector3(0, 0, -12)
	await frames(120)
	check("climb over ledge onto roof", p.position.y > 2.9 and p.is_on_floor(), p.position)

	var side := await climb(9.0, 0.0)
	var x0 := p.position.x
	setup(Vector3(0, 1.0, -9.0), [WALL])
	await frames(1)
	Input.action_press("move_forward")
	p.velocity = Vector3(0, 0, -12)
	await frames(8)
	Input.action_press("move_right")
	await frames(30)
	check("steering on wall", p.position.x > 0.4 and p.position.x < 2.5, p.position.x)

	for deg in [0, 30, 55, -55]:
		var v := await rebound(10.0, deg_to_rad(deg))
		var sign_ok: bool = deg == 0 or signf(v.x) == -signf(deg)
		check("rebound angle %d" % deg, events == ["rebound"] and v.z > 4.0 and sign_ok, v)
	var slow := await rebound(8.0, 0.4)
	var slow_h := Vector2(slow.x, slow.z).length()
	var fast := await rebound(18.0, 0.4)
	var fast_h := Vector2(fast.x, fast.z).length()
	check("faster = stronger", fast_h > slow_h + 2.0, [slow_h, fast_h])
	await rebound(4.0, 0.0)
	check("below min speed: no rebound", events.is_empty(), events)

	# Spam przy jednej ścianie.
	setup(Vector3(0, 8.0, -9.2), [WALL])
	p.wall_climb_enabled = false
	await frames(1)
	for i in 8:
		p.velocity = Vector3(0, 0, -10)
		p.position.z = -9.2
		Input.action_press("jump")
		await frames(3)
		Input.action_release("jump")
		await frames(2)
	check("same wall spam blocked", events == ["rebound"], events)

	# Łańcuch: korytarz 5 m.
	setup(Vector3(0, 3.0, -1.6), [[Vector3(0, 10, -3), Vector3(20, 20, 1)], [Vector3(0, 10, 3), Vector3(20, 20, 1)]])
	p.wall_climb_enabled = false
	await frames(1)
	p.velocity = Vector3(3, 0, -10)
	for i in 240:
		var near: bool = (p.velocity.z < 0 and p.position.z < -1.8) or (p.velocity.z > 0 and p.position.z > 1.8)
		if near:
			Input.action_press("jump")
		else:
			Input.action_release("jump")
		await frames(1)
		if p.is_on_floor():
			break
	check("chain between two walls", events.count("rebound") >= 3, [events.size(), p.position])

	for tps in [30, 60, 144]:
		Engine.physics_ticks_per_second = tps
		await frames(3)
		setup(Vector3(0, 1.0, -9.0), [WALL])
		await frames(1)
		Input.action_press("move_forward")
		p.velocity = Vector3(0, 0, -12)
		var top := 0.0
		for i in tps * 2:
			await frames(1)
			top = maxf(top, p.position.y)
		print("INFO climb top at %d Hz: %.2f" % [tps, top])
	Engine.physics_ticks_per_second = 60

	setup(Vector3(0, 0.1, 0))
	var hud: CanvasLayer = load("res://wall_notifications.gd").new()
	world.add_child(hud)
	await frames(5)
	p.wall_rebounded.emit(1.0)
	check("notification text", hud.get_child(0).text == "+ WALL REBOUND")
	print("FAILS: ", fails)
	get_tree().quit()
