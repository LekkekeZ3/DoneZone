extends Control

const F = preload("res://furnishing.gd")
const INK := Color("101b21")
const PANEL := Color("1f3038")
const GOLD := Color("ffc270")
const LIGHT := Color("edf3ee")
const MUTED := Color("a8bbc0")
const GREEN := Color("68f1bb")
const RED := Color("ff8476")
const MENU_SIZE := Vector2(632,502)
const DETAILS := ["Хранение", "Мебель", "Освещение", "Декор", "Крафт", "Хранение"]
@onready var b = get_parent()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func words(x: float, y: float, value: String, font_size := 16, color := LIGHT) -> void:
	draw_string(ThemeDB.fallback_font,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)

func card(index: int) -> Rect2:
	if index == 6: return Rect2(22,390,588,52)
	return Rect2(22+index%2*298,90+floorf(index/2.0)*100,290,92)

func menu_scale() -> float:
	return minf(1,minf((size.x-24)/MENU_SIZE.x,(size.y-24)/MENU_SIZE.y))

func hit(mouse: Vector2) -> int:
	var pos := (mouse-size*.5)/menu_scale()+MENU_SIZE*.5
	for i in 7:
		if card(i).has_point(pos): return i
	return -1

func icon(i: int, origin: Vector2) -> void:
	var c := Color("a1d8d4")
	draw_set_transform(origin,0,Vector2.ONE*menu_scale())
	match i:
		0:
			draw_rect(Rect2(5,10,38,32),c,false,2)
			for x in [12,36]: draw_line(Vector2(x,10),Vector2(x,42),c,3)
			draw_line(Vector2(5,20),Vector2(43,20),c,2)
		1:
			draw_rect(Rect2(10,3,28,43),c,false,2)
			draw_rect(Rect2(15,7,18,8),c)
			draw_rect(Rect2(12,19,24,22),c)
		2:
			draw_line(Vector2(24,20),Vector2(24,42),c,3)
			draw_line(Vector2(13,42),Vector2(35,42),c,3)
			draw_colored_polygon(PackedVector2Array([Vector2(14,6),Vector2(34,6),Vector2(40,23),Vector2(8,23)]),c)
		3:
			draw_rect(Rect2(5,27,39,15),c,false,2)
			for x in [13,25,37]:
				draw_line(Vector2(x,27),Vector2(x,15),c,2)
				draw_circle(Vector2(x,13),5,c)
		4:
			draw_rect(Rect2(2,14,44,6),c)
			for x in [7,38]: draw_line(Vector2(x,20),Vector2(x,43),c,3)
			draw_rect(Rect2(9,22,16,9),c)
			draw_rect(Rect2(30,7,10,6),c)
		5:
			draw_rect(Rect2(4,5,40,38),c,false,2)
			draw_line(Vector2(4,24),Vector2(44,24),c,2)
			draw_rect(Rect2(9,12,17,10),c)
			draw_rect(Rect2(21,30,18,11),c)

func draw_menu() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("040b10b5"))
	var scale_ui := menu_scale()
	var start := (size-MENU_SIZE*scale_ui)*.5
	var zoom := Vector2.ONE*scale_ui
	draw_set_transform(start,0,zoom)
	draw_rect(Rect2(Vector2.ZERO,MENU_SIZE),INK)
	draw_rect(Rect2(0,0,632,4),GOLD)
	words(22,43,"Строительство",26)
	words(22,69,"Бункер   /   Сетка 14 × 12",15,MUTED)
	words(445,45,"Материалы   %d" % b.base.profile.materials,17,GOLD)
	var hover := hit(get_viewport().get_mouse_position())
	for i in 7:
		var rect := card(i)
		var p := rect.position
		draw_rect(rect,Color("35464a") if i==hover else PANEL)
		if i == hover: draw_rect(rect,GOLD,false,2)
		if i==6:
			words(40,422,"X     Разобрать постройку",17,GOLD)
			words(420,422,"Возврат материалов",15,MUTED)
			continue
		icon(i,start+(p+Vector2(12,22))*scale_ui)
		draw_set_transform(start,0,zoom)
		words(p.x+74,p.y+31,F.NAMES[i],18)
		words(p.x+74,p.y+55,DETAILS[i],14,MUTED)
		words(p.x+74,p.y+77,"%d × %d" % [F.SIZES[i].x,F.SIZES[i].y],14,GREEN)
		words(p.x+166,p.y+77,"%d мат." % F.COSTS[i],14,GOLD if F.COSTS[i]<=b.base.profile.materials else RED)
		words(p.x+262,p.y+27,str(i+1),15,MUTED)
	words(24,477,"ЛКМ или 1–6    Выбрать",15)
	words(436,477,"B / Esc    Закрыть",15,MUTED)

