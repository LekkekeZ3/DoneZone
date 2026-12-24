extends Camera3D

@onready var player: CharacterBody3D = $"../Player"
var focus := Vector3.ZERO
var target_size := 19.0

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_size = maxf(6.0, target_size / 1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_size = minf(32.0, target_size * 1.15)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		focus -= ground_offset(event.relative) * size / get_viewport().get_visible_rect().size.y
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_R:
		if player.body_health.inv.active_slot or player.health == 0: return
		focus = Vector3.ZERO
		target_size = 19.0

# Compensate for foreshortening so dragging follows the mouse on the ground.
func ground_offset(delta_screen: Vector2) -> Vector3:
	var right := basis.x
	var down := right.cross(Vector3.UP)
	return right * delta_screen.x + down * delta_screen.y / basis.z.y

func _process(delta: float) -> void:
	size = lerpf(size, target_size, 1.0 - exp(-14.0 * delta))
	focus = focus.limit_length(size * 0.45)
	position = player.global_position + Vector3.UP * (player.visual_y - player.global_position.y + 0.9) + focus + basis.z * 60.0


	update_sight(delta)
	update_obstacles(delta)

# Static compound props fade together, including trim without collision shapes.
class Obstacle:
	var parts: Array
	var bounds: AABB
	var wall := false
	var prop := false
	var crate := false
	var materials: Array[ShaderMaterial] = []
	var fade := 0.0
	var hold := 0.0
	var stairs: Node3D

var obstacles: Array[Obstacle] = []
@export_range(0.05,0.8) var hidden_opacity := .085
@export_range(1.5,4.0,.1) var reveal_radius := 2.6
const LOCAL_FADE = preload("res://local_fade.gdshader")

var wall_boxes: Array[AABB] = []
var houses: Array[Node] = []
var modules: Array[StaticBody3D] = []

func register_module(module: StaticBody3D) -> void:
	modules.append(module)
	var previous := AABB()
	for part in module.get_children():
		if part is CollisionShape3D:
			var size: Vector3 = part.shape.size
			var box: AABB = part.global_transform * AABB(-size*.5,size)
			if previous.has_volume() and absf(previous.end.y-box.position.y)<.001:
				previous = previous.merge(box)
				wall_boxes[-1] = previous
				blockers[-1] = previous
			else:
				previous = box
				wall_boxes.append(box)
				blockers.append(box)

var partition_bounds: Dictionary = {}

func is_partition(module: StaticBody3D) -> bool:
	return module.get_parent().is_in_group("building") and module.position.dot(module.basis.z) <= 2.85

func finish_wall_joints() -> void:
	var joints := {}
	for module in modules:
		var half: float = module.get_child(0).mesh.size.x*.5
		for side in [-1,1]:
			var key := Vector3i((module.to_global(Vector3(side*half,0,0))*100).round())
			if joints.has(key):
				var other: Array = joints[key]
				module.set_meta("left" if side<0 else "right",other[0])
				other[0].set_meta("left" if other[1]<0 else "right",module)
			joints[key] = [module,side]
	# Adjacent pieces of one partition fade together, stopping at door gaps.
	for module in modules:
		if not is_partition(module):
			continue
		var bounds := AABB()
		for side in ["left","right"]:
			var piece := module
			while piece:
				var width: float = piece.get_child(0).mesh.size.x
				var box := piece.global_transform * AABB(Vector3(-width*.5,.24,-.05),Vector3(width,2.76,.1))
				bounds = bounds.merge(box) if bounds.has_volume() else box
				piece = piece.get_meta(side,null) if piece.has_meta(side) else null
				if piece and (not is_partition(piece) or not piece.global_basis.z.is_equal_approx(module.global_basis.z)):
					break
		partition_bounds[module] = bounds
	# Transparent boxes otherwise show both end caps at every shared edge.
	for module in modules:
		for panel in module.get_children():
			if not panel is MeshInstance3D or not panel.mesh is BoxMesh:
				continue
			# Keep the solid plinth and its end caps at door openings.
			if module.get_parent().is_in_group("building") and panel.position.y < .15:
				continue
			var mesh: BoxMesh = panel.mesh
			if mesh.size.x < .5 or mesh.size.y < .15:
				continue
			var finish := ShaderMaterial.new()
			finish.shader = preload("res://building/fade_bay.gdshader")
			if mesh.material is ShaderMaterial:
				for key in ["exterior","interior","outside_sign"]:
					finish.set_shader_parameter(key,mesh.material.get_shader_parameter(key))
			else:
				finish.set_shader_parameter("interior",mesh.material.albedo_color)
				finish.set_shader_parameter("exterior",mesh.material.albedo_color)
				finish.set_shader_parameter("outside_sign",-1.0)
			panel.set_meta("finish",finish)
			# House walls can disappear independently, exposing any adjoining end.
			if module.get_parent().is_in_group("building"):
				continue
			var hidden := []
			for side in [-1,1]:
				var probe := Vector3(side*(mesh.size.x*.5+.003),0,0)
				var covered := true
				for h in [-.49,0,.49]:
					var sample: Vector3 = panel.to_global(probe+Vector3.UP*mesh.size.y*h)
					var solid := false
					for bounds in wall_boxes:
						if bounds.has_point(sample):
							solid = true
							break
					if not solid:
						covered = false
						break
				if covered:
					hidden.append(side)
			if hidden.is_empty():
				continue
			var arrays := mesh.surface_get_arrays(0)
			var indices := PackedInt32Array()
			for index in arrays[Mesh.ARRAY_INDEX]:
				if not hidden.has(roundi(arrays[Mesh.ARRAY_NORMAL][index].x)):
					indices.append(index)
			arrays[Mesh.ARRAY_INDEX] = indices
			var shell := ArrayMesh.new()
			shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			shell.surface_set_material(0,mesh.material)
			panel.mesh = shell

func update_modules(center: Vector3, delta: float) -> void:
	for module in modules:
		var normal := module.global_basis.z.abs()
		var offset := module.global_position-center
		var across := offset.dot(normal)
		var parent := module.get_parent()
		var indoors := parent.is_in_group("building")
		var amount: float = parent.cutaway if indoors else 1.0-smoothstep(3,5,across)
		# Each bay opens independently along the view ray or in the gaze cone.
		var projected := absf(offset.dot(global_basis.x))
		var forward := Vector2(offset.x,offset.z).normalized().dot(display_direction)
		var in_front := smoothstep(.16,.47,forward)*(1.0-smoothstep(9.0,11.0,offset.length()))
		var reveal := maxf(1.0-smoothstep(1.65,3.35,projected),in_front)
		var looking_in := false
		var target := amount*reveal*smoothstep(-.12,.28,across)
		var partition := partition_bounds.has(module)
		if indoors and not parent.inside and not parent.peeking:
			# Let existing fades settle without opening other bays on a turn.
			target = 0.0
		elif partition and parent.inside:
			# Cast from the body toward the camera. A wall behind the player
			# stays upright even at contact distance or when facing it.
			var bounds: AABB = partition_bounds[module]
			var padding := Vector3(.39,.9,.39)
			var expanded := AABB(bounds.position-padding,bounds.size+padding*2.0)
			var ahead := (bounds.get_center()-center).dot(normal)*global_basis.z.dot(normal)>0.0
			var covered := ahead and expanded.intersects_segment(center,center+global_basis.z*12.0) != null
			var hold := .1 if covered else maxf(0.0,float(module.get_meta("hold",0.0))-delta)
			module.set_meta("hold",hold)
			target = float(hold>0.0)
		elif indoors and parent.inside:
			target = amount if module.global_basis.z.dot(global_basis.z)>0.0 else 0.0
		elif indoors:
			# Only lower walls between the camera and a visible subject.
			var body := 1.0-smoothstep(.72,1.55,projected)
			body *= smoothstep(-.12,.28,across)*(1.0-smoothstep(3.2,4.7,across))
			var room_view := 0.0
			if active_window and parent==active_window.get_parent():
				room_view = ray_cover(module,normal)
				looking_in = room_view > .01
			else:
				room_view = 1.0-smoothstep(.9,2.1,projected)
				looking_in = true
			target = amount*maxf(body,room_view)
		var previous := float(module.get_meta("progress",0.0))
		var speed := 2.5 if target>previous else 1.95
		if partition:
			speed = 4.5 if target>previous else 2.8
		var progress := move_toward(previous,target,delta*speed)
		module.set_meta("progress",progress)
		module.set_meta("peek",looking_in)
	for module in modules:
		var parent := module.get_parent()
		var indoors := parent.is_in_group("building")
		var looking_in: bool = module.get_meta("peek")
		var progress: float = module.get_meta("progress")
		var blend := smoothstep(0,1,progress)
		var doorway := indoors and module.scene_file_path.ends_with("doorway.tscn")
		if doorway and parent.door:
			var outside: float = parent.sections[module].progress
			parent.door.wall_fade = maxf(blend,smoothstep(0,1,outside))
		var edges := Vector2(blend,blend)
		# A residential wall and all its trim share a single opacity.
		for i in (0 if indoors else 2):
			var neighbor: Node = module.get_meta("left" if i==0 else "right",module)
			edges[i] = .5*(blend+smoothstep(0,1,neighbor.get_meta("progress")))
		if edges == Vector2.ZERO and module.get_meta("last_fade",-1.0) == blend and module.get_meta("edges",Vector2.ZERO)==edges and module.get_meta("looking_in",false)==looking_in:
			continue
		module.set_meta("edges",edges)
		module.set_meta("looking_in",looking_in)
		module.set_meta("last_fade",blend)
		var frame_opacity := 0.0
		if indoors and parent.inside and (doorway or module.scene_file_path.ends_with("window.tscn")):
			# Soften the frame where it overlaps the player's silhouette.
			var frame_center := module.global_position + Vector3.UP*(1.175 if doorway else 1.58)
			var offset := global_basis.inverse()*(frame_center-center)
			var clearance := maxf(absf(offset.x)-.75,absf(offset.y)-1.15)
			frame_opacity = lerpf(.32 if doorway else .22,.68 if doorway else .56,smoothstep(0,.55,clearance))
		for part in module.get_children():
			if part is MeshInstance3D:
				var opacity := .095
				if part.position.y < .21:
					opacity = .46
				elif module.scene_file_path.ends_with("window.tscn") and part.position.y>=.94 and part.position.y<=2.25:
					opacity = .35 if looking_in else .68
				if part.has_meta("shutter"):
					opacity = .10
				if indoors:
					opacity = .10 if looking_in else 0.0
					if part.has_meta("opening_frame"):
						opacity = maxf(opacity,frame_opacity)
						part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if blend > .5 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					part.set_instance_shader_parameter("interior_alpha",1.0-blend*(1.0-opacity))
				var fade := 0.0 if indoors else blend*(1.0-opacity)
				if part.has_meta("finish"):
					var finish: ShaderMaterial = part.get_meta("finish")
					if edges != Vector2.ZERO:
						if not part.material_override:
							for key in ["low","high","count","explored"]:
								finish.set_shader_parameter(key,sight.get_shader_parameter(key))
						for key in ["eye","feet","facing","peripheral","range_limit","aperture","outward","room","other_window","other_normal"]:
							finish.set_shader_parameter(key,sight.get_shader_parameter(key))
					part.material_override = finish if edges != Vector2.ZERO else null
					part.set_instance_shader_parameter("edge_alpha",Vector2.ONE if indoors else Vector2.ONE-edges*(1.0-opacity))
					fade = 0.0
				if not indoors:
					part.transparency = fade


func register_obstacle(parts: Array, blocks_sight: bool, wall := false, key := "") -> void:
	if parts.is_empty():
		return
	var item := Obstacle.new()
	item.parts = parts
	item.wall = wall
	item.crate = key.begins_with("crate_")
	item.prop = item.crate or key.begins_with("pine_")
	if parts[0].get_parent().is_in_group("stairs"):
		item.stairs = parts[0].get_parent()
	for part: MeshInstance3D in parts:
		var box := part.global_transform * part.get_aabb()
		item.bounds = box if item.materials.is_empty() else item.bounds.merge(box)
		var source := part.mesh.surface_get_material(0) as StandardMaterial3D
		var material := ShaderMaterial.new()
		material.shader = LOCAL_FADE
		material.set_shader_parameter("stairs",item.stairs != null)
		material.set_shader_parameter("prop",item.prop)
		material.set_shader_parameter("base_color",source.albedo_color)
		material.set_shader_parameter("roughness",source.roughness)
		item.materials.append(material)
	obstacles.append(item)
	if item.prop:
		for mat in item.materials:
			mat.set_shader_parameter("prop_center",item.bounds.get_center())
			mat.set_shader_parameter("prop_half",item.bounds.size*.5)
	if blocks_sight:
		if wall:
			var start := blockers.size()
			# Keep the posts separate so the gaps alongside the wall stay visible.
			var slab: AABB = parts[0].global_transform * parts[0].get_aabb()
			var normal := Vector2.RIGHT if slab.size.x < slab.size.z else Vector2.DOWN
			for part: MeshInstance3D in parts:
				var box := part.global_transform * part.get_aabb()
				if box.size.x == slab.size.x and box.size.z == slab.size.z:
					slab = slab.merge(box)
				else:
					blockers.append(box)
			for mat in item.materials:
				mat.set_shader_parameter("wall_normal",normal)
				mat.set_shader_parameter("wall_center",slab.get_center())
			blockers.append(slab)
			wall_boxes.append_array(blockers.slice(start))
		else:
			blockers.append(item.bounds)
		sync_blockers()

func sync_blockers() -> void:
	if blockers.size()>160:
		push_warning("Sight shader supports up to 160 static blockers.")
		return
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	for bounds in blockers:
		lower.append(bounds.position)
		upper.append(bounds.end)
	sight.set_shader_parameter("low",lower)
	sight.set_shader_parameter("high",upper)
	sight.set_shader_parameter("count",blockers.size())
	for module in modules:
		for panel in module.get_children():
			if panel.has_meta("finish") and panel.material_override:
				for key in ["low","high","count"]:
					panel.material_override.set_shader_parameter(key,sight.get_shader_parameter(key))
	for param in ["low","high","count"]:
		stamp.set_shader_parameter(param,sight.get_shader_parameter(param))

	for item in obstacles:
		if item.fade > 0:
			for mat in item.materials:
				for param in ["low","high","count"]:
					mat.set_shader_parameter(param,sight.get_shader_parameter(param))

func update_obstacles(delta: float) -> void:
	var center: Vector3 = player.model.global_position + Vector3.UP*.9
	var ray := global_basis.z*60.0
	update_modules(center,delta)
	for item in obstacles:
		# Include nearby cover even when the player has just cleared its edge.
		var margin := 13.0 if item.wall or item.prop else reveal_radius
		var near_view := item.bounds.grow(margin).intersects_segment(center,center+ray) != null
		if item.crate:
			var relative := item.bounds.get_center()-center
			near_view = near_view and relative.dot(global_basis.z) > .05 and (relative.length()>2.0 or absf(relative.dot(global_basis.x))<.87)
		if near_view and item.bounds.end.y > center.y-.89 and (not item.stairs or item.stairs != player.flight):
			item.hold = .1
		else:
			item.hold = maxf(0,item.hold-delta)
		var hidden := item.hold>0
		if not hidden and item.fade == 0:
			continue
		item.fade = move_toward(item.fade,float(hidden),delta/(.18 if hidden else .34))
		for i in item.parts.size():
			var part: MeshInstance3D = item.parts[i]
			if item.fade == 0:
				part.material_override = null
				continue
			var mat := item.materials[i]
			mat.set_shader_parameter("center",center)
			mat.set_shader_parameter("radius",reveal_radius)
			mat.set_shader_parameter("opacity",.015 if item.stairs else hidden_opacity)
			mat.set_shader_parameter("fade",smoothstep(0,1,item.fade))
			if part.material_override != mat:
				for param in ["low","high","count","explored"]:
					mat.set_shader_parameter(param,sight.get_shader_parameter(param))
				part.material_override = mat
			for param in ["eye","feet","facing","peripheral","range_limit","aperture","outward","room","other_window","other_normal"]:
				mat.set_shader_parameter(param,sight.get_shader_parameter(param))



@export_range(90,360,1) var view_angle := 155.0
@export_range(8,50,1) var sight_distance := 23.0
var sight := ShaderMaterial.new()
var blockers: Array[AABB] = []
var memory := SubViewport.new()
var stamp := ShaderMaterial.new()
@export var memory_path := "user://range_explored_v1.png"
var display_direction := Vector2.ZERO
var save_elapsed := 0.0
var memory_ready := false

func save_memory() -> void:
	if not memory_ready or DisplayServer.get_name() == "headless":
		return
	var image := memory.get_texture().get_image()
	if image == null or image.is_empty():
		return
	var temp := memory_path + ".tmp"
	if image.save_png(temp) != OK or DirAccess.rename_absolute(temp,memory_path) != OK:
		push_warning("Could not save exploration map: " + memory_path)

func restore_memory() -> void:
	var seed := TextureRect.new()
	if FileAccess.file_exists(memory_path):
		var image := Image.load_from_file(memory_path)
		if image != null and image.get_size() == memory.size:
			seed.texture = ImageTexture.create_from_image(image)
	memory.add_child(seed)
	# Stamp the saved map once, then accumulate only newly observed terrain.
	await RenderingServer.frame_post_draw
	seed.queue_free()
	memory_ready = true

func _ready() -> void:
	# Accumulate visible terrain in world coordinates, independent of camera zoom.
	memory.size = Vector2i(1024,1024)
	memory.disable_3d = true
	memory.transparent_bg = true
	memory.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	memory.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(memory)
	memory.tree_exiting.connect(save_memory)
	restore_memory()
	var map := ColorRect.new()
	map.size = memory.size
	stamp.shader = preload("res://explored.gdshader")
	map.material = stamp
	memory.add_child(map)
	var screen := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2,2)
	screen.mesh = quad
	screen.position.z = -1
	screen.extra_cull_margin = 64
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sight.shader = preload("res://sight.gdshader")
	sight.set_shader_parameter("explored",memory.get_texture())
	sight.render_priority = -120
	screen.material_override = sight
	add_child(screen)

