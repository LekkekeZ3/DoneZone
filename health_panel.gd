extends Control

const NAMES := ["Голова","Туловище","Правая рука","Левая рука","Правая нога","Левая нога"]
const MAX_HP := [15,35,10,10,15,15]
const MINT := Color("71e2ba")
const WHITE := Color("eef5f5")
const MUTED := Color("a3b6bc")
var hp := MAX_HP.duplicate()

func leg_injury(left: bool) -> float:
	var index := 5 if left else 4
	return 1.0-float(hp[index])/MAX_HP[index]

func can_run() -> bool:
	var left := leg_injury(true)
	var right := leg_injury(false)
	return maxf(left,right)<.65 and minf(left,right)<.40

func total() -> int:
	var result := 0
	for value in hp:
		result += value
	return result

func fall_damage(amount: int, prone: bool) -> void:
	# Spread integer damage over limbs, preferring legs on impact.
	var weights := [1,5,3,3,8,8] if prone else [0,1,0,0,5,5]
	var assigned := [0,0,0,0,0,0]
	for point in mini(amount,total()):
		var best := -1
		var priority := -1.0
		for i in hp.size():
			var score: float = weights[i]/(assigned[i]+1.0)
			if hp[i]>0 and score>priority:
				best = i
				priority = score
		hp[best] -= 1
		assigned[best] += 1
	changed()


signal health_changed
signal search_noise(origin:Vector3, radius:float)

const Inventory = preload("res://inventory.gd")
const ItemModels = preload("res://item_models.gd")
const MODES := ["Здоровье","Защита от укусов","От царапин","Утепление"]
const CELL := 44
const GRID := {"Куртка":Vector2(386,116),"Брюки":Vector2(386,248),"Рюкзак":Vector2(386,380),"Ящик":Vector2(748,116)}
const SWITCH := Rect2(96,72,182,34)
const SEARCH := Rect2(748,488,308,42)
const GROUND_TAB := Rect2(748,68,151,36)
const CRATE_TAB := Rect2(905,68,151,36)
const SURROUNDINGS := Rect2(729,0,351,573)
const PAGE_SIZE := 20
var ground_view := true
var page := 0
var local_drops := []
const GOLD := Color("eac17a")
const RED := Color("fa7864")
const LINE := Color("394344")
const INK := Color("0c1011")
var inv := Inventory.new()
var mode := 0
var drag := {}
var splitting := {}
var split_count := 0
var split_digits := ""
const LESS := Rect2(404,279,46,44)
const MORE := Rect2(630,279,46,44)
const CANCEL := Rect2(374,373,154,40)
const CONFIRM := Rect2(540,373,166,40)
var offset := Vector2.ZERO
var searching := {}
var progress := 0.0
var message := ""
var remaining := 0.0
var shapes := []
var pointer := Vector2(-1,-1)
@onready var player: Node3D = get_parent().get_parent()
@onready var models := ItemModels.new(player.get_node("Skeleton3D"))

func _ready() -> void:
	size = Vector2(1080,620)
	mouse_filter = MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(fit)
	fit()
	build_body()
	inv.equipment_changed.connect(sync_gear)
	sync_gear()
	hide()

func sync_gear() -> void:
	models.dress(inv.gear,inv.active_slot)
	queue_redraw()

func place_starter_gear() -> void:
	var kinds := ["cargo","parka","boots","vest","cap","carbine","pistol"]
	for i in kinds.size():
		var item := inv.make(kinds[i],"Земля")
		var point := player.global_position + Vector3(.82,.0,(i-2)*.42)
		if i>=5: point = player.global_position + Vector3(1.45,0,(i-5)*.48-.24)
		item.marker = ground_model(point,kinds[i])
		inv.ground.append(item)

func ground_model(point:Vector3,kind:String) -> MeshInstance3D:
	var ray := PhysicsRayQueryParameters3D.create(point+Vector3.UP*.45,point+Vector3.DOWN*100,1,[player.get_rid()])
	var floor_hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	if floor_hit: point = floor_hit.position
	var marker := MeshInstance3D.new()
	marker.mesh = models.model(kind)
	player.get_parent().add_child(marker)
	marker.global_position = point + Vector3.UP*.006
	marker.visible = clear_view(marker.global_position)
	return marker

