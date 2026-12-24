extends CanvasLayer

const Furniture = preload("res://furnishing.gd")
const ROOM := Rect2i(-7,-6,14,12)
const SPAWN := Vector2i(0,1)
const LEGACY := [Vector2i(-5,-2),Vector2i(-5,2),Vector2i(4,-2),Vector2i(4,2)]
enum { CLOSED, MENU, PLACE, REMOVE }
var mode := CLOSED
var kind := 0
var turns := 0
var cell := Vector2i.ZERO
var reason := ""
var occupied := {}
var bodies := {}
var ghost
var old_view: Transform3D
var old_size: float
var last_screen := Vector2.ZERO
@onready var base = get_parent()
@onready var camera: Camera3D = base.get_node("Camera3D")
@onready var layout: Dictionary = base.profile.layout
@onready var ui = preload("res://construction_ui.gd").new()

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	layer = 5
	add_child(ui)
	hide()
	for id in layout:
		if layout[id] is int:
			layout[id] = {"kind": layout[id], "cell": LEGACY[id], "turns": 0}
		spawn(id)

func footprint(entry: Dictionary) -> Rect2i:
	var dims: Vector2i = Furniture.SIZES[entry.kind]
	if entry.turns % 2: dims = Vector2i(dims.y,dims.x)
	return Rect2i(entry.cell,dims)

