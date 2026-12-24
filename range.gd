extends "res://location.gd"

func build_map() -> void:
	exit_point = Vector3(18, .06, 5)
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
	crate(.1, .12, .5)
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