# The camera may cut away a wall, but its collision still blocks the player's view.
func clear_view(point:Vector3, target:Node3D = null) -> bool:
	var eye := player.global_position + Vector3.UP*(1.62 if player.down_time < 0 else .45)
	var ray := PhysicsRayQueryParameters3D.create(eye,point,1,[player.get_rid()])
	ray.hit_from_inside = true
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or (target != null and hit.collider == target)

func _physics_process(_delta:float) -> void:
	for it in inv.ground:
		var marker:Node3D = it.marker
		marker.visible = clear_view(marker.global_position)

func refresh_ground() -> void:
	local_drops = inv.on_ground(player.global_position)
	page = clampi(page,0,maxi(0,ceili(local_drops.size()/float(PAGE_SIZE))-1))
	queue_redraw()

func visible_items() -> Array:
	var outside := local_drops.slice(page*PAGE_SIZE,(page+1)*PAGE_SIZE) if ground_view else inv.contents("Ящик")
	return inv.items+inv.gear.values()+outside

func fit() -> void:
	var v := get_viewport_rect().size
	scale = Vector2.ONE * minf((v.x-28)/size.x,(v.y-28)/size.y)
	position = (v-size*scale)*.5

func changed() -> void:
	health_changed.emit()
	if total()==0: close_panel()
	queue_redraw()

func close_panel() -> void:
	splitting = {}
	drag = {}
	searching = {}
	remaining = 0
	hide()

func nearest() -> int:
	var best := 2.6
	var id := 0
	for crate in get_tree().get_nodes_in_group("loot_crates"):
		var d := player.global_position.distance_to(crate.global_position)
		if d < best and clear_view(crate.global_position,crate):
			best = d
			id = crate.get_instance_id()
	return id

func notify_user(s:String) -> void:
	message = s
	remaining = 2.2

func _process(delta:float) -> void:
	if not visible: return
	if remaining>0:
		remaining -= delta
		if remaining<=0: queue_redraw()
	var closest := nearest()
	if inv.nearby != closest:
		splitting = {}
		drag = {}
		searching = {}
		inv.open_crate(closest)
		if not closest: ground_view = true
		queue_redraw()
	if local_drops != inv.on_ground(player.global_position):
		splitting = {}
		drag = {}
		refresh_ground()
	if searching:
		progress += delta/(.45+.38*searching.data.size.x*searching.data.size.y)
		if progress>=1:
			searching.known = true
			notify_user("Найдено • "+searching.data.name)
			searching = {}
		queue_redraw()

func _input(event:InputEvent) -> void:
	if splitting:
		get_viewport().set_input_as_handled()
		split_input(event)
		queue_redraw()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB or event.physical_keycode == KEY_TAB or (visible and event.keycode == KEY_ESCAPE):
			if visible: close_panel()
			elif total()>0:
				inv.open_crate(nearest())
				page = 0
				refresh_ground()
				ground_view = not inv.nearby or not local_drops.is_empty()
				pointer = get_local_mouse_position()
				show()
				queue_redraw()
			get_viewport().set_input_as_handled()
	if not visible or not event is InputEventMouse: return
	get_viewport().set_input_as_handled()
	pointer = get_global_transform_with_canvas().affine_inverse()*event.position
	queue_redraw()
	if not event is InputEventMouseButton: return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var source := item_at()
			if event.shift_pressed and source.has("count") and source.known:
				if source.count<2:
					notify_user("Для разделения нужно хотя бы две единицы")
					return
				splitting = source
				split_count = floori(source.count*.5)
				split_digits = ""
				drag = {}
			else: press()
		elif drag:
			drop()
			drag = {}
			refresh_ground()
	elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		drag = {}
		var it := item_at()
		if it and it.known:
			if event.shift_pressed and it.has("mag") and it.bag=="":
				if not it.mag: notify_user("Магазин уже извлечён")
				elif inv.eject_mag(it): notify_user("Магазин извлечён")
				else: notify_user("Освободите место для магазина")
			elif it.bag and it.data.has("slot") and inv.gear.has(it.data.slot):
				notify_user("Слот занят")
			elif it.bag and it.data.has("slot"):
				inv.move(it,"",Vector2i.ZERO)
			elif not inv.transfer(it):
				notify_user("Проверьте место, вес и содержимое карманов")
			refresh_ground()

