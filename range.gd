extends Node3D

var materials := {}
var obstacle := ""
var obstacles := {}

func paint(mesh: PrimitiveMesh, tint: String) -> void:
	if not materials.has(tint):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(tint)
		mat.roughness = 0.9
		materials[tint] = mat
	mesh.material = materials[tint]

func place(mesh: PrimitiveMesh, point: Vector3, tint: String) -> void:
	paint(mesh, tint)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = point
	add_child(part)
	if not obstacle.is_empty():
		if not obstacles.has(obstacle):
			obstacles[obstacle] = []
		obstacles[obstacle].append(part)

# The position is the center of the bottom face.
func block(x: float, y: float, z: float, w: float, h: float, d: float, tint: String, solid := true) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, h, d)
	var center := Vector3(x, y + h / 2, z)
	place(mesh, center, tint)
	if solid:
		add_box(center, mesh.size)

func add_box(center: Vector3, dimensions: Vector3) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	collider.shape = box
	body.add_child(collider)
	body.position = center
	add_child(body)

func pine(x: float, z: float, s: float) -> void:
	obstacle = "pine_%s" % get_child_count()
	block(x, 0, z, 0.35, 1.6 * s, 0.35, "614937")
	for i in 3:
		var crown := CylinderMesh.new()
		crown.radial_segments = 8
		crown.bottom_radius = (1.55 - i * 0.29) * s
		crown.top_radius = 0
		crown.height = 2.8 * s
		place(crown, Vector3(x, (2.1 + i * 0.88) * s, z), ["244b41", "326151", "457963"][i])

func crate(x: float, y: float, z: float) -> void:
	obstacle = "crate_%s" % get_child_count()
	block(x, y, z, 1.4, 1.3, 1.4, "c78d50")
	for offset in [-0.48, 0.48]:
		block(x + offset, y, z, 0.1, 1.32, 1.44, "674c37", false)
		block(x, y + 0.65 + offset, z, 1.42, 0.11, 1.42, "976139", false)

func _ready() -> void:
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cedfff")
	env.ambient_light_energy = 0.54
	get_viewport().world_3d.environment = env
	block(0, -0.3, 0, 180, 0.3, 180, "819459")
	block(0, 0, 5, 180, 0.05, 6, "454e55")
	for x in range(-72, 73, 4):
		block(x, 0.05, 5, 2, 0.01, 0.12, "f3c464", false)
	for z in [2.35, 7.65]:
		block(0, 0.05, z, 180, 0.01, 0.09, "ede3c9", false)
	# Concrete apron and cutaway warehouse.
	for side in [-90, 90]:
		add_box(Vector3(side, 2, 0), Vector3(0.2, 4, 180))
		add_box(Vector3(0, 2, side), Vector3(180, 4, 0.2))
	add_box(Vector3(0, 0.06, -4), Vector3(20, 0.12, 12))
	for x in range(-9, 10, 2):
		for z in range(-9, 2, 2):
			block(x, 0, z, 1.97, 0.12, 1.97, "aaa99d", false)
	for x in [-7, -5.4, -3.8]:
		crate(x, 0.12, -7.5)
	crate(-7, 1.44, -7.5)
	crate(-7, 0.12, -5.9)
	obstacle = ""
	for x in [1, 4, 7]:
		block(x, 0.12, -1, 0.12, 0.015, 5, "fff0bf", false)
		block(x + 1.5, 0.12, -3.5, 3, 0.015, 0.12, "fff0bf", false)
	for x in [2, 6]:
		obstacle = "container_%s" % x
		block(x, 0.12, -7, 3.6, 2.35, 4.5, "aa4933")
		for i in 9:
			block(x - 1.6 + i * 0.4, 0.12, -7, 0.12, 2.4, 4.58, "cc603b", false)
	add_stairs(Vector3(-4.4,.12,-1),0,.25,.8,5,"75848a")
	add_stairs(Vector3(2.5,.12,.55),90,.12,.55,6,"66857d")
	add_stairs(Vector3(5,.12,.55),90,.18,.38,8,"7988a5")
	add_stairs(Vector3(7.5,.12,.55),90,.24,.31,9,"a57356")
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for i in 130:
		var x := rng.randf_range(-32, 32)
		var z := rng.randf_range(-32, 32)
		if x > 9 and x < 31 and z > -8 and z < 3:
			continue
		if absf(z - 5) > 5 and (absf(x) > 12 or absf(z) > 12):
			pine(x, z, rng.randf_range(0.65, 1.35))
	obstacle = "rail"
	for x in range(-10, 11, 2):
		block(x, 0, 9, 0.16, 0.85, 0.16, "51575b")
	block(0, 0.48, 9, 20, 0.24, 0.12, "bfc6c3")
	build_two_storeys()
	register_buildings()
	for key in obstacles:
		var solid_view := str(key).ends_with("_wall") or str(key).begins_with("container_") or str(key).begins_with("crate_")
		$Camera3D.register_obstacle(obstacles[key],solid_view,str(key).ends_with("_wall"),str(key))

