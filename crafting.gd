extends RefCounted

const Inventory = preload("res://inventory.gd")
const RECIPES := {
	"wrap":{"cloth":2},
	"splint":{"metal":1,"cord":1,"cloth":1},
	"kit":{"cloth":3,"antiseptic":2,"cord":1},
	"cap":{"cloth":3,"cord":1},
	"boots":{"leather":3,"cord":2},
	"cargo":{"cloth":4,"leather":1,"cord":2},
	"parka":{"cloth":5,"leather":2,"cord":1},
	"vest":{"metal":5,"cloth":3,"leather":2}
}

static func supplies(inv: Inventory, storage: Dictionary) -> Dictionary:
	var total := {}
	for source in [inv.items]+storage.values():
		for it in source:
			if it.known and it.data.has("resource"):
				total[it.kind] = total.get(it.kind,0)+it.count
	return total

static func enough(kind: String, total: Dictionary) -> bool:
	for key in RECIPES[kind]:
		if total.get(key,0)<RECIPES[kind][key]: return false
	return true

# Build replacement lists first so even a completely full bag can use a newly
# freed slot. Unchanged items keep their identity (e.g. a selected magazine).
static func remaining(source: Array, needs: Dictionary) -> Array:
	var result := []
	for it in source:
		var amount: int = needs.get(it.kind,0)
		if not it.known or amount==0:
			result.append(it)
			continue
		var used := mini(amount,it.count)
		needs[it.kind] -= used
		if used<it.count:
			var rest: Dictionary = it.duplicate()
			rest.count -= used
			result.append(rest)
	return result

static func plan(inv: Inventory, storage: Dictionary, kind: String) -> Dictionary:
	if not RECIPES.has(kind): return {}
	var needs: Dictionary = RECIPES[kind].duplicate()
	var items := remaining(inv.items,needs)
	var containers := {}
	for id in storage:
		containers[id] = remaining(storage[id],needs)
	for amount in needs.values():
		if amount>0: return {}
	var output := inv.make(kind,"Рюкзак")
	for bag in ["Рюкзак","Куртка","Брюки"]:
		if not inv.gear.has(bag): continue
		var existing := items.filter(func(it): return it.bag==bag)
		var dims: Vector2i = Inventory.SIZES[bag]
		for y in range(dims.y-output.data.size.y+1):
			for x in range(dims.x-output.data.size.x+1):
				var cell := Vector2i(x,y)
				if inv.fits_contents(output,bag,cell,existing):
					output.bag = bag
					output.pos = cell
					items.append(output)
					return {"items":items,"storage":containers,"bag":bag}
	return {}

static func craft(inv: Inventory, storage: Dictionary, kind: String) -> String:
	var result := plan(inv,storage,kind)
	if result.is_empty(): return ""
	inv.items.assign(result.items)
	# The same arrays are referenced by the in-world storage bodies.
	for id in storage: storage[id].assign(result.storage[id])
	return result.bag