func split_input(event:InputEvent) -> void:
	var step := 0
	var confirm := false
	if event is InputEventMouse:
		pointer = get_global_transform_with_canvas().affine_inverse()*event.position
		if not event is InputEventMouseButton or not event.pressed: return
		if event.button_index==MOUSE_BUTTON_RIGHT: splitting = {}
		elif event.button_index==MOUSE_BUTTON_WHEEL_UP: step = 1
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN: step = -1
		elif event.button_index==MOUSE_BUTTON_LEFT:
			if CANCEL.has_point(pointer): splitting = {}
			elif LESS.has_point(pointer): step = -1
			elif MORE.has_point(pointer): step = 1
			elif CONFIRM.has_point(pointer): confirm = true
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_ESCAPE: splitting = {}
			KEY_TAB: close_panel()
			KEY_ENTER, KEY_KP_ENTER: confirm = not event.echo
			KEY_LEFT, KEY_DOWN, KEY_MINUS, KEY_KP_SUBTRACT: step = -1
			KEY_RIGHT, KEY_UP, KEY_PLUS, KEY_KP_ADD: step = 1
			KEY_BACKSPACE:
				split_digits = split_digits.left(-1)
				split_count = maxi(1,split_digits.to_int())
			_:
				var digit:int = event.unicode-48
				if event.keycode>=KEY_0 and event.keycode<=KEY_9: digit = event.keycode-KEY_0
				if event.keycode>=KEY_KP_0 and event.keycode<=KEY_KP_9: digit = event.keycode-KEY_KP_0
				if digit>=0 and digit<=9 and not event.echo:
					if split_digits.length()>=2: split_digits = ""
					split_digits += str(digit)
					split_count = clampi(split_digits.to_int(),1,splitting.count-1)
	if not splitting: return
	if step:
		split_digits = ""
		split_count = clampi(split_count+step,1,splitting.count-1)
	if confirm:
		if inv.split_ammo(splitting,split_count,split_ground_model):
			notify_user("Отделено • %d шт." % split_count)
			if splitting.bag=="Земля": page = 0
		else: notify_user("Нет места для новой пачки")
		splitting = {}
		refresh_ground()

func split_ground_model(point:Vector3,kind:String) -> MeshInstance3D:
	var next := point.move_toward(player.global_position,.22)
	return ground_model(next if clear_view(next+Vector3.UP*.06) else point,kind)

func slot_rect(i:int) -> Rect2:
	if i>=6: return Rect2(24,464+(i-6)*52,326,46)
	return Rect2(22 if i<3 else 284,135+(i%3)*102,68,72)

func item_rect(it:Dictionary) -> Rect2:
	if it.bag=="Земля":
		var i := local_drops.find(it)%PAGE_SIZE
		return ground_slot(i)
	if it.bag=="": return slot_rect(Inventory.SLOTS.find(it.data.slot))
	return Rect2(GRID[it.bag]+Vector2(it.pos)*CELL,Vector2(it.data.size)*CELL)

func item_at() -> Dictionary:
	for it in visible_items():
		if item_rect(it).has_point(pointer): return it
	return {}

func press() -> void:
	if GROUND_TAB.has_point(pointer):
		ground_view = true
		return
	if CRATE_TAB.has_point(pointer) and inv.nearby:
		ground_view = false
		return
	if ground_view and SEARCH.has_point(pointer):
		page += 1 if pointer.x>SEARCH.get_center().x else -1
		refresh_ground()
		return
	if SWITCH.has_point(pointer):
		mode = (mode+1)%MODES.size()
		return
	var it := item_at()
	if not ground_view and SEARCH.has_point(pointer):
		if searching:
			searching = {}
			return
		for entry in inv.contents("Ящик"):
			if not entry.known:
				it = entry
				break
	if not it: return
	if not it.known:
		if searching: return
		searching = it
		progress = 0
		var area:int = it.data.size.x*it.data.size.y
		search_noise.emit(player.global_position,2.0+area)
		return
	drag = it
	offset = (pointer-item_rect(it).position)/item_rect(it).size*Vector2(it.data.size)*CELL

func target_cell(bag:String) -> Vector2i:
	return Vector2i(((pointer-offset-GRID[bag])/CELL).round())

func grid_rect(bag:String) -> Rect2:
	return Rect2(GRID[bag],Vector2(Inventory.SIZES[bag])*CELL)

