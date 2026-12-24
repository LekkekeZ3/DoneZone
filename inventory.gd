extends RefCounted

signal equipment_changed

const PRIMARY := "Двуручное оружие"
const SIDEARM := "Пистолет"
const SLOTS := ["Голова","Куртка","Брюки","Жилет","Рюкзак","Обувь",PRIMARY,SIDEARM]
const SIZES := {"Куртка":Vector2i(5,2), "Брюки":Vector2i(4,2), "Рюкзак":Vector2i(7,4), "Ящик":Vector2i(7,8)}
const LIMITS := {"Куртка":2.0,"Брюки":2.5,"Рюкзак":14.0,"Ящик":40.0}
const GOODS := {
	"cloth":{"name":"Ткань","size":Vector2i.ONE,"kg":.08,"pack_size":12,"resource":true},
	"metal":{"name":"Металл","size":Vector2i.ONE,"kg":.25,"pack_size":10,"resource":true},
	"cord":{"name":"Шнур","size":Vector2i.ONE,"kg":.05,"pack_size":12,"resource":true},
	"leather":{"name":"Кожа","size":Vector2i.ONE,"kg":.18,"pack_size":10,"resource":true},
	"antiseptic":{"name":"Антисептик","size":Vector2i.ONE,"kg":.12,"pack_size":8,"resource":true},
	"carbine":{"name":"Карабин","size":Vector2i(5,2),"kg":3.22,"slot":PRIMARY,"mag_type":"mag_carbine","reload_time":2.0,"damage":45,"delay":.18},
	"pistol":{"name":"Пистолет","size":Vector2i(2,1),"kg":.77,"slot":SIDEARM,"mag_type":"mag_pistol","reload_time":1.5,"damage":25,"delay":.23},
	"mag_carbine":{"name":"Магазин карабина","size":Vector2i(1,2),"kg":.18,"ammo_type":"ammo_carbine","capacity":10},
	"mag_pistol":{"name":"Магазин пистолета","size":Vector2i.ONE,"kg":.08,"ammo_type":"ammo_pistol","capacity":8},
	"ammo_carbine":{"name":"7,62×39","size":Vector2i.ONE,"kg":.016,"pack_size":30,"for_weapon":"Карабин"},
	"ammo_pistol":{"name":"9×18","size":Vector2i.ONE,"kg":.010,"pack_size":24,"for_weapon":"Пистолет"},
	"parka":{"name":"Парка","size":Vector2i(2,2),"kg":1.7,"slot":"Куртка","parts":[1,2,3],"stats":[9,24,80]},
	"cargo":{"name":"Карго","size":Vector2i(2,2),"kg":1.1,"slot":"Брюки","parts":[4,5],"stats":[15,32,35]},
	"coat": {"name":"Куртка","size":Vector2i(2,2),"kg":1.2,"slot":"Куртка","parts":[1,2,3],"stats":[12,30,55]},
	"pants":{"name":"Джинсы","size":Vector2i(2,2),"kg":.8,"slot":"Брюки","parts":[4,5],"stats":[8,18,25]},
	"pack":{"name":"Рюкзак","size":Vector2i(2,3),"kg":1.1,"slot":"Рюкзак","parts":[1],"stats":[4,8,5]},
	"vest":{"name":"Бронежилет","size":Vector2i(2,3),"kg":3.5,"slot":"Жилет","parts":[1],"stats":[55,60,15]},
	"cap":{"name":"Шапка","size":Vector2i(2,1),"kg":.2,"slot":"Голова","parts":[0],"stats":[4,9,40]},
	"boots":{"name":"Ботинки","size":Vector2i(2,2),"kg":1.3,"slot":"Обувь","parts":[4,5],"stats":[12,20,20]},
	"wrap":{"name":"Бинт","size":Vector2i.ONE,"kg":.1,"heal":6},
	"pills":{"name":"Таблетки","size":Vector2i.ONE,"kg":.05,"heal":3},
	"splint":{"name":"Шина","size":Vector2i(1,3),"kg":.45,"heal":12},
	"kit":{"name":"Аптечка","size":Vector2i(2,2),"kg":.7,"heal":18}
}

var items: Array[Dictionary] = []
var gear := {}
var active_slot := ""

func select_weapon(slot:String) -> void:
	if slot != "" and (slot not in [PRIMARY,SIDEARM] or not gear.has(slot)):
		return
	active_slot = "" if slot == active_slot else slot
	equipment_changed.emit()
var crates := {}
var nearby := 0
var ground: Array[Dictionary] = []

func on_ground(point:Vector3) -> Array:
	return ground.filter(func(it): return it.marker.visible and point.distance_to(it.marker.global_position) <= 2.2)