# Trace along the street below the window sills. A solid wall ends the
# outdoor view even if the camera can see over its roof.
func outdoor_view(feet: Vector3) -> Vector2:
	var start := feet + Vector3.UP*.55
	var direction := Vector3(display_direction.x,0,display_direction.y)
	var reach := minf(13.0,sight_distance)
	for bounds in wall_boxes:
		var hit = bounds.intersects_segment(start,start+direction*reach)
		if hit != null:
			reach = minf(reach,start.distance_to(hit))
	return display_direction*reach

func update_sight(delta: float) -> void:
	save_elapsed += delta
	if save_elapsed >= 15.0:
		save_elapsed = 0.0
		save_memory()
	var rig: Skeleton3D = player.model
	var direction := -rig.global_basis.z.rotated(Vector3.UP,player.gaze*.8)
	var head := rig.to_global(rig.get_bone_global_pose(rig.find_bone("Head"))*Vector3.UP*.1)
	if player.down_time < 0:
		head.y = rig.global_position.y+1.62
	var eye := Vector3(rig.global_position.x,head.y,rig.global_position.z)+direction*.16
	sight.set_shader_parameter("eye",eye)
	sight.set_shader_parameter("feet",rig.global_position)
	var actual := Vector2(direction.x,direction.z).normalized()
	if display_direction == Vector2.ZERO:
		display_direction = actual
	# Limit visual sweep on abrupt reversals without delaying gameplay visibility.
	var turn := display_direction.angle_to(actual)*(1.0-exp(-12.0*delta))
	display_direction = display_direction.rotated(clampf(turn,-9.0*delta,9.0*delta))
	var feet := Vector3(player.global_position.x,player.visual_y,player.global_position.z)
	active_window = null
	for house in houses:
		if house.sees_window(feet,actual) and not active_window:
			active_window = house.aperture
	gather_room_view(eye,direction)
	var occupied: Node3D
	for house in houses:
		if house.upstairs:
			continue
		var p: Vector3 = house.to_local(feet)
		if absf(p.x)<3.6 and absf(p.z)<3.1:
			occupied = house
			break
	if not occupied and active_window:
		occupied = active_window.get_parent_node_3d()
	var view := Vector2.ZERO if occupied else outdoor_view(feet)
	for house in houses:
		house.update_cover(feet,global_basis.z,delta)
		if not house.upstairs:
			house.local_cover(feet,occupied,global_basis.z,view,delta)
	var opening := Vector4.ZERO
	var other := Vector4.ZERO
	if active_window:
		for win in active_window.get_parent().openings:
			if win != active_window:
				var at: Vector3 = win.global_position
				var axis: Vector3 = win.global_basis.z
				other = Vector4(at.x,at.y,at.z,.73 if win.scene_file_path.contains("wide_window") else .63)
				sight.set_shader_parameter("other_normal",Vector2(axis.x,axis.z))
				break
	sight.set_shader_parameter("other_window",other)
	if active_window:
		var pos := active_window.global_position
		var normal := active_window.global_basis.z
		opening = Vector4(pos.x,pos.y,pos.z,.73 if active_window.scene_file_path.contains("wide_window") else .63)
		sight.set_shader_parameter("outward",Vector2(normal.x,normal.z))
		sight.set_shader_parameter("room",active_window.get_parent().global_position)
	sight.set_shader_parameter("aperture",opening)
	# Memory preserves the building, but a solid wall conceals its contents.
	for item in obstacles:
		if not item.crate:
			continue
		var exposed := clear_wall_path(eye,item.bounds.get_center()) or clear_wall_path(eye,item.bounds.get_center()+Vector3.UP*item.bounds.size.y*.42)
		
		for part in item.parts:
			part.visible = exposed
	sight.set_shader_parameter("facing",display_direction)
	sight.set_shader_parameter("peripheral",cos(deg_to_rad(view_angle*.5)))
	sight.set_shader_parameter("range_limit",sight_distance)
	for param in ["eye","feet","facing","peripheral","range_limit","aperture","outward","room","other_window","other_normal"]:
		stamp.set_shader_parameter(param,sight.get_shader_parameter(param))
	stamp.set_shader_parameter("facing",actual)
	# Hide gameplay targets entirely, including their silhouettes and shadows.
	for target: Node3D in get_tree().get_nodes_in_group("sight_targets"):
		var point := target.global_position
		if target is MeshInstance3D:
			point = target.to_global(target.get_aabb().get_center())
			var high := target.to_global(target.get_aabb().get_center()+Vector3.UP*target.get_aabb().size.y*.4)
			target.visible = can_see(point,eye,direction) or can_see(high,eye,direction)
			continue
		target.visible = can_see(point,eye,direction)