func drop() -> void:
	var target := item_at()
	if drag.has("count") and target.has("ammo") and target.known:
		if drag.kind!=target.data.ammo_type:
			notify_user("Нужны патроны "+Inventory.GOODS[target.data.ammo_type].name)
			return
		var loaded := inv.load_rounds(drag,target)
		if loaded: notify_user("Заряжено • %d шт." % loaded)
		else: notify_user("Магазин полон или превышен вес")
		return
	if drag.has("ammo") and target.has("mag") and target.known and target.bag=="":
		if drag.kind!=target.data.mag_type: notify_user("Магазин не подходит")
		elif drag.bag in ["Земля","Ящик"]: notify_user("Сначала заберите магазин в инвентарь")
		elif inv.swap_mag(target,drag): notify_user("Магазин установлен")
		else: notify_user("Недостаточно места для снятого магазина")
		return
	if drag.has("count") and target.has("count") and target.known:
		if is_same(target,drag): return
		if target.kind!=drag.kind:
			notify_user("Разные предметы")
			return
		var moved := inv.merge_ammo(drag,target)
		if moved: notify_user("Добавлено • %d шт.    В пачке • %d" % [moved,target.count])
		else: notify_user("Пачка заполнена или достигнут предел веса")
		return
	if SURROUNDINGS.has_point(pointer) and (ground_view or not grid_rect("Ящик").has_point(pointer)):
		if drag.bag!="Земля":
			var point := player.global_position
			point += Vector3(.4,0,0).rotated(Vector3.UP,local_drops.size()*2.4)
			if not clear_view(point+Vector3.UP*.07):
				point = player.global_position
			var marker := ground_model(point,drag.kind)
			if drag.has("mag") and not drag.mag: marker.mesh = models.model(drag.kind,false,false,true)
			inv.discard(drag,marker)
			page = 0
			ground_view = true
			notify_user("На земле • "+drag.data.name)
		return
	if drag.bag=="" and inv.contents(drag.data.slot):
		notify_user("Освободите карманы или перетащите вещь на землю")
		return
	if drag.has("cargo") and pointer.x>367:
		notify_user("Наденьте вещь, чтобы забрать содержимое")
		return
	var part := part_at()
	if part>=0 and drag.data.has("heal"):
		treat(drag,part)
		return
	for i in Inventory.SLOTS.size():
		if slot_rect(i).has_point(pointer):
			if drag.data.get("slot")!=Inventory.SLOTS[i] or not inv.move(drag,"",Vector2i.ZERO):
				notify_user("Слот занят или предмет не подходит")
			return
	for bag in GRID:
		if grid_rect(bag).has_point(pointer):
			if not inv.move(drag,bag,target_cell(bag)):
				notify_user("Недостаточно места или превышен вес")
			return

func treat(it:Dictionary,part:int) -> void:
	if total()<=0 or not it.known or not it.data.has("heal"): return
	if hp[part]==MAX_HP[part]:
		notify_user("Эта часть тела здорова")
		return
	if it.kind=="splint" and part<2:
		notify_user("Шина подходит только для рук и ног")
		return
	var gain := mini(it.data.heal,MAX_HP[part]-hp[part])
	hp[part] += gain
	inv.remove(it)
	notify_user("%s   +%d ОЗ" % [NAMES[part],gain])
	changed()


func body_point(p:Vector2) -> Vector2:
	var pivot := Vector2(187,113)
	return pivot + (p-pivot)*.78

func segment(id:int,coords:Array,side:=1) -> void:
	var poly := PackedVector2Array()
	for j in range(0,coords.size(),2):
		poly.append(body_point(Vector2(187+side*coords[j],113+coords[j+1])))
	shapes.append([id,poly])

func build_body() -> void:
	segment(0,[-19,12,-13,4,-5,1,6,1,15,6,19,14,18,31,11,45,-11,45,-18,31])
	segment(1,[-12,48,12,48,15,56,42,66,46,83,34,100,28,125,-28,125,-34,100,-46,83,-42,66,-15,56])
	segment(1,[-28,129,28,129,34,165,18,188,-18,188,-34,165])
	for i in 2:
		var side := i*2-1
		segment(2+i,[49,79,58,98,66,131,47,136,37,106],side)
		segment(2+i,[47,140,67,135,73,155,74,192,62,194,50,164],side)
		segment(2+i,[62,198,75,196,80,214,76,231,65,224,59,210],side)
		segment(4+i,[35,171,42,201,40,251,36,269,4,269,2,192,19,192],side)
		segment(4+i,[5,273,36,273,39,302,31,355,10,355,5,316],side)
		segment(4+i,[10,359,31,359,39,377,38,384,9,384],side)

