extends Node3D

var cutaway := 0.0
var roof: Array[MeshInstance3D] = []
var upper: Node3D
var upstairs := false
var peeking := false
var inside := false
var door: StaticBody3D
var deck: Array = []
var stairs: Node3D
var windows: Array[Node3D] = []
var floor_alpha := 1.0
var rail_fade := 0.0

# Move the corner joint onto the front wall so the side reaches the
# outer edge of the floor even with the front wall lowered.
func fit_corner(module: StaticBody3D, adjustment: float) -> void:
	module.position += module.basis.x * absf(adjustment)*.5
	for part in module.get_children():
		if part is MeshInstance3D and part.mesh is BoxMesh:
			part.mesh = part.mesh.duplicate()
			part.mesh.size.x += adjustment
		elif part is CollisionShape3D and part.shape is BoxShape3D:
			part.shape = part.shape.duplicate()
			part.shape.size.x += adjustment

var corner_returns: Dictionary = {}

func _ready() -> void:
	fit_corner($side_15_5,.1)
	fit_corner($corner_20,-.1)
	# Signed local end of each wall and the facade meeting it.
	corner_returns = {
		$side_15_5/Panel2: [$corner_20,1.0],
		$corner_23/Panel2: [$wing_17_2,1.0],
		$back_14_6/Panel2: [$wing_16_1,-1.0],
	}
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
				for piece in ["Panel3","Panel4","Panel5"]:
					module.get_node(piece).set_meta("opening_frame",true)
				detail(module,Vector3(0,2.46,.21),Vector3(1.86,.095,.62),"ede1cb")
				detail(module,Vector3(0,2.535,.21),Vector3(1.94,.058,.67),"45494b")
		if module.is_in_group("building_roof"):
			dress_roof(module)
			for panel in module.get_children():
				if panel is MeshInstance3D:
					roof.append(panel)

var aperture: Node3D
var openings: Array[Node3D] = []
var cover_parts: Array[MeshInstance3D] = []
class CoverSection:
	var bounds: AABB
	var parts: Array[MeshInstance3D] = []
	var progress := 0.0
	var hold := 0.0

var sections_moving := false
var sections: Dictionary = {}

func prepare_cover() -> void:
	for part in find_children("*","MeshInstance3D",true,false):
		# The moving door handles its own visibility independently of the wall.
		if part.get_parent() != door.visual and not part.get_parent().is_in_group("building_floor"):
			cover_parts.append(part)
	for part in deck:
		cover_parts.append(part)
	for part in cover_parts:
		var parent := part.get_parent()
		var bounds := part.global_transform * part.get_aabb()
		# The deck and guard live outside the upper node in the scene tree.
		# Give them the same outdoor fade as its walls, trim and roof.
		if upper and (part in deck or upper.is_ancestor_of(part)):
			parent = upper
		if not sections.has(parent):
			var section := CoverSection.new()
			section.bounds = bounds
			sections[parent] = section
		var group: CoverSection = sections[parent]
		group.bounds = group.bounds.merge(bounds)
		group.parts.append(part)
		var source := part.get_active_material(0)
		if source is StandardMaterial3D:
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://building/cover.gdshader")
			mat.set_shader_parameter("tint",source.albedo_color)
			# Draw translucent frames after the large deck meshes. Depth testing
			# still hides bars behind solid objects closer to the camera.
			if part.has_meta("opening_frame"):
				mat.render_priority = 1
			if part.get_parent().is_in_group("building_wall") and part.position.y < .15:
				# The shallow cut edge produces jagged self-shadows at grazing angles.
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mat.set_shader_parameter("wall_base",true)
				mat.set_shader_parameter("upper_base",parent == upper)
			if part.material_override:
				part.set_meta("original_finish",source)
				part.material_override = mat
			else:
				part.set_surface_override_material(0,mat)

func update_sections(feet: Vector3, occupied: Node3D, axis: Vector3, view: Vector2, outside: bool, delta: float) -> void:
	var origin := feet + Vector3.UP*.9
	var stride := Vector3(view.x,0,view.y)/8.0
	var ray := axis*30.0
	sections_moving = false
	for parent in sections:
		var section: CoverSection = sections[parent]
		var hide := false
		if outside:
			var bounds := section.bounds
			# Removing a supporting wall must also clear the floor above it.
			if parent == upper and not occupied:
				bounds = bounds.expand(global_position)
			# Indoors only clear geometry directly between the body and camera.
			# Projecting the whole room or gaze would cut through adjacent houses.
			var margin := Vector3(.38,.82,.38) if occupied else Vector3.ONE*1.35
			var expanded := AABB(bounds.position-margin,bounds.size+margin*2.0)
			for i in (1 if view.is_zero_approx() else 9):
				var start := origin + stride*i
				if expanded.intersects_segment(start,start+ray) != null:
					hide = true
					break
		# Delay restoration at corners so short changes of direction don't flicker.
		section.hold = .12 if hide else maxf(0.0,section.hold-delta)
		var previous := section.progress
		section.progress = move_toward(previous,float(section.hold>0.0),delta/(.22 if hide else .38))
		sections_moving = sections_moving or section.progress > 0.0
		if previous != section.progress:
			var opacity := 1.0-smoothstep(0,1,section.progress)
			for part in section.parts:
				part.set_instance_shader_parameter("section_alpha",opacity)