func can_see(point: Vector3, eye: Vector3, direction: Vector3) -> bool:
	if not through_window(eye,point):
		return false
	var horizontal := point-eye
	horizontal.y = 0.0
	if horizontal.length() > sight_distance:
		return false
	if horizontal.length() > 1.9 and horizontal.normalized().dot(direction) < cos(deg_to_rad(view_angle*.5)):
		return false
	for box in blockers:
		if box.intersects_segment(eye,point) != null:
			return false
	return true

func clear_wall_path(a: Vector3,b: Vector3) -> bool:
	if not through_window(a,b):
		return false
	for wall in wall_boxes:
		if wall.intersects_segment(a,b) != null:
			return false
	return true



var active_window: Node3D
var room_points := PackedVector3Array()

func gather_room_view(eye: Vector3, direction: Vector3) -> void:
	room_points.clear()
	if not active_window:
		return
	for win in active_window.get_parent().openings:
		sample_window(win,eye,direction)

func sample_window(win: Node3D,eye: Vector3,direction: Vector3) -> void:
	var house := win.get_parent_node_3d()
	var local := win.to_local(eye)
	var width := .68 if win.scene_file_path.contains("wide_window") else .58
	for i in range(-3,4):
		var ray := Vector3(width*i/3.0-local.x,0,-local.z).normalized()
		for distance in [.5,1.4,2.5,3.8,5.2,6.5]:
			var point := win.to_global(Vector3(width*i/3.0,1.4,0)+ray*distance)
			var pos := house.to_local(point)
			if absf(pos.x)>3.5 or absf(pos.z)>2.9:
				break
			if can_see(point,eye,direction):
				room_points.append(point)
				var low := point-Vector3.UP*1.25
				if can_see(low,eye,direction):
					room_points.append(low)

func ray_cover(module: StaticBody3D, normal: Vector3) -> float:
	var half: float = module.get_child(0).mesh.get_aabb().size.x*.5
	var closest := 2.0
	for point in room_points:
		var t := (module.global_position-point).dot(normal)/global_basis.z.dot(normal)
		if t < 0:
			continue
		var hit := module.to_local(point+global_basis.z*t)
		if hit.y>=0 and hit.y<3.12:
			closest = minf(closest,absf(hit.x)-half)
	return 1.0-smoothstep(.0,.85,closest)

func through_window(eye: Vector3, point: Vector3) -> bool:
	if not active_window:
		return true
	var local: Vector3 = active_window.get_parent().to_local(point)
	if absf(local.x)>3.54 or absf(local.z)>2.95 or local.y<0 or local.y>3:
		return true
	for win: Node3D in active_window.get_parent().openings:
		var a := win.to_local(eye)
		var b := win.to_local(point)
		if b.z>=0 or a.z<=0:
			continue
		var hit := a.lerp(b,a.z/(a.z-b.z))
		var half := .73 if win.scene_file_path.contains("wide_window") else .63
		if absf(hit.x)<half and hit.y>1.0 and hit.y<2.17:
			return true
	return false