func part_at() -> int:
	for shape in shapes:
		if Geometry2D.is_point_in_polygon(pointer,shape[1]): return shape[0]
	return -1

func box(r:Rect2,c:Color,border:=Color.TRANSPARENT) -> void:
	draw_rect(r,c)
	if border.a: draw_rect(r,border,false,1)

func label(s:String,x:float,y:float,c:=WHITE,fs:=14,w:float=-1) -> void:
	draw_string(ThemeDB.fallback_font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_CENTER if w>0 else HORIZONTAL_ALIGNMENT_LEFT,w,fs,c)

func draw_body() -> void:
	box(SWITCH,Color("202a2b"),MINT if SWITCH.has_point(pointer) else LINE)
	label(MODES[mode]+"   ›",96,95,MINT,14,182)
	var hovered := part_at()
	var centers := [Vector2(187,137),Vector2(187,206),Vector2(132,237),Vector2(242,237),Vector2(165,346),Vector2(209,346)]
	for i in hp.size():
		centers[i] = body_point(centers[i])
		var n := roundi(100.0*hp[i]/MAX_HP[i]) if mode==0 else inv.protection(i,mode-1)
		var tint := Color("92372c").lerp(Color("859693"),n*.01) if not mode else Color("343c40").lerp(Color("e57e38"),n*.01)
		if hovered==i: tint = tint.lightened(.24)
		for shape in shapes:
			if shape[0]!=i: continue
			var poly:PackedVector2Array = shape[1]
			var colors := PackedColorArray()
			for p in poly:
				colors.append(tint.darkened(absf(p.x-centers[i].x)*.006))
			draw_polygon(poly,colors)
			var outline := poly.duplicate()
			outline.append(poly[0])
			draw_polyline(outline,MINT if hovered==i else tint.lightened(.13),1,true)
		var p:Vector2 = centers[i]
		box(Rect2(p.x-16,p.y-11,32,21),Color("080d0ee8"))
		label(str(n),p.x-16,p.y+5,RED if not mode and n<60 else WHITE,13,32)
	for i in Inventory.SLOTS.size():
		var r := slot_rect(i)
		if i>=6:
			draw_weapon_slot(i,r)
			continue
		label(Inventory.SLOTS[i],r.position.x,r.position.y-7,MUTED,12,r.size.x)
		box(r,Color("141a1c"),LINE)
		if not inv.gear.has(Inventory.SLOTS[i]): label("+",r.position.x,r.position.y+43,LINE,24,68)
	label("ОЗ   %d / 100" % total(),24,437,MINT,16)
	label("Бег доступен" if can_run() else "Бег недоступен",197,437,MUTED if can_run() else RED)
	box(Rect2(24,446,326,6),LINE)
	box(Rect2(24,446,3.26*total(),6),MINT if can_run() else RED)

func draw_weapon_slot(i:int,r:Rect2) -> void:
	var slot:String = Inventory.SLOTS[i]
	var outline := MINT if inv.active_slot==slot else LINE
	if drag and r.has_point(pointer) and not (drag.has("count") and item_at().has("count")):
		outline = MINT if drag.data.get("slot")==slot and not inv.gear.has(slot) else RED
		if drag.has("ammo") and inv.gear.has(slot) and drag.kind==inv.gear[slot].data.mag_type:
			outline = MINT
	box(r,Color("141a1c"),outline)
	label("0%d" % (i-5),36,r.position.y+28,MINT,13)
	label(slot,68,r.position.y+28,MUTED,14)
	if not inv.gear.has(slot) or is_same(drag,inv.gear[slot]):
		weapon_icon("carbine" if i==6 else "pistol",Vector2(284,r.get_center().y),1.0,true)