func build_two_storeys() -> void:
	var template := preload("res://building/cottage.tscn")
	var ground := template.instantiate()
	ground.name = "Townhouse"
	ground.position = Vector3(24.5,0,-2)
	var upper := template.instantiate()
	upper.name = "Upper"
	upper.position.y = 3
	for house in [ground,upper]:
		for part in house.get_children():
			if part.name.contains("partition") or (house==ground and part.name.begins_with("roof")) or (house==upper and (part.name.begins_with("floor") or part.name.begins_with("doorway"))):
				part.free()
	var window := preload("res://building/window.tscn").instantiate()
	window.position = Vector3(0,0,2.95)
	upper.add_child(window)
	ground.upper = upper
	upper.upstairs = true
	ground.add_child(upper)
	add_child(ground)
	obstacle = ""
	# Deck leaves a full stairwell along the back wall.
	for spec in [Vector4(24.5,-1.15,7,4.1),Vector4(27.35,-4.05,1.3,1.7),Vector4(21.125,-4.05,.25,1.7)]:
		block(spec.x,2.90,spec.y,spec.z,.10,spec.w,"b7865d")
		ground.deck.append(get_child(-2))
	var stairs := preload("res://staircase.tscn").instantiate()
	stairs.position = Vector3(26.7,0,-4.05)
	stairs.rotation.y = PI
	stairs.width = 1.7
	stairs.count = 14
	stairs.depth = .3
	stairs.rise = 3.0/14
	stairs.landing = 1.25
	stairs.tint = Color("936340")
	add_child(stairs)
	ground.stairs = stairs
	obstacles[stairs.name] = stairs.find_children("*","MeshInstance3D",false,false)
	# Leave the landing open. The long edge faces a drop onto the lower treads.
	add_box(Vector3(24.65,3.47,-3.18),Vector3(4.3,.96,.08))
	for i in 9:
		block(22.54+i*.5275,3,-3.18,.048,.93,.048,"71442c",false)
		get_child(-1).add_to_group("stair_guard")
		ground.deck.append(get_child(-1))
	for y in [3.15,3.91]:
		block(24.65,y,-3.18,4.3,.055,.08,"573521",false)
		get_child(-1).add_to_group("stair_guard")
		ground.deck.append(get_child(-1))
	$Camera3D.blockers.append(AABB(Vector3(21,2.90,-3.2),Vector3(7,.10,4.1)))

func register_buildings() -> void:
	for house in get_tree().get_nodes_in_group("building"):
		if is_ancestor_of(house):
			$Camera3D.houses.append(house)
			if house.upstairs:
				continue
			house.door = preload("res://building/door.gd").new()
			house.add_child(house.door)
			house.door.install($Camera3D)
			obstacle = ""
			for i in 5:
				var tile: Vector3 = house.to_global(Vector3(0,0,3.36+i*.72))
				block(tile.x,0,tile.z,1.6,.035,.68,"b6ad98",false)
				get_child(-1).rotation.y = house.rotation.y
			for x in ([-2.5,2.4] if not house.upper else [-2.4]):
				var point: Vector3 = house.to_global(Vector3(x,.055,-2))
				if house.upper:
					point.z = -1
				crate(point.x,point.y,point.z)
	for module in get_tree().get_nodes_in_group("building_wall"):
		if is_ancestor_of(module):
			$Camera3D.register_module(module)
	$Camera3D.finish_wall_joints()
	for house in $Camera3D.houses:
		if not house.upstairs:
			house.prepare_cover()
	obstacle = ""


func add_stairs(base: Vector3, yaw: float, rise: float, depth: float, count: int, color: String) -> void:
	var flight := preload("res://staircase.tscn").instantiate()
	flight.position = base
	flight.rotation_degrees.y = yaw
	flight.rise = rise
	flight.depth = depth
	flight.count = count
	flight.tint = Color(color)
	add_child(flight)
	obstacles[flight.name] = flight.find_children("*","MeshInstance3D",false,false)








