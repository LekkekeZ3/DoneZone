extends StaticBody3D

var opened := false
var busy := false
var camera: Camera3D
var index: int
var wall_index: int
var visual := Node3D.new()
var size := Vector3(1.31,2.31,.045)
var fade := 0.0
var marker: MeshInstance3D
var wall_fade := 0.0

func _process(delta: float) -> void:
	# Test the moving leaf in its own coordinates, including during the swing.
	var local_player := visual.to_local(camera.player.global_position)
	var ray := visual.global_basis.inverse()*camera.global_basis.z*6.0
	var leaf := AABB(Vector3(-size.x,0,-size.z*.5),size).grow(.16)
	var covered := false
	for h in [.15,.9,1.65]:
		var origin: Vector3 = local_player+Vector3.UP*h
		if leaf.intersects_segment(origin,origin+ray) != null:
			covered = true
			break
	var target := float(covered)
	fade = move_toward(fade,target,delta*(6.0 if target>fade else 3.8))
	var amount := maxf(wall_fade,smoothstep(0,1,fade))
	for part in visual.get_children():
		var opacity := amount if part == marker else 1.0-amount
		part.visible = opacity > .001
		part.transparency = 1.0-opacity

func panel(pos: Vector3, dimensions: Vector3, color: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color)
	mesh.material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = pos
	visual.add_child(part)
	return part

func install(cam: Camera3D) -> void:
	camera = cam
	position = Vector3(.655,0,2.95)
	add_child(visual)
	panel(Vector3(-.655,1.155,0),size,"764731")
	for y in [.56,1.68]:
		panel(Vector3(-.655,y,0),Vector3(1.04,.89,.056),"965e39")
		panel(Vector3(-.655,y,0),Vector3(.92,.77,.064),"845132")
	panel(Vector3(-1.19,1.1,0),Vector3(.07,.2,.09),"38291f")
	panel(Vector3(-1.12,1.13,0),Vector3(.19,.035,.14),"eabb65")
	# Share the hinge so the floor line follows the actual door swing.
	marker = panel(Vector3(-size.x*.5,.085,0),Vector3(size.x,.055,.13),"e6a352")
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.visible = false
	var collision := CollisionShape3D.new()
	collision.shape = BoxShape3D.new()
	collision.shape.size = size
	collision.position = Vector3(-.655,1.155,0)
	add_child(collision)
	index = cam.blockers.size()
	wall_index = cam.wall_boxes.size()
	cam.blockers.append(bounds())
	cam.wall_boxes.append(bounds())

func bounds() -> AABB:
	# Include the jambs in the closed sight blocker to seal the two narrow gaps.
	if not opened:
		return global_transform * AABB(Vector3(-1.365,0,-.05),Vector3(1.42,2.35,.1))
	return global_transform * AABB(Vector3(-size.x,0,-size.z*.5),size)

func _unhandled_key_input(event: InputEvent) -> void:
	if busy or not event.pressed or event.echo or (event.physical_keycode != KEY_E and event.keycode != KEY_E):
		return
	var p: Vector3 = get_parent().to_local(camera.player.global_position)-Vector3(0,0,2.95)
	if absf(p.y)>.65 or absf(p.x)>1.05 or p.length()>1.85:
		return
	if opened and absf(p.z)<.38 and absf(p.x)<.98:
		return
	get_viewport().set_input_as_handled()
	busy = true
	var angle := (PI*.5 if p.z>=0 else -PI*.5) if not opened else 0.0
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(visual,"rotation:y",angle-rotation.y,.23)
	await tween.finished
	rotation.y = angle
	visual.rotation.y = 0
	opened = not opened
	camera.blockers[index] = bounds()
	camera.wall_boxes[wall_index] = bounds()
	camera.sync_blockers()
	busy = false

