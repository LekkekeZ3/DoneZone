extends "res://location.gd"

const GATE := Vector3(-3,0,-5)
const DOORWAY := Rect2i(-4,-6,2,1)
var raid_menu = preload("res://raid_menu.gd").new()
var initialized := false
var workshop = preload("res://workbench.gd").new()
var builder = preload("res://construction.gd").new()

func build_map() -> void:
	home = true
	$Camera3D.target_size = 16
	$Camera3D.view_angle = 360
	$Sun.light_energy = .46
	var env := get_viewport().world_3d.environment
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0b1218")
	env.ambient_light_energy = .38
	block(0,-.44,0,15,.43,13,"202a30")
	for x in range(-7,7):
		for z in range(-6,6):
			block(x+.5,-.01,z+.5,.985,.01,.985,["687577","717b7b","6c7676"][posmod(x*7+z*13,3)],false)
	# Near walls are cut away, with full-height collision.
	for side in [-1,1]:
		add_box(Vector3(7.25*side,1.8,0),Vector3(.5,3.6,13))
		add_box(Vector3(0,1.8,6.25*side),Vector3(14,3.6,.5))
		var h := 3.7 if side < 0 else .28
		block(7.25*side,0,0,.5,h,13,"303d44",false)
		block(0,0,6.25*side,14,h,.5,"303d44",false)
		block(7.25*side,h,0,.55,.1,13,"17242a",false)
		block(0,h,6.25*side,14,.1,.55,"17242a",false)
	for i in 7:
		for j in 3:
			block(-6+i*2,.08+j*1.16,-6,1.97,1.14,.08,"748181" if j else "42575a",false)
			if i<6: block(-7,.08+j*1.16,-5+i*2,.08,1.14,1.97,"798384" if j else "42575a",false)
	for z in [-5.85,-2,2,5.85]:
		block(-6.94,0,z,.26,3.69,.26,"35444a",false)
		block(-6.8,.95,z,.05,.42,.28,"ecad49",false)
	for y in [2.91,3.21]:
		var pipe := CylinderMesh.new()
		pipe.height = 12
		pipe.top_radius = .1
		pipe.bottom_radius = .1
		place(pipe,Vector3(-6.7,y,0),"b25834" if y>3 else "343f45")
		get_child(-1).rotation.x = PI/2
		for z in range(-5,6,2):
			block(-6.7,y-.14,z,.28,.28,.09,"253239",false)
	for z in [-4,0,4]:
		block(-6.91,1.77,z,.16,.8,1.5,"233138",false)
		for j in 6:
			block(-6.8,1.82+j*.12,z,.08,.045,1.36,"516167",false)
		fixture(Vector3(-6.54,2.68,z),Vector3(.17,.1,1.35),Color("a5e9ff"))
	for x in [-6,0,6]:
		block(x,0,-5.92,.35,3.69,.32,"35444a",false)
		for y in [.75,1.13,1.51]:
			block(x,y,-5.74,.35,.16,.05,"f5ae48",false)
	door()
	fixture(Vector3(3,2.78,-5.83),Vector3(1.85,.1,.15),Color("a5e9ff"))
	for x in [-3.5,3.5]:
		light_at(Vector3(x,3.9,1.7),Color("cceaff"),3.4,8)
	# Drain and perimeter markings.
	for x in range(-6,7):
		block(x,.006,5.65,.96,.012,.24,"273337",false)
		for j in 6:
			block(x-.4+j*.16,.018,5.65,.05,.008,.24,"697777",false)
	for x in [-6.7,6.7]:
		block(x,.005,0,.045,.008,11,"dbac5c",false)
	add_child(builder)
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	layer.add_child(workshop)
	layer.add_child(raid_menu)
	raid_menu.depart.connect(travel)
	if profile.has("gear"):
		for entry in profile.drops:
			var it: Dictionary = entry.item.duplicate(true)
			it.marker = panel.ground_model(entry.point,it.kind)
			if it.has("mag") and not it.mag:
				it.marker.mesh = panel.models.model(it.kind,false,false,true)
			inv.ground.append(it)
	else:
		panel.place_starter_gear()
	panel.visibility_changed.connect(checkpoint)
	initialized = true


func light_at(point: Vector3, color: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = point
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	add_child(light)

func fixture(point: Vector3, dimensions: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	place(mesh,point,color.to_html(false))
	mesh.material.emission_enabled = true
	mesh.material.emission = color
	mesh.material.emission_energy_multiplier = 2
	light_at(point+Vector3.DOWN*.25,color,3,4.7)

func door() -> void:
	var x := GATE.x
	block(x,0,-5.86,3.4,3.45,.28,"1d292f",false)
	for s in [-1,1]:
		block(x+s*.68,.04,-5.68,1.32,2.8,.15,"45575d",false)
		for j in 3:
			block(x+s*.7,.16+j*.88,-5.59,1.04,.72,.06,"5b6f72",false)
		block(x+s*1.51,0,-5.62,.24,3.09,.22,"293941",false)
		block(x+s*.12,.13,-5.54,.08,2.54,.08,"d1913c",false)
	for j in 10:
		block(x-1.35+j*.3,.005,-5.23,.15,.01,.41,"f4b34e",false)
		get_child(-1).rotation.y = .45
	fixture(Vector3(x,3.41,-5.54),Vector3(1.85,.09,.16),Color("ffcb7e"))
	var signboard := Label3D.new()
	signboard.position = Vector3(x,3.07,-5.48)
	signboard.text = "ВЫХОД В РЕЙД"
	signboard.font_size = 48
	signboard.pixel_size = .0085
	signboard.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signboard.no_depth_test = true
	signboard.outline_size = 12
	signboard.modulate = Color("ffe7b5")
	add_child(signboard)

func near_gate() -> bool:
	return player.global_position.distance_to(GATE) < 2.1

func near_workbench() -> bool:
	for id in builder.bodies:
		if builder.layout[id].kind != builder.Furniture.WORKBENCH: continue
		var body: StaticBody3D = builder.bodies[id]
		var p := body.to_local(player.global_position)
		var distance := Vector2(maxf(absf(p.x)-.95,0),maxf(absf(p.z)-.45,0))
		if distance.length() <= 1.35 and panel.clear_view(body.global_position+Vector3.UP*.85,body):
			return true
	return false

func interaction_hint() -> String:
	status_label.text = "БУНКЕР    /    Материалы   %d\nB   Строительство    •    Tab   Инвентарь" % profile.materials
	var actions := PackedStringArray()
	if near_gate(): actions.append("F   Выбрать локацию для рейда")
	if near_workbench(): actions.append("E   Верстак   /   Крафт")
	return "     •     ".join(actions) if actions else "Подойдите к шлюзу, чтобы выйти в рейд"

func interact(key: Key) -> void:
	if key == KEY_F and near_gate() and not get_tree().paused:
		raid_menu.open()

func save_profile() -> bool:
	profile.drops = []
	for it in inv.ground:
		var item: Dictionary = it.duplicate()
		item.erase("marker")
		profile.drops.append({"item":item, "point":it.marker.global_position})
	return super.save_profile()

func checkpoint() -> void:
	if initialized and not changing and not panel.visible: save_profile()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and initialized and not changing:
		save_profile()