func discard(it:Dictionary, marker:Node3D) -> void:
	if it.bag == "":
		var pockets := contents(it.data.slot)
		if pockets:
			it.cargo = pockets
			for entry in pockets: items.erase(entry)
	remove(it)
	it.bag = "Земля"
	it.marker = marker
	ground.push_front(it)

func make(kind:String, bag:String, x:=0, y:=0) -> Dictionary:
	var item := {"kind":kind,"data":GOODS[kind],"bag":bag,"pos":Vector2i(x,y),"known":bag!="Ящик"}
	if item.data.has("mag_type"):
		item.mag = make(item.data.mag_type,"Оружие")
		item.mag.ammo = item.mag.data.capacity
	elif item.data.has("capacity"):
		item.ammo = 0
	elif item.data.has("pack_size"):
		item.count = 1 if item.data.has("resource") else item.data.pack_size
	return item

func best_mag(weapon:Dictionary) -> Dictionary:
	var best := {}
	for mag in items:
		if mag.kind==weapon.data.mag_type and mag.ammo>best.get("ammo",0):
			best = mag
	return best

func ready_mags(weapon:Dictionary) -> int:
	var total := 0
	for mag in items:
		if mag.kind==weapon.data.mag_type and mag.ammo>0: total += 1
	return total

func load_rounds(stack:Dictionary,mag:Dictionary) -> int:
	if not stack.known or not mag.known or not stack.has("count") or mag.data.get("ammo_type")!=stack.kind: return 0
	var amount := mini(stack.count,mag.data.capacity-mag.ammo)
	if mag.bag!=stack.bag and LIMITS.has(mag.bag):
		var free_kg:float = LIMITS[mag.bag]-weight(contents(mag.bag))
		amount = mini(amount,floori((free_kg+.0001)/stack.data.kg))
	if amount<=0: return 0
	mag.ammo += amount
	stack.count -= amount
	if not stack.count: remove(stack)
	return amount

func swap_mag(weapon:Dictionary,mag:Dictionary) -> bool:
	if not mag or mag.kind!=weapon.data.mag_type or not is_same(gear.get(weapon.data.slot),weapon): return false
	var index := items.find(mag)
	if index<0 or not is_same(items[index],mag): return false
	var old:Dictionary = weapon.mag
	if old:
		var kg := weight(contents(mag.bag))-item_weight(mag)+item_weight(old)
		if kg>LIMITS[mag.bag]+.0001: return false
		old.bag = mag.bag
		old.pos = mag.pos
		items[index] = old
	else:
		items.remove_at(index)
	mag.bag = "Оружие"
	weapon.mag = mag
	equipment_changed.emit()
	return true

func eject_mag(weapon:Dictionary) -> bool:
	var mag:Dictionary = weapon.mag
	if not mag or weapon.bag!="": return false
	for bag in ["Рюкзак","Куртка","Брюки"]:
		if not gear.has(bag): continue
		for y in SIZES[bag].y:
			for x in SIZES[bag].x:
				var cell := Vector2i(x,y)
				if fits(mag,bag,cell):
					mag.bag = bag
					mag.pos = cell
					items.append(mag)
					weapon.mag = {}
					equipment_changed.emit()
					return true
	return false

func _init() -> void:
	for kind in ["coat","pants","pack"]:
		gear[GOODS[kind].slot] = make(kind,"")
	items.assign([make("wrap","Куртка"),make("wrap","Куртка",1),make("pills","Брюки"),make("splint","Рюкзак"),make("kit","Рюкзак",2)])
	for i in 2:
		var kind := "mag_carbine" if i==0 else "mag_pistol"
		var spare := make(kind,"Рюкзак",5+i,1)
		var stack := make(spare.data.ammo_type,"Рюкзак",5+i)
		items.append(stack)
		items.append(spare)
		load_rounds(stack,spare)
		items.append(make(kind,"Рюкзак",4+i*2,2))

func open_crate(id:int) -> void:
	nearby = id
	if id and not crates.has(id):
		crates[id] = [make("wrap","Ящик",1,1),make("cap","Ящик",4,0),make("vest","Ящик",3,2),make("boots","Ящик",0,4),make("kit","Ящик",5,6),make("pills","Ящик",3,6)]
		crates[id].append(make("ammo_carbine","Ящик",5,3))
		crates[id].append(make("ammo_pistol","Ящик",6,3))
		crates[id].append(make("mag_carbine","Ящик",2,4))
		crates[id].append(make("mag_pistol","Ящик",6,1))
		# Player storage is already registered and never enters this loot branch.
		var resources := ["cloth","metal","cord","leather","antiseptic"]
		resources.shuffle()
		for x in 4:
			var stack := make(resources[x],"Ящик",x,0)
			stack.count = randi_range(2,4) if stack.kind=="cloth" else randi_range(1,3)
			crates[id].append(stack)

