extends Node3D

var cutaway := 0.0
var roof: Array[MeshInstance3D] = []
var upper: Node3D
var upstairs := false
var peeking := false
var door: StaticBody3D
var deck: Array = []
var stairs: Node3D
var windows: Array[Node3D] = []
var floor_alpha := 1.0
var rail_fade := 0.0
var fade_panels: Array[MeshInstance3D] = []

func _ready() -> void:
	for module in get_children():
		if module.is_in_group("building_wall"):
			if upper:
				for panel in module.get_children():
					if panel is MeshInstance3D and panel.mesh.material is ShaderMaterial:
						panel.set_instance_shader_parameter("brick",true)
			if module.scene_file_path.ends_with("window.tscn"):
				windows.append(module)
				dress_window(module)
			if module.scene_file_path.ends_with("doorway.tscn"):
				detail(module,Vector3(0,2.46,.21),Vector3(1.86,.095,.62),"ede1cb")
				detail(module,Vector3(0,2.535,.21),Vector3(1.94,.058,.67),"45494b")
			if upstairs:
				for part in module.get_children():
					if part is MeshInstance3D:
						fade_panels.append(part)
		if module.is_in_group("building_roof"):
			dress_roof(module)
			for panel in module.get_children():
				if panel is MeshInstance3D:
					roof.append(panel)

var aperture: Node3D
var openings: Array[Node3D] = []
var window_strength := 0.0
var cover_hold := 0.0
var cover_parts: Array[MeshInstance3D] = []
var local_fade := 0.0
var room_fade := 0.0
var previous_room := Vector3.ZERO
var focus_position := Vector3.ZERO
var focus_started := false

func prepare_cover() -> void:
	for part in find_children("*","MeshInstance3D",true,false):
		if not part.get_parent().is_in_group("building_floor"):
			cover_parts.append(part)
	for part in deck:
		cover_parts.append(part)
	var top := global_position + Vector3.UP*(6.0 if upper else 3.0)
	for part in cover_parts:
		part.set_instance_shader_parameter("building_top",Vector4(top.x,top.y,top.z,1.0))
		var parent := part.get_parent()
		var bounds := part.global_transform * part.get_aabb()
		var grid := 0.0
		if parent.is_in_group("building_wall"):
			# Window trim, lintel and plaster belong to the same bay.
			var width: float = parent.get_child(0).mesh.get_aabb().size.x
			bounds = parent.global_transform*AABB(Vector3(-width*.5,0,-.08),Vector3(width,3,.16))
		elif parent.is_in_group("building_roof"):
			# Fascia, vents and ridge caps share the slope grid. The chimney
			# remains a single unit including the cap.
			if is_equal_approx(part.position.x,2.1):
				bounds = parent.global_transform*AABB(Vector3(1.715,3,-1.785),Vector3(.77,1.87,.77))
			else:
				grid = 1.0
		elif part in deck:
			grid = 2.0
		elif parent == door.visual:
			bounds = door.bounds()
		var c := bounds.get_center()
		part.set_instance_shader_parameter("bay_center",Vector4(c.x,c.y,c.z,grid))
		part.set_instance_shader_parameter("bay_half",bounds.size*.5)
		var source := part.get_active_material(0)
		if source is StandardMaterial3D:
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://building/cover.gdshader")
			mat.set_shader_parameter("tint",source.albedo_color)
			if part.material_override:
				part.set_meta("original_finish",source)
				part.material_override = mat
			else:
				part.set_surface_override_material(0,mat)