func local_cover(feet: Vector3, occupied: Node3D, camera_axis: Vector3, view: Vector2, delta: float) -> void:
	var nearby := global_position.distance_to(feet)<32.0
	# A ray starting outside the near facade and travelling away cannot hit the house.
	var p := to_local(feet)
	var axis := global_basis.inverse()*camera_axis
	var in_front := (absf(p.x)>=3.6 and p.x*axis.x>0) or (absf(p.z)>=3.1 and p.z*axis.z>0)
	# From behind a row, the gaze can extend past the next house even
	# when the player is still beyond its side wall.
	var end := p + global_basis.inverse()*Vector3(view.x,0,view.y)
	var behind_row := p.z*signf(axis.z) < -3.1 and end.z*signf(axis.z) < -3.1
	var outside := nearby and occupied != self and not peeking and (not in_front or behind_row)
	if outside or sections_moving:
		update_sections(feet,occupied,camera_axis,view,outside,delta)

func sees_window(point: Vector3, facing: Vector2) -> bool:
	# Separate entry and exit distances prevent flicker near the threshold.
	var previous := aperture
	aperture = null
	openings.clear()
	for window in windows:
		var local := window.to_local(point)
		if absf(local.y) > .85 or local.z < .04 or local.z > 2.8:
			continue
		var look := window.global_basis.inverse()*Vector3(facing.x,0,facing.y)
		var half := .8 if window.scene_file_path.contains("wide_window") else .7
		# Intersect the forward gaze with the clear opening in window space.
		if look.z >= -.15:
			continue
		var distance := -local.z/look.z
		if distance >= (2.8 if previous == window else 2.6) or absf(local.x+look.x*distance) > half-.06:
			continue
		openings.append(window)
		aperture = window
	return aperture != null

func update_cover(world_point: Vector3, camera_axis: Vector3, delta: float) -> void:
	for panel in corner_returns:
		var joint: Array = corner_returns[panel]
		var neighbor: Node = joint[0]
		var lowered := float(neighbor.get_meta("progress",0.0))
		if sections.has(neighbor):
			lowered = maxf(lowered,sections[neighbor].progress)
		panel.set_instance_shader_parameter("clad_end",joint[1] if lowered < .5 else 0.0)
	var p := to_local(world_point)
	inside = absf(p.x)<3.6 and absf(p.z)<3.1
	var view_ray := global_basis.inverse()*camera_axis*12.0
	peeking = aperture != null and not inside
	var goal_cover := float(inside or peeking)
	var target := goal_cover
	if upper:
		var ascent := smoothstep(1.45,2.94,p.y)
		var goal := lerpf(1.0,ascent,goal_cover)
		var previous_alpha := floor_alpha
		floor_alpha = move_toward(floor_alpha,goal,delta*2.35)
		upper.visible = floor_alpha > .001
		if previous_alpha != floor_alpha:
			# Use the same shader opacity for the deck, walls and roof. Instance
			# transparency changes depth sorting for these custom materials.
			var opacity := smoothstep(0,1,floor_alpha)
			for panel in sections[upper].parts:
				panel.set_instance_shader_parameter("level_alpha",opacity)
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
			if panel.is_in_group("stair_guard"):
				panel.set_instance_shader_parameter("interior_alpha",1.0-.88*smoothstep(0,1,rail_fade))
		for part in stairs.get_children():
			if part is MeshInstance3D:
				part.transparency = 0.0 if p.y>1.0 else smoothstep(.1,1.0,floor_alpha)
				part.visible = part.transparency < .999
		target *= 1.0-smoothstep(2.45,3.0,p.y)
	if cutaway == target:
		return
	cutaway = move_toward(cutaway,target,delta*(2.5 if target>cutaway else 1.85))
	for panel in roof:
		panel.set_instance_shader_parameter("interior_alpha",1.0-smoothstep(0,1,cutaway))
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
	# Replace the stock jambs and header before adding the wider frame.
	for bar in ["Panel6","Panel8","Panel10"]:
		module.get_node(bar).set_meta("opening_frame",true)
	for old_frame in ["Panel7", "Panel9", "Panel11"]:
		module.get_node(old_frame).free()
	for side in [-1,1]:
		var x: float = side*(half-.035)
		detail(module,Vector3(x,1.625,0),Vector3(.06,1.28,.135),"eadcc1").set_meta("opening_frame",true)
		detail(module,Vector3(side*(half+.13),1.625,.069),Vector3(.24,1.29,.038),"354950" if not upper else "423636").set_meta("shutter",true)
		for y in [1.09,1.62,2.16]:
			detail(module,Vector3(side*(half+.13),y,.095),Vector3(.24,.04,.016),"546361").set_meta("shutter",true)
	detail(module,Vector3(0,2.217,0),Vector3(half*2+.07,.066,.16),"eadcc1").set_meta("opening_frame",true)
	detail(module,Vector3(0,.923,0),Vector3(half*2+.13,.06,.21),"e0d1b7").set_meta("opening_frame",true)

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