func weapon_icon(kind:String,center:Vector2,factor:float,empty:=false) -> void:
	draw_set_transform(center,0,Vector2.ONE*factor)
	var metal := LINE if empty else Color("a0acac")
	var wood := LINE if empty else Color("c58250")
	if kind=="carbine":
		box(Rect2(-48,-4,26,12),wood)
		box(Rect2(-24,-5,54,8),metal)
		box(Rect2(4,-2,25,7),wood)
		box(Rect2(30,-5,20,3),metal)
		box(Rect2(-10,3,11,10),metal)
		box(Rect2(-20,2,6,9),wood)
		box(Rect2(44,-9,3,5),metal)
	else:
		box(Rect2(-20,-11,43,10),metal)
		box(Rect2(-18,-1,13,17),wood)
		box(Rect2(-5,5,10,2),metal)
		box(Rect2(4,-1,2,7),metal)
	draw_set_transform(Vector2.ZERO)

func draw_grid(bag:String) -> void:
	if bag=="Ящик" and ground_view: return
	var p:Vector2 = GRID[bag]
	var r := grid_rect(bag)
	var active := bool(inv.nearby) if bag=="Ящик" else inv.gear.has(bag)
	if bag!="Ящик": label(bag,p.x,p.y-12,WHITE if active else MUTED,16)
	if not active:
		label("Подойдите к ящику" if bag=="Ящик" else "Не надето",p.x,p.y+36,MUTED)
		return
	label("%.2f / %.1f кг" % [inv.weight(inv.contents(bag)),Inventory.LIMITS[bag]],p.x+191,38 if bag=="Ящик" else p.y-12,MUTED,13,117)
	box(r,LINE)
	for x in Inventory.SIZES[bag].x:
		for y in Inventory.SIZES[bag].y:
			box(Rect2(p+Vector2(x,y)*CELL+Vector2.ONE,Vector2.ONE*(CELL-1)),Color("141a1b"))
	if drag and r.has_point(pointer):
		var cell := target_cell(bag)
		var preview := Rect2(p+Vector2(cell)*CELL,Vector2(drag.data.size)*CELL).intersection(r)
		box(preview,Color(MINT if inv.fits(drag,bag,cell) else RED,.35))

func draw_item(it:Dictionary,r:Rect2,floating:=false) -> void:
	if it.bag=="" and not floating and it.data.slot in [Inventory.PRIMARY,Inventory.SIDEARM]:
		weapon_icon(it.kind,Vector2(284,r.get_center().y),1.0)
		label("%d/%d" % [it.mag.ammo,it.mag.data.capacity] if it.mag else "Нет маг.",68,r.position.y+40,GOLD,10)
		return
	var hot := r.has_point(pointer) and not drag
	var med:bool = it.data.has("heal")
	var bg := Color("203631") if med else Color("2a3033")
	if not it.known: bg = Color("101416")
	box(r.grow(-1),bg.lightened(.1) if hot else bg,MINT if hot or floating else LINE)
	if not it.known:
		label("?",r.position.x,r.get_center().y+8,MUTED,23,r.size.x)
		if is_same(it,searching): box(Rect2(r.position.x,r.end.y-5,r.size.x*progress,4),GOLD)
		return
	var factor := minf(r.size.x,r.size.y)/44.0
	var ground_icon:bool = it.bag=="Земля" and not floating
	if it.has("ammo"):
		var center := r.get_center()
		var large:bool = it.kind=="mag_carbine"
		var tint := Color("a6bb73") if large else Color("86bce8")
		var height := minf(r.size.y-21,42 if large else 23)
		var y := center.y-7-height*.5
		box(Rect2(center.x-8,y,16,height),Color("424e50"),MUTED)
		box(Rect2(center.x-10,y+height-3,20,4),INK)
		box(Rect2(center.x-7,y+3,14,4),tint)
		if it.ammo: box(Rect2(center.x-5,y-2,10,4),GOLD)
		label("%d/%d" % [it.ammo,it.data.capacity],r.position.x,r.end.y-4,tint if it.ammo else MUTED,11,r.size.x)
		if drag.has("count") and r.has_point(pointer):
			draw_rect(r.grow(-1),MINT if drag.kind==it.data.ammo_type and it.ammo<it.data.capacity else RED,false,2)
		return
	if it.has("count"):
		if drag.has("count") and r.has_point(pointer):
			draw_rect(r.grow(-1),MINT if inv.merge_capacity(drag,it)>0 else RED,false,2)
		var center := r.get_center()
		if it.data.has("resource"):
			preload("res://resource_icon.gd").draw(self,it.kind,center-Vector2(0,6))
			label("×%d" % it.count,center.x-18,center.y+17,GOLD,12,36)
			return
		var tint := Color("647644") if it.kind=="ammo_carbine" else Color("476d91")
		box(Rect2(center.x-20,center.y-17,40,21),tint,tint.lightened(.28))
		label(it.data.name,center.x-20,center.y-3,WHITE,9,40)
		label("×%d" % it.count,center.x-18,center.y+17,GOLD,12,36)
		return
	if it.kind in ["carbine","pistol"]:
		weapon_icon(it.kind,r.get_center()-Vector2(0,8 if ground_icon else 0),minf(r.size.x/112.0,1.6))
		if ground_icon: label(it.data.name,r.position.x,r.end.y-5,WHITE,11,r.size.x)
		return
	if ground_icon: factor = .45 if it.kind=="splint" else 1.15
	draw_set_transform(r.get_center()-Vector2(0,8 if ground_icon else 0),-.10,Vector2.ONE*factor)
	preload("res://item_icon.gd").draw(self,it.kind)
	draw_set_transform(Vector2.ZERO)
	if r.size.x>=85 or ground_icon: label(it.data.name,r.position.x,r.end.y-5,WHITE,10 if ground_icon else 12,r.size.x)