func local_cover(feet: Vector3, occupied: Node3D, delta: float) -> void:
	var nearby := global_position.distance_to(feet)<19.0
	var other := occupied != null and occupied != self
	var target := float(nearby and occupied != self and not peeking)
	if target == 0 and local_fade == 0:
		return
	if not focus_started or focus_position.distance_to(feet)>2.0:
		focus_position = feet
		local_fade = target
		focus_started = true
	focus_position = focus_position.lerp(feet,1.0-exp(-16.0*delta))
	local_fade = move_toward(local_fade,target,delta*(3.25 if target>local_fade else 2.45))
	if other:
		previous_room = occupied.global_position+Vector3.UP*1.35
	room_fade = move_toward(room_fade,float(other),delta*2.35)
	var actor := Vector4(focus_position.x,focus_position.y+.9,focus_position.z,smoothstep(0,1,local_fade))
	var room := Vector4(previous_room.x,previous_room.y,previous_room.z,smoothstep(0,1,room_fade))
	for part in cover_parts:
		if part.get_parent() == door.visual:
			var leaf: AABB = door.visual.global_transform*AABB(Vector3(-1.31,0,-.05),Vector3(1.31,2.31,.1))
			var c := leaf.get_center()
			part.set_instance_shader_parameter("bay_center",Vector4(c.x,c.y,c.z,0))
			part.set_instance_shader_parameter("bay_half",leaf.size*.5)
		part.set_instance_shader_parameter("focus_actor",actor)
		part.set_instance_shader_parameter("focus_room",room)

func sees_window(point: Vector3, facing: Vector2) -> bool:
	aperture = null
	openings.clear()
	window_strength = 0.0
	for window in windows:
		var local := window.to_local(point)
		if absf(local.y) > .85 or local.z < .04 or local.z > 3.2:
			continue
		var look := window.global_basis.inverse()*Vector3(facing.x,0,facing.y)
		var half := .8 if window.scene_file_path.contains("wide_window") else .7
		var score := -1.0
		for x in [-half+.06,0.0,half-.06]:
			score = maxf(score,look.dot(Vector3(x-local.x,0,-local.z).normalized()))
		var distance := Vector2(maxf(0,absf(local.x)-half),local.z).length()
		var observer := to_local(point)
		# A tangential look past a corner must not open the adjacent house.
		if absf(observer.x)>3.55 and observer.z>2.95:
			continue
		if absf(look.z)<.15 and (absf(observer.x)>3.55 or absf(local.x)>half+1.9):
			continue
		if score <= .18 or distance >= 3.2 or look.z > .12:
			continue
		openings.append(window)
		var strength := smoothstep(.18,.56,score)*(1.0-smoothstep(2.4,3.2,distance))
		if strength > window_strength:
			window_strength = strength
			aperture = window
	return aperture != null

func update_cover(world_point: Vector3, camera_axis: Vector3, facing: Vector2, delta: float) -> void:
	var p := to_local(world_point)
	var inside := absf(p.x)<3.6 and absf(p.z)<3.1
	var entrance: bool = door != null and door.opened and absf(p.x)<1.1 and p.z>=3 and p.z<4.7
	var window := aperture != null
	var view_ray := global_basis.inverse()*camera_axis*12.0
	peeking = entrance or window
	# Keep short gaps between windows from cycling the roof. Never hold sight rays.
	var goal_cover := 1.0 if inside or entrance else window_strength
	var passing := window and absf(facing.x) > .75 and p.x*facing.x < 0 and p.z > 2.95
	cover_hold = (.58 if passing else .22) if goal_cover>.8 else maxf(0.0,cover_hold-delta)
	if cover_hold>0.0:
		goal_cover = maxf(goal_cover,cutaway)
	var target := goal_cover
	if upper:
		var ascent := smoothstep(1.45,2.94,p.y)
		var goal := lerpf(1.0,ascent,goal_cover)
		floor_alpha = move_toward(floor_alpha,goal,delta*2.35)
		upper.visible = floor_alpha > .001
		for panel in upper.fade_panels:
			var trim := float(panel.get_meta("trim",0.0))
			panel.transparency = 1.0-floor_alpha*(1.0-trim)
		# Fade the guard only while it lies between the camera and the climber.
		var rail := AABB(Vector3(-2.1,2.95,-1.34),Vector3(4.5,1.15,.32))
		var behind_rail := false
		for h in [.05,.65,1.35]:
			var start: Vector3 = p+Vector3.UP*h
			if rail.intersects_segment(start,start+view_ray) != null:
				behind_rail = true
				break
		rail_fade = move_toward(rail_fade,float(behind_rail),delta*6.0)
		for panel in deck:
			panel.visible = floor_alpha > .001
			var opacity := floor_alpha*floor_alpha
			if panel.is_in_group("stair_guard"):
				opacity *= 1.0-.88*smoothstep(0,1,rail_fade)
			panel.transparency = 1.0-opacity
		for part in stairs.get_children():
			if part is MeshInstance3D:
				part.transparency = 0.0 if p.y>1.0 else smoothstep(.1,1.0,floor_alpha)
		target *= 1.0-smoothstep(2.45,3.0,p.y)
	if upstairs:
		target = maxf(target,get_parent().cutaway)
	if cutaway == target:
		return
	cutaway = move_toward(cutaway,target,delta*(2.5 if target>cutaway else 1.85))
	for panel in roof:
		panel.transparency = smoothstep(0,1,cutaway)
		panel.visible = cutaway < 1.0