func contents(bag:String) -> Array:
	if bag == "Ящик":
		return crates.get(nearby,[])
	return items.filter(func(it): return it.bag == bag)

func item_weight(it:Dictionary) -> float:
	var kg:float = it.data.kg * it.get("count",1)
	if it.has("ammo"):
		kg += it.ammo * GOODS[it.data.ammo_type].kg
	if it.get("mag",{}): kg += item_weight(it.mag)
	return kg

func weight(list:Array) -> float:
	var kg := 0.0
	for it in list:
		kg += item_weight(it)
	return kg

func merge_capacity(source:Dictionary,target:Dictionary) -> int:
	if is_same(source,target) or not source.has("count") or not target.has("count"): return 0
	if not source.known or not target.known or source.kind!=target.kind: return 0
	var space:int = target.data.pack_size-target.count
	if target.bag!="Земля" and target.bag!=source.bag:
		var free_kg:float = LIMITS[target.bag]-weight(contents(target.bag))
		space = mini(space,floori((free_kg+.0001)/target.data.kg))
	return clampi(space,0,source.count)

func merge_ammo(source:Dictionary,target:Dictionary) -> int:
	var amount := merge_capacity(source,target)
	if amount>0:
		target.count += amount
		source.count -= amount
		if source.count==0: remove(source)
	return amount

func split_ammo(source:Dictionary,amount:int,place_ground:Callable) -> bool:
	if not source.has("count") or not source.known or amount<1 or amount>=source.count: return false
	var part := make(source.kind,source.bag)
	part.known = true
	part.count = amount
	if source.bag=="Земля":
		part.marker = place_ground.call(source.marker.global_position,source.kind)
		source.count -= amount
		ground.push_front(part)
		return true
	# Deduct before checking the weight of a split in the same container.
	source.count -= amount
	var bags := [source.bag]
	if source.bag!="Ящик":
		for bag in ["Рюкзак","Куртка","Брюки"]:
			if bag!=source.bag and gear.has(bag): bags.append(bag)
	for bag in bags:
		for y in SIZES[bag].y:
			for x in SIZES[bag].x:
				if not fits(part,bag,Vector2i(x,y)): continue
				part.pos = Vector2i(x,y)
				part.bag = bag
				if bag=="Ящик": crates[nearby].append(part)
				else: items.append(part)
				return true
	source.count += amount
	return false

func fits(it:Dictionary, bag:String, cell:Vector2i) -> bool:
	return fits_contents(it,bag,cell,contents(bag))

func fits_contents(it:Dictionary, bag:String, cell:Vector2i, existing:Array) -> bool:
	if bag == "Ящик":
		if not nearby: return false
	elif not gear.has(bag) or it.data.get("slot") == bag:
		return false
	var area := Rect2i(cell,it.data.size)
	if not Rect2i(Vector2i.ZERO,SIZES[bag]).encloses(area): return false
	var kg := item_weight(it)
	for other in existing:
		if is_same(it,other): continue
		if area.intersects(Rect2i(other.pos,other.data.size)): return false
		kg += item_weight(other)
	return kg <= LIMITS[bag]+.0001

func remove(it:Dictionary) -> void:
	if it.bag == "Земля":
		ground.erase(it)
		it.marker.queue_free()
		it.erase("marker")
	elif it.bag == "":
		if active_slot == it.data.slot: active_slot = ""
		gear.erase(it.data.slot)
		equipment_changed.emit()
	elif it.bag == "Ящик":
		crates[nearby].erase(it)
	else:
		items.erase(it)

func move(it:Dictionary, bag:String, cell:Vector2i) -> bool:
	if not it.known: return false
	if it.has("cargo") and bag != "": return false
	if it.bag == "" and not contents(it.data.slot).is_empty(): return false
	if bag == "":
		if not it.data.has("slot") or gear.has(it.data.slot): return false
	elif not fits(it,bag,cell): return false
	remove(it)
	it.bag = bag
	it.pos = cell
	if bag == "":
		gear[it.data.slot] = it
		equipment_changed.emit()
		if it.has("cargo"):
			items.append_array(it.cargo)
			it.erase("cargo")
	elif bag == "Ящик":
		crates[nearby].append(it)
	else:
		items.append(it)
	return true

func transfer(it:Dictionary) -> bool:
	var targets := ["Куртка","Брюки","Рюкзак"] if it.bag in ["Ящик","Земля",""] else ["Ящик"]
	for bag in targets:
		for y in SIZES[bag].y:
			for x in SIZES[bag].x:
				if move(it,bag,Vector2i(x,y)): return true
	return false

func covering(part:int) -> Array:
	return gear.values().filter(func(it): return part in it.data.get("parts",[]))

func protection(part:int, stat:int) -> int:
	var result := 0
	for it in covering(part):
		result += it.data.stats[stat]
	return mini(100,result)