func cells(area: Rect2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for x in range(area.position.x,area.end.x):
		for y in range(area.position.y,area.end.y):
			result.append(Vector2i(x,y))
	return result

func position_body(body: Node3D, entry: Dictionary) -> void:
	var center := Rect2(footprint(entry)).get_center()
	body.position = Vector3(center.x,.03,center.y)
	body.rotation.y = -entry.turns*PI/2

func spawn(id: int) -> void:
	var entry: Dictionary = layout[id]
	var body := Furniture.new(entry.kind)
	position_body(body,entry)
	base.add_child(body)
	bodies[id] = body
	for point in cells(footprint(entry)): occupied[point] = id
	if entry.kind in Furniture.STORAGE:
		if not base.profile.storage.has(id): base.profile.storage[id] = []
		base.inv.crates[body.get_instance_id()] = base.profile.storage[id]

func reserved(point: Vector2i) -> bool:
	return Rect2i(-1,0,2,2).has_point(point) or base.DOORWAY.has_point(point)

func floor_point(point: Vector3) -> Vector2:
	return Vector2(point.x,point.z)

func blocked(area: Rect2i) -> String:
	if not ROOM.encloses(area): return "За пределами комнаты"
	for point in cells(area):
		if reserved(point): return "Зона входа"
		if occupied.has(point): return "Место занято"
	if Rect2(area).grow(.33).has_point(floor_point(base.player.position)): return "Здесь стоит персонаж"
	for it in base.inv.ground:
		if Rect2(area).has_point(floor_point(it.marker.position)): return "Сначала подберите вещи"
	if base.profile.materials < Furniture.COSTS[kind]: return "Не хватает материалов"
	# A continuous path must remain from the spawn to the exit and the player.
	var seen := {SPAWN:true}
	var stack := [SPAWN]
	while stack:
		var p: Vector2i = stack.pop_back()
		for step in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var q: Vector2i = p+step
			if ROOM.has_point(q) and not seen.has(q) and not occupied.has(q) and not area.has_point(q):
				seen[q] = true
				stack.append(q)
	for target in [base.DOORWAY.position,Vector2i(floor_point(base.player.position).floor())]:
		if not seen.has(target): return "Перекрыт проход"
	return ""

func open() -> void:
	old_view = camera.transform
	old_size = camera.size
	get_tree().paused = true
	base.player.get_node("HUD").hide()
	show()
	menu()

func clear_preview() -> void:
	if ghost:
		ghost.queue_free()
		ghost = null

func menu() -> void:
	clear_preview()
	mode = MENU
	ui.queue_redraw()

func close() -> void:
	clear_preview()
	mode = CLOSED
	camera.transform = old_view
	camera.size = old_size
	hide()
	base.player.get_node("HUD").show()
	get_tree().paused = false

func select(index: int) -> void:
	clear_preview()
	turns = 0
	if index == Furniture.NAMES.size():
		mode = REMOVE
	else:
		mode = PLACE
		kind = index
		ghost = Furniture.new(kind,true)
		base.add_child(ghost)
	frame_room()
	update_preview(get_viewport().get_mouse_position())

func candidate() -> Dictionary:
	return {"kind":kind,"cell":cell,"turns":turns}

func update_preview(mouse: Vector2) -> void:
	var point = Plane(Vector3.UP,.03).intersects_ray(camera.project_ray_origin(mouse),camera.project_ray_normal(mouse))
	if point == null: return
	cell = Vector2i(floor_point(point).floor())
	if mode == PLACE:
		var entry := candidate()
		position_body(ghost,entry)
		reason = blocked(footprint(entry))
		ghost.visible = ROOM.has_point(cell)
		ghost.tint.albedo_color = Color("50f6bf70") if reason.is_empty() else Color("ff635f78")
	elif mode == REMOVE:
		reason = ""
		if not occupied.has(cell): reason = "Укажите постройку"
		elif base.profile.storage.get(occupied[cell],[]): reason = "Сначала освободите хранилище"
	ui.queue_redraw()

func commit(repeat: bool) -> void:
	if reason: return
	if mode == PLACE:
		var id := 0
		while layout.has(id): id += 1
		layout[id] = candidate()
		base.profile.materials -= Furniture.COSTS[kind]
		spawn(id)
	elif mode == REMOVE:
		var id: int = occupied[cell]
		var body: StaticBody3D = bodies[id]
		for point in cells(footprint(layout[id])): occupied.erase(point)
		base.profile.materials += Furniture.COSTS[layout[id].kind]
		base.inv.crates.erase(body.get_instance_id())
		base.profile.storage.erase(id)
		body.queue_free()
		bodies.erase(id)
		layout.erase(id)
	base.checkpoint()
	if not repeat: close()
	else: update_preview(get_viewport().get_mouse_position())

func frame_room() -> void:
	var screen := get_viewport().get_visible_rect().size
	last_screen = screen
	camera.rotation_degrees = Vector3(-52,45,0)
	camera.size = maxf(20.5,20.5*screen.y/screen.x)
	camera.position = Vector3.UP*.5 + camera.basis.z*60

func _process(_delta: float) -> void:
	if mode in [PLACE,REMOVE] and last_screen != get_viewport().get_visible_rect().size:
		frame_room()
		update_preview(get_viewport().get_mouse_position())

func _input(event: InputEvent) -> void:
	var key: Key = KEY_NONE
	if event is InputEventKey and event.pressed and not event.echo:
		key = event.physical_keycode if event.physical_keycode else event.keycode
	if mode == CLOSED:
		if key != KEY_B or base.panel.visible or base.changing or base.player.health<=0 or base.player.down_time>=0 or get_tree().paused: return
		get_viewport().set_input_as_handled()
		open()
		return
	get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion:
		if mode == MENU: ui.queue_redraw()
		else: update_preview(event.position)
	elif key == KEY_B:
		close()
	elif key == KEY_ESCAPE or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		if mode == MENU: close()
		else: menu()
	elif mode == MENU and key >= KEY_1 and key < KEY_1+Furniture.NAMES.size():
		select(key-KEY_1)
	elif key == KEY_X:
		select(Furniture.NAMES.size())
	elif mode == PLACE and key == KEY_R:
		turns = (turns+1)%4
		update_preview(get_viewport().get_mouse_position())
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if mode == MENU:
			var index: int = ui.hit(event.position)
			if index >= 0: select(index)
		else:
			update_preview(event.position)
			commit(event.shift_pressed)
