extends Control

const Craft = preload("res://crafting.gd")
const Goods = preload("res://inventory.gd").GOODS
const Icon = preload("res://item_icon.gd")
const ResourceIcon = preload("res://resource_icon.gd")
const DIM := Color("a6bbc1")
const GOLD := Color("ffc270")
const GREEN := Color("76edc0")
const RED := Color("ff9481")
const PAPER := Color("f1f4ed")
const INK := Color("101b21")
const PANEL := Color("203139")
const WINDOW := Vector2(796,570)
const BUTTON := Rect2(340,441,430,53)
const EXIT := Rect2(673,17,97,38)
@onready var base = get_parent().get_parent()
var recipes := Craft.RECIPES.keys()
var selected := 0
var total := {}
var message := ""
var problem := ""

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	hide()

func refresh() -> void:
	var kind: String = recipes[selected]
	total = Craft.supplies(base.inv,base.profile.storage)
	problem = ""
	if not Craft.enough(kind,total):
		problem = "Не хватает ресурсов"
	elif Craft.plan(base.inv,base.profile.storage,kind).is_empty():
		problem = "Нет места или превышен вес"
	queue_redraw()

func open() -> void:
	message = ""
	get_tree().paused = true
	base.player.get_node("HUD").hide()
	show()
	refresh()

func close() -> void:
	hide()
	base.player.get_node("HUD").show()
	get_tree().paused = false

func create_item() -> void:
	if problem: return
	var kind: String = recipes[selected]
	var bag := Craft.craft(base.inv,base.profile.storage,kind)
	if bag:
		base.checkpoint()
		message = "Создано   •   %s   →   %s" % [Goods[kind].name,bag]
		if base.save_failed: message = "Не удалось сохранить игру"
	refresh()

func row(i: int) -> Rect2:
	return Rect2(24,107+i*49,284,45)

func zoom() -> float:
	return minf(1.0,minf((size.x-24)/WINDOW.x,(size.y-24)/WINDOW.y))

func local_point(p: Vector2) -> Vector2:
	return (p-size*.5)/zoom()+WINDOW*.5

func _input(event: InputEvent) -> void:
	var key: Key = KEY_NONE
	if event is InputEventKey and event.pressed and not event.echo:
		key = event.physical_keycode if event.physical_keycode else event.keycode
	if not visible:
		if key!=KEY_E or get_tree().paused or base.changing or base.panel.visible: return
		if base.player.health<=0 or base.player.down_time>=0 or not base.near_workbench(): return
		get_viewport().set_input_as_handled()
		open()
		return
	get_viewport().set_input_as_handled()
	var index := selected
	if key in [KEY_E,KEY_ESCAPE]:
		close()
	elif key == KEY_UP: index = posmod(selected-1,recipes.size())
	elif key == KEY_DOWN: index = (selected+1)%recipes.size()
	elif key>=KEY_1 and key<KEY_1+recipes.size(): index = key-KEY_1
	elif key in [KEY_ENTER,KEY_KP_ENTER]: create_item()
	elif event is InputEventMouseMotion: queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var point := local_point(event.position)
		if event.button_index==MOUSE_BUTTON_RIGHT: close()
		elif event.button_index==MOUSE_BUTTON_LEFT:
			if EXIT.has_point(point): close()
			elif BUTTON.has_point(point): create_item()
			else:
				for i in recipes.size():
					if row(i).has_point(point): index = i
	if selected != index:
		selected = index
		message = ""
		refresh()

func words(x: float,y: float,value: String,fs:=16,color:=PAPER,width:=-1) -> void:
	draw_string(ThemeDB.fallback_font,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_CENTER if width>0 else HORIZONTAL_ALIGNMENT_LEFT,width,fs,color)

func _draw() -> void:
	var mouse := local_point(get_viewport().get_mouse_position())
	var origin := (size-WINDOW*zoom())*.5
	var scale_ui := Vector2.ONE*zoom()
	draw_rect(Rect2(Vector2.ZERO,size),Color("040b10bf"))
	draw_set_transform(origin,0,scale_ui)
	draw_rect(Rect2(Vector2.ZERO,WINDOW),INK)
	draw_rect(Rect2(0,0,796,4),GOLD)
	words(24,47,"Верстак",28)
	words(166,44,"Ресурсы из инвентаря и хранилищ бункера",16,DIM)
	draw_rect(EXIT,Color("35464a") if EXIT.has_point(mouse) else PANEL)
	words(673,42,"Esc   ×",16,PAPER,97)
	draw_line(Vector2(24,68),Vector2(770,68),PANEL,2)
	words(24,95,"РЕЦЕПТЫ",14,GOLD)
	words(222,95,"Ресурсы",14,DIM)
	for i in recipes.size():
		var rect := row(i)
		var y := rect.position.y
		var k: String = recipes[i]
		var available := Craft.enough(k,total)
		draw_rect(rect,Color("324b50") if selected==i else (Color("2a4048") if rect.has_point(mouse) else PANEL))
		if selected==i: draw_rect(Rect2(24,y,4,45),GOLD)
		words(38,y+28,str(i+1),14,DIM)
		draw_set_transform(origin+Vector2(77,y+22)*zoom(),0,scale_ui*(.34 if k=="splint" else .79))
		Icon.draw(self,k)
		draw_set_transform(origin,0,scale_ui)
		words(106,y+28,Goods[k].name,16)
		words(226,y+27,"Хватает" if available else "Мало",13,GREEN if available else DIM)
	var kind: String = recipes[selected]
	var data: Dictionary = Goods[kind]
	draw_rect(Rect2(340,86,430,107),PANEL)
	draw_set_transform(origin+Vector2(392,139)*zoom(),0,scale_ui*(.8 if kind=="splint" else 1.85))
	Icon.draw(self,kind)
	draw_set_transform(origin,0,scale_ui)
	words(445,119,data.name,22)
	words(445,147,"%d × %d    •    %.2f кг" % [data.size.x,data.size.y,data.kg],15,DIM)
	if data.has("heal"):
		words(445,174,"+%d ОЗ    •    " % data.heal + ("Руки и ноги" if kind=="splint" else "Любая зона"),15,GREEN)
	else:
		words(445,174,"Укусы %d   Царапины %d   Тепло %d" % data.stats,14,GREEN)
	words(340,225,"РЕСУРСЫ",14,GOLD)
	words(649,225,"Есть / нужно",14,DIM)
	var y := 236
	for resource in Craft.RECIPES[kind]:
		var have: int = total.get(resource,0)
		var cost: int = Craft.RECIPES[kind][resource]
		draw_rect(Rect2(340,y,430,42),PANEL)
		ResourceIcon.draw(self,resource,Vector2(370,y+21))
		words(401,y+27,Goods[resource].name)
		words(644,y+27,"%d  /  %d" % [have,cost],16,GREEN if have>=cost else RED,105)
		y += 46
	words(340,410,message if message else "Ищите ресурсы в ящиках во время рейдов",15,GREEN if message else DIM)
	draw_rect(BUTTON,PANEL if problem else (GOLD.lightened(.16) if BUTTON.has_point(mouse) else GOLD))
	words(340,474,problem if problem else "Создать    /    Enter",18,RED if problem else INK,430)
	draw_line(Vector2(24,513),Vector2(770,513),PANEL,2)
	words(24,545,"1–8 или ↑ ↓    Выбрать рецепт",15,DIM)
	words(340,545,"ЛКМ / Enter    Создать",15,DIM)
	words(623,545,"E / Esc    Закрыть",15,DIM)