func tooltip() -> void:
	var lines := []
	var part := part_at()
	var it := item_at()
	if part>=0:
		lines.append("%s   %d / %d ОЗ" % [NAMES[part],hp[part],MAX_HP[part]])
		var names := []
		for worn in inv.covering(part): names.append(worn.data.name)
		lines.append(", ".join(names) if names else "Нет защиты")
		lines.append("Без травм" if hp[part]==MAX_HP[part] else "Травма • перетащите лекарство")
	elif it:
		if not it.known: lines.append("Нажмите для обыска")
		else:
			lines.append(it.data.name)
			lines.append("%d × %d   •   %.2f кг" % [it.data.size.x,it.data.size.y,inv.item_weight(it)])
			if it.data.has("heal"):
				lines.append("+%d ОЗ   •   " % it.data.heal + ("Руки и ноги" if it.kind=="splint" else "Любая зона"))
			elif it.has("count"):
				lines.append("%s   •   %d шт." % [it.data.get("for_weapon","Для верстака"),it.count])
				lines.append("Вместимость • %d шт." % it.data.pack_size)
				lines.append("На такую же пачку • объединить")
				if it.data.has("for_weapon"): lines.append("На магазин • снарядить")
				if it.count>1: lines.append("Shift + ЛКМ   Разделить")
			elif it.has("ammo"):
				lines.append("%s   •   %d / %d" % [Inventory.GOODS[it.data.ammo_type].name,it.ammo,it.data.capacity])
				lines.append("Перетащите патроны на магазин")
				lines.append("Для замены — магазин на оружие")
			else:
				if it.data.has("stats"):
					lines.append("Укусы %d   Царапины %d   Тепло %d" % it.data.stats)
				else:
					lines.append("Слот • "+it.data.slot)
					var mag_data:Dictionary = Inventory.GOODS[it.data.mag_type]
					lines.append("%s   •   %d / %d" % [Inventory.GOODS[mag_data.ammo_type].name,it.mag.ammo,mag_data.capacity] if it.mag else "Магазин извлечён")
					lines.append("Заряжено запасных • %d" % inv.ready_mags(it))
					if it.bag=="" and it.mag: lines.append("Shift + ПКМ   Извлечь магазин")
				if Inventory.SIZES.has(it.data.slot):
					lines.append("Карманы   %s   •   %.1f кг" % [Inventory.SIZES[it.data.slot],Inventory.LIMITS[it.data.slot]])
				if it.has("cargo"): lines.append("В карманах • %d шт." % it.cargo.size())
				lines.append("ПКМ   "+("Снять" if it.bag=="" else "Надеть"))
	if not lines: return
	var h := 22*lines.size()+20
	var pos := (pointer+Vector2(16,18)).min(size-Vector2(290,h))
	box(Rect2(pos,Vector2(288,h)),INK,MUTED)
	for i in lines.size(): label(lines[i],pos.x+12,pos.y+24+i*22,WHITE if i==0 else MUTED,14)

