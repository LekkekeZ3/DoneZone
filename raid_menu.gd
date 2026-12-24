extends Control

signal depart(path: String)

const RAIDS = preload("res://location.gd").RAIDS
const WINDOW := Vector2(712,424)
const CANCEL := Rect2(24,342,205,54)
const START := Rect2(248,342,440,54)
const GOLD := Color("ffc270")
const DIM := Color("aec2c7")
const INK := Color("101b21")
const PANEL := Color("203139")
var routes := RAIDS.keys()
var selected := 0
@onready var hud: CanvasLayer = get_parent().get_parent().get_node("Player/HUD")

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	hide()

func open() -> void:
	get_tree().paused = true
	hud.hide()
	show()
	queue_redraw()

func close() -> void:
	hide()
	hud.show()
	get_tree().paused = false

func confirm() -> void:
	close()
	depart.emit(routes[selected])

func card(i: int) -> Rect2:
	return Rect2(24+344*i,82,320,232)

func zoom() -> float:
	return minf(1.0,minf((size.x-24)/WINDOW.x,(size.y-24)/WINDOW.y))

func local_point(p: Vector2) -> Vector2:
	return (p-size*.5)/zoom()+WINDOW*.5

func _input(event: InputEvent) -> void:
	if not visible: return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
		match key:
			KEY_ESCAPE, KEY_F: close()
			KEY_1, KEY_KP_1: selected = 0
			KEY_2, KEY_KP_2: selected = 1
			KEY_LEFT, KEY_UP: selected = posmod(selected-1,routes.size())
			KEY_RIGHT, KEY_DOWN: selected = (selected+1)%routes.size()
			KEY_ENTER, KEY_KP_ENTER:
				confirm()
				return
	elif event is InputEventMouseButton and event.pressed:
		var p := local_point(event.position)
		if event.button_index == MOUSE_BUTTON_RIGHT:
			close()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if CANCEL.has_point(p): close()
			elif START.has_point(p):
				confirm()
				return
			else:
				for i in routes.size():
					if card(i).has_point(p): selected = i
	queue_redraw()

func words(p: Vector2, value: String, fs: int, tint: Color, width := -1) -> void:
	draw_string(ThemeDB.fallback_font,p,value,HORIZONTAL_ALIGNMENT_CENTER if width>0 else HORIZONTAL_ALIGNMENT_LEFT,width,fs,tint)

func _draw() -> void:
	var mouse := local_point(get_viewport().get_mouse_position())
	draw_rect(Rect2(Vector2.ZERO,size),Color("040b10bf"))
	draw_set_transform((size-WINDOW*zoom())*.5,0,Vector2.ONE*zoom())
	draw_rect(Rect2(Vector2.ZERO,WINDOW),INK)
	draw_rect(Rect2(0,0,WINDOW.x,4),GOLD)
	words(Vector2(24,52),"Выход в рейд",28,Color.WHITE)
	words(Vector2(433,49),"Выберите локацию   /   1 или 2",16,DIM)
	for i in routes.size():
		var info: Dictionary = RAIDS[routes[i]]
		var rect := card(i)
		var p := rect.position
		var active := i==selected
		draw_rect(rect,Color("30434a") if active else PANEL)
		draw_texture_rect(info.image,Rect2(p,Vector2(320,160)),false,Color.WHITE if active else Color("aaaaaa"))
		draw_rect(Rect2(p+Vector2(12,12),Vector2(32,32)),GOLD if active else INK)
		words(p+Vector2(12,34),str(i+1),17,INK if active else Color.WHITE,32)
		words(p+Vector2(15,189),info.title,21,GOLD if active else Color.WHITE)
		words(p+Vector2(15,216),"Эвакуация   +%d мат." % info.reward,15,DIM)
		if active or rect.has_point(mouse): draw_rect(rect,GOLD if active else DIM,false,3)
	draw_rect(CANCEL,Color("35464a") if CANCEL.has_point(mouse) else PANEL)
	words(CANCEL.position+Vector2(0,34),"Назад   /   Esc",17,Color.WHITE,CANCEL.size.x)
	draw_rect(START,GOLD.lightened(.15) if START.has_point(mouse) else GOLD)
	words(START.position+Vector2(0,34),"Выйти в рейд   /   Enter",19,INK,START.size.x)