func project(p: Vector2i) -> Vector2:
	return b.camera.unproject_position(Vector3(p.x,.035,p.y))

func tile(p: Vector2i, color: Color) -> void:
	var points := PackedVector2Array([project(p),project(p+Vector2i.RIGHT),project(p+Vector2i.ONE),project(p+Vector2i.DOWN)])
	draw_colored_polygon(points,color)

func _draw() -> void:
	if b.mode == b.CLOSED: return
	if b.mode == b.MENU:
		draw_menu()
		return
	var room: Rect2i = b.ROOM
	for point in b.cells(room):
		if b.reserved(point): tile(point,Color("ffb75150"))
		elif b.occupied.has(point): tile(point,Color("12212750"))
	var line := Color("ccfff965")
	for x in range(room.position.x,room.end.x+1):
		draw_line(project(Vector2i(x,-6)),project(Vector2i(x,6)),line,1,true)
	for z in range(room.position.y,room.end.y+1):
		draw_line(project(Vector2i(-7,z)),project(Vector2i(7,z)),line,1,true)
	var color := RED if b.reason or b.mode==b.REMOVE else GREEN
	var area := Rect2i(b.cell,Vector2i.ONE)
	var title := "Разборка"
	var action := "ЛКМ   Разобрать"
	if b.mode == b.PLACE:
		area = b.footprint(b.candidate())
		title = "%s    %d × %d    /    %d мат." % [F.NAMES[b.kind],area.size.x,area.size.y,F.COSTS[b.kind]]
		action = "ЛКМ   Построить      R   Повернуть"
	elif b.occupied.has(b.cell):
		var entry: Dictionary = b.layout[b.occupied[b.cell]]
		area = b.footprint(entry)
		title += "   /   %s   +%d мат." % [F.NAMES[entry.kind],F.COSTS[entry.kind]]
	if room.has_point(b.cell):
		for p in b.cells(area): tile(p,Color(color,.32))
		var a := area.position
		var e := area.end
		draw_polyline(PackedVector2Array([project(a),project(Vector2i(e.x,a.y)),project(e),project(Vector2i(a.x,e.y)),project(a)]),color,2,true)
	var s := minf(1,size.x/860)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*s)
	draw_rect(Rect2(15,15,335,86),INK)
	draw_rect(Rect2(15,15,4,86),color)
	words(33,45,title,17)
	var ready_text := "Можно строить" if b.mode == b.PLACE else "Можно разобрать"
	words(33,73,b.reason if b.reason else ready_text,16,color)
	draw_rect(Rect2(size.x/s-218,15,202,86),INK)
	words(size.x/s-202,45,"Материалы   %d" % b.base.profile.materials,17,GOLD)
	words(size.x/s-202,73,"Жёлтый   /   Проход",14,MUTED)
	var y := size.y/s-54
	draw_rect(Rect2(0,y,size.x/s,54),INK)
	words(18,y+33,action+"      Shift + ЛКМ   Серия      ПКМ / Esc   Меню      B   Выход",16)
