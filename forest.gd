extends "res://location.gd"

func build_map() -> void:
	exit_point = Vector3(0,.04,-14)
	block(0,-.3,0,90,.3,90,"607847")
	block(0,0,0,4,.035,48,"947b59")
	for side in [-1,1]:
		add_box(Vector3(side*22,2,0),Vector3(.25,4,44))
		add_box(Vector3(0,2,side*22),Vector3(44,4,.25))
		for i in range(-22,23,2):
			pine(side*22,i,1.3)
			pine(i,side*22,1.15)
	var rng := RandomNumberGenerator.new()
	rng.seed = 64
	for i in 95:
		var x := rng.randf_range(-21,21)
		var z := rng.randf_range(-21,21)
		if absf(x)>11 or (absf(x)>3 and absf(z)>10):
			pine(x,z,rng.randf_range(.75,1.45))
	for side in [-1,1]:
		var cabin := preload("res://building/cottage.tscn").instantiate()
		cabin.position = Vector3(side*7,0,side*4)
		cabin.rotation.y = -side*PI/2
		add_child(cabin)
		crate(side*4,0,-side*6)
		crate(side*5.5,0,-side*6)
		obstacle = ""
		for i in 4:
			block(side*(1.9+i*.83),.04,side*8,.8,1,.65,"856242")
			block(side*(1.9+i*.83),.69,side*8,.81,.14,.67,"e6b85a",false)
	register_buildings()