func ground_slot(i:int) -> Rect2:
	return Rect2(748+(i%4)*78,116+floori(i/4.0)*74,74,71)

func draw_environment() -> void:
	var dropping := not drag.is_empty() and (ground_view or GROUND_TAB.has_point(pointer))
	box(GROUND_TAB,Color("203631") if ground_view else INK,MINT if dropping or ground_view else LINE)
	label("Земля   ·   %d" % local_drops.size(),748,91,MINT if ground_view or dropping else WHITE,14,151)
	box(CRATE_TAB,INK if ground_view else Color("203631"),LINE if ground_view else MINT)
	label("Ящик" if inv.nearby else "Нет ящика",905,91,WHITE if inv.nearby else MUTED,14,151)
	if not ground_view: return
	for i in PAGE_SIZE:
		box(ground_slot(i),Color("141a1b"),LINE)
	if local_drops.size()>PAGE_SIZE:
		box(SEARCH,INK,LINE)
		label("‹      %d / %d      ›" % [page+1,ceili(local_drops.size()/float(PAGE_SIZE))],748,515,MINT,16,308)
	label("Перетащите сюда, чтобы выбросить",748,552,MINT if dropping else MUTED,14,308)

func draw_split() -> void:
	box(Rect2(Vector2.ZERO,size),Color("030608b8"))
	box(Rect2(350,182,380,254),INK,LINE)
	label("Разделить пачку",374,220,WHITE,20)
	label(splitting.data.name+"   ·   %d шт." % splitting.count,374,251,MUTED,15)
	box(Rect2(466,279,148,44),Color("172522"),MINT)
	label(str(split_count),466,309,WHITE,23,148)
	label("В исходной пачке останется %d" % (splitting.count-split_count),374,350,MUTED,14,332)
	for r:Rect2 in [LESS,MORE,CANCEL,CONFIRM]:
		box(r,Color("203631") if r==CONFIRM else Color("202a2b"),MINT if r.has_point(pointer) else LINE)
	label("−",LESS.position.x,308,WHITE,22,46)
	label("+",MORE.position.x,308,WHITE,22,46)
	label("Отмена   Esc",374,398,MUTED,14,154)
	label("Разделить   Enter",540,398,MINT,14,166)

func _draw() -> void:
	box(Rect2(-size,size*3),Color("03060885"))
	box(Rect2(Vector2.ZERO,size),Color("0c1011fa"),LINE)
	for x in [367,728]: box(Rect2(x,16,1,548),LINE)
	for y in [57,573]: box(Rect2(0,y,1080,1),LINE)
	for i in 3:
		var x:int = [22,386,748][i]
		label("0%d" % (i+1),x,37,MINT,15)
		label(["ПЕРСОНАЖ","ИНВЕНТАРЬ","ПОБЛИЗОСТИ"][i],x+31,38,WHITE,18)
	label("%.2f кг" % (inv.weight(inv.items)+inv.weight(inv.gear.values())),618,37,GOLD,15)
	draw_body()
	draw_environment()
	for bag in GRID: draw_grid(bag)
	for it in visible_items():
		if not is_same(it,drag): draw_item(it,item_rect(it))
	if inv.nearby and not ground_view:
		var pending := inv.contents("Ящик").filter(func(it): return not it.known).size()
		box(SEARCH,Color("26302d") if pending else INK,GOLD if pending else LINE)
		var caption := "Обыскать   •   осталось %d" % pending if pending else "Обыск завершён"
		if searching: caption = "Прервать   •   %d%%" % int(progress*100)
		label(caption,748,515,GOLD if pending else MUTED,15,308)
		if searching: box(Rect2(748,526,308*progress,4),GOLD)
		if pending: label("Выберите «?» для точечного обыска",748,554,MUTED,13)
	label(message if remaining>0 else "ЛКМ   Перетащить    /    Лекарство на травму        ПКМ   Перенести или надеть",22,603,GOLD if remaining>0 else MUTED)
	label("TAB  /  ESC     Закрыть",898,603,WHITE)
	if splitting: draw_split()
	elif drag:
		var pos := pointer-offset
		if drag.has("count") and (item_at().has("count") or item_at().has("ammo")): pos = pointer+Vector2(14,12)
		draw_item(drag,Rect2(pos,Vector2(drag.data.size)*CELL),true)
	else: tooltip()