func detail(parent: Node3D, at: Vector3, dimensions: Vector3, tint: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = dimensions
	var finish := StandardMaterial3D.new()
	finish.albedo_color = Color(tint)
	finish.roughness = .88
	shape.material = finish
	part.mesh = shape
	part.position = at
	parent.add_child(part)
	return part

func dress_window(module: Node3D) -> void:
	var half := .8 if module.scene_file_path.contains("wide_window") else .7
	# Replace the thin lintel with one continuous painted header.
	module.get_node("Panel11").free()
	for side in [-1,1]:
		var x: float = side*(half-.035)
		detail(module,Vector3(x,1.625,0),Vector3(.06,1.28,.135),"eadcc1")
		detail(module,Vector3(side*(half+.13),1.625,.069),Vector3(.24,1.29,.038),"354950" if not upper else "423636").set_meta("shutter",true)
		for y in [1.09,1.62,2.16]:
			detail(module,Vector3(side*(half+.13),y,.095),Vector3(.24,.04,.016),"546361").set_meta("shutter",true)
	detail(module,Vector3(0,2.217,0),Vector3(half*2+.07,.066,.16),"eadcc1")
	detail(module,Vector3(0,.923,0),Vector3(half*2+.13,.06,.21),"e0d1b7")

func dress_roof(module: Node3D) -> void:
	for panel in module.get_children():
		if panel.position.x == 0:
			panel.free()
	var gable := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(6.6,1.52,7.19)
	# Only the two triangular ends are exposed. A closed prism would draw
	# a second, light-coloured roof beneath the shingles during fading.
	var arrays := prism.get_mesh_arrays()
	var ends := PackedInt32Array()
	for index in arrays[Mesh.ARRAY_INDEX]:
		if absf(arrays[Mesh.ARRAY_NORMAL][index].z)>.99:
			ends.append(index)
	arrays[Mesh.ARRAY_INDEX] = ends
	var faces := ArrayMesh.new()
	faces.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	gable.mesh = faces
	gable.rotation.y = PI*.5
	gable.position.y = 3.74
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("cbbfa4" if upstairs else "8ca99a")
	faces.surface_set_material(0,paint)
	module.add_child(gable)
	var tiles := ShaderMaterial.new()
	tiles.shader = preload("res://building/shingles.gdshader")
	tiles.set_shader_parameter("tint",Color("475160" if upstairs else "925143"))
	for side in [-1,1]:
		var slope := detail(module,Vector3(0,3.78,side*1.72),Vector3(7.82,.09,3.82),"433837")
		slope.rotation.x = side*atan(.46)
		slope.material_override = tiles
		detail(module,Vector3(0,2.935,side*3.395),Vector3(7.78,.105,.09),"e7dac1")
		for x in [-3.85,3.85]:
			var rake := detail(module,Vector3(x,3.69,side*1.72),Vector3(.075,.105,3.79),"e7dac1")
			rake.rotation.x = slope.rotation.x
		detail(module,Vector3(side*3.604,3.6,0),Vector3(.05,.46,.64),"423c35")
		for j in 4:
			detail(module,Vector3(side*3.64,3.45+j*.1,0),Vector3(.05,.045,.58),"d6cab2")
	detail(module,Vector3(0,4.59,0),Vector3(7.86,.085,.16),"453938")








func _exit_tree() -> void:
	for part in cover_parts:
		if is_instance_valid(part):
			part.material_override = null
			part.set_surface_override_material(0,null)

