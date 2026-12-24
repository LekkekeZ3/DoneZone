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

func crate(x: float, y: float, z: float) -> StaticBody3D:
	obstacle = "crate_%s" % get_child_count()
	block(x, y, z, 1.4, 1.3, 1.4, "c78d50")
	# The first hit on the crate itself is a valid line of sight.
	var body := get_child(-1) as StaticBody3D
	body.add_to_group("loot_crates")
	for offset in [-0.48, 0.48]:
		block(x + offset, y, z, 0.1, 1.32, 1.44, "674c37", false)
		block(x, y + 0.65 + offset, z, 1.42, 0.11, 1.42, "976139", false)

	return body

func _ready() -> void:
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cedfff")
	env.ambient_light_energy = 0.54
	get_viewport().world_3d.environment = env
	load_profile()
	if RAIDS.has(scene_file_path):
		location_name = RAIDS[scene_file_path].title
		reward = RAIDS[scene_file_path].reward
	build_map()
	for key in obstacles:
		var solid_view := str(key).ends_with("_wall") or str(key).begins_with("container_") or str(key).begins_with("crate_")
		$Camera3D.register_obstacle(obstacles[key],solid_view,str(key).ends_with("_wall"),str(key))

	setup_travel()

func build_map() -> void:
	pass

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



const SAVE := "user://shelter_v1.dat"
const RAIDS := {
	"res://range.tscn": {"title":"Полигон", "reward":2, "image":preload("res://range_preview.png")},
	"res://forest.tscn": {"title":"Лесная застава", "reward":3, "image":preload("res://forest_preview.png")}
}
const HOME := "res://shelter.tscn"
var location_name := "Убежище"
var exit_point := Vector3.ZERO
var reward := 0
var home := false
var profile := {"materials": 3, "layout": {}, "storage": {}, "drops": []}
@onready var player = $Player
@onready var panel = $Player/HUD/BodyHealth
@onready var inv = panel.inv
@onready var status_label := Label.new()
@onready var prompt := Label.new()
@onready var beacon := Label.new()
var changing := false
var save_failed := false

func load_profile() -> void:
	if not FileAccess.file_exists(SAVE):
		return
	var file := FileAccess.open(SAVE, FileAccess.READ)
	if not file: return
	var data = file.get_var(false)
	if data is Dictionary and data.has("gear"):
		profile = data
		inv.gear = data.gear
		inv.items.assign(data.items)
		inv.equipment_changed.emit()

func save_profile() -> bool:
	profile.gear = inv.gear
	profile.items = inv.items
	var file := FileAccess.open(SAVE + ".tmp", FileAccess.WRITE)
	if file:
		file.store_var(profile, false)
		file.flush()
		var ok := file.get_error() == OK
		file.close()
		if ok and DirAccess.rename_absolute(SAVE + ".tmp", SAVE) == OK:
			save_failed = false
			return true
	save_failed = true
	status_label.text = "Ошибка сохранения • Проверьте доступ к user://"
	push_error(status_label.text)
	return false

func travel(path: String) -> void:
	if changing: return
	if not home: profile.materials += reward
	if not save_profile():
		if not home: profile.materials -= reward
		return
	changing = true
	if get_tree().change_scene_to_file(path) != OK:
		changing = false
		if not home:
			profile.materials -= reward
			save_profile()

func setup_travel() -> void:
	for label in [status_label, prompt, beacon]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color", Color("eff5ed"))
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color("101b20ec")
		bg.set_content_margin_all(10)
		bg.border_width_left = 3
		bg.border_color = Color("ffbf60") if home else Color("71e2ba")
		label.add_theme_stylebox_override("normal", bg)
		$Player/HUD.add_child(label)
	status_label.position = Vector2(20, 62)
	if not home:
		obstacle = ""
		var p := exit_point
		for side in [-1, 1]:
			block(p.x+side*1.5,p.y,p.z,.16,2,.16,"234843")
			block(p.x+side*1.5,p.y+2,p.z,.22,.38,.22,"51ffc0",false)
			block(p.x,p.y,p.z+side*1.5,3,.035,.13,"65ffbc",false)
			block(p.x+side*1.5,p.y,p.z,.13,.035,3,"65ffbc",false)
		status_label.text = "РЕЙД   /   %s\nЭвакуация   +%d мат.    •    Tab   Инвентарь" % [location_name, reward]

func _process(_delta: float) -> void:
	var active: bool = not panel.visible and player.health > 0 and player.down_time < 0
	status_label.visible = active
	prompt.hide()
	beacon.hide()
	if not active: return
	var screen := get_viewport().get_visible_rect().size
	prompt.text = interaction_hint()
	if save_failed: status_label.text = "Не удалось сохранить игру. Проверьте доступ к user://"
	prompt.reset_size()
	prompt.position = Vector2(20, screen.y - prompt.size.y - 24)
	prompt.visible = not prompt.text.is_empty()
	if home: return
	var distance: float = player.global_position.distance_to(exit_point)
	if distance <= 2: return
	var offset: Vector3 = exit_point - player.global_position
	var dir := Vector2(offset.dot($Camera3D.basis.x), offset.dot($Camera3D.basis.y)*-2)
	var arrow: String = ["→","↘","↓","↙","←","↖","↑","↗"][posmod(roundi(dir.angle()/(PI/4)),8)]
	beacon.text = "%s   Выход  %d м" % [arrow, ceili(distance)]
	beacon.reset_size()
	var point: Vector2 = $Camera3D.unproject_position(exit_point + Vector3.UP*2.5)
	beacon.position = (point - beacon.size*.5).clamp(Vector2(16,140),screen-beacon.size-Vector2(16,100))
	beacon.show()

func interaction_hint() -> String:
	return "F   Эвакуироваться в убежище" if player.global_position.distance_to(exit_point) <= 2 else ""

func _unhandled_input(event: InputEvent) -> void:
	if changing or panel.visible or player.health <= 0 or player.down_time >= 0: return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
		if home:
			if key == KEY_F: interact(key)
		elif key == KEY_F and player.global_position.distance_to(exit_point) <= 2:
			travel(HOME)

func interact(_key: Key) -> void:
	pass
