extends Control

signal shot_fired(origin:Vector3, end:Vector3, collider:Object)

@onready var player = get_parent().get_parent()
@onready var panel = player.body_health
@onready var inv = panel.inv
var weapon := {}
var kick := 0.0
var reload_pose := 0.0
var reload_left := 0.0
var next_mag := {}
var hint := ""
var hint_left := 0.0
var cooldown := 0.0
var pending := Vector3.ZERO
var shot := AudioStreamPlayer.new()
var reload_sound := AudioStreamPlayer.new()

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	shot.stream = preload("res://shot.wav")
	shot.max_polyphony = 5
	shot.volume_db = -6
	reload_sound.stream = preload("res://reload.wav")
	add_child(shot)
	add_child(reload_sound)
	inv.equipment_changed.connect(sync_weapon)
	panel.visibility_changed.connect(sync_weapon)
	sync_weapon()

func sync_weapon() -> void:
	var current:Dictionary = inv.gear.get(inv.active_slot,{})
	if not is_same(current,weapon) or panel.visible:
		if reload_left>0 and is_same(current,weapon): panel.models.reload_frame(weapon,false)
		reload_sound.stop()
		reload_left = 0
		next_mag = {}
		hint_left = 0
		reload_pose = 0
		kick = 0
		pending = Vector3.ZERO
	weapon = current
	queue_redraw()

func available() -> bool:
	return not weapon.is_empty() and not panel.visible and player.health>0 and player.down_time<0

func _unhandled_input(event:InputEvent) -> void:
	if not available() or not event.is_pressed(): return
	if event is InputEventKey and not event.echo and (event.physical_keycode==KEY_R or event.keycode==KEY_R):
		get_viewport().set_input_as_handled()
		if reload_left>0: return
		if weapon.mag and weapon.mag.ammo==weapon.mag.data.capacity: return
		next_mag = inv.best_mag(weapon)
		if not next_mag:
			hint = "Нет запасного"
			hint_left = 1.6
			return
		hint_left = 0
		pending = Vector3.ZERO
		reload_left = weapon.data.reload_time
		reload_sound.pitch_scale = 1.6/reload_left
		reload_sound.play()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if not (event.button_mask & MOUSE_BUTTON_MASK_RIGHT): return
		get_viewport().set_input_as_handled()
		if reload_left<=0 and cooldown<=0 and weapon.mag and weapon.mag.ammo>0:
			pending = player.cursor_direction(event.position)

func _physics_process(delta:float) -> void:
	cooldown = maxf(0,cooldown-delta)
	if not available(): return
	hint_left = maxf(0,hint_left-delta)
	kick = move_toward(kick,0,delta*6)
	if reload_left>0:
		reload_left = maxf(0,reload_left-delta)
		reload_pose = sin(PI*reload_left/weapon.data.reload_time)
		var progress:float = 1.0-reload_left/weapon.data.reload_time
		panel.models.reload_frame(weapon,progress>.18 and progress<.82 and (progress>=.5 or not weapon.mag.is_empty()))
		if reload_left==0:
			if not inv.swap_mag(weapon,next_mag):
				hint = "Нет места"
				hint_left = 1.6
			next_mag = {}
	elif pending!=Vector3.ZERO:
		fire(pending)
		pending = Vector3.ZERO
	queue_redraw()

func fire(direction:Vector3) -> void:
	weapon.mag.ammo -= 1
	cooldown = weapon.data.delay
	kick = 1
	shot.pitch_scale = .91 if weapon.data.slot==inv.PRIMARY else 1.15
	shot.play()
	# Start inside the player's collider so a nearby wall cannot be skipped.
	var origin:Vector3 = player.model.global_position+Vector3.UP*1.23
	var ray := PhysicsRayQueryParameters3D.create(origin,origin+direction*80,1,[player.get_rid()])
	ray.hit_from_inside = true
	var hit:Dictionary = player.get_world_3d().direct_space_state.intersect_ray(ray)
	var end:Vector3 = hit.get("position",ray.to)
	var target:Object = hit.get("collider")
	var hand:Transform3D = player.model.global_transform*player.model.get_bone_global_pose(player.model.find_bone("Hand_R"))
	var muzzle:Vector3 = hand*(player.ItemModels.PALM+Basis(Vector3.RIGHT,-player.ItemModels.GRIP_ANGLE)*(Vector3(0,.093,-.633) if weapon.data.slot==inv.PRIMARY else Vector3(0,.069,-.167)))
	if origin.distance_to(end)<origin.distance_to(muzzle): muzzle = origin
	effect(muzzle,Vector3.ONE*.095,.065)
	var length := muzzle.distance_to(end)
	if length>.01:
		var trail := effect((muzzle+end)*.5,Vector3(.012,.012,length),.055)
		trail.look_at(end,Vector3.UP)
	if target:
		effect(end-direction*.02,Vector3.ONE*.07,.13)
		if target.has_method("take_damage"): target.take_damage(weapon.data.damage)
	shot_fired.emit(origin,end,target)

func effect(point:Vector3,dimensions:Vector3,duration:float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(2.5,1.4,.4)
	mesh.material = material
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	player.get_parent().add_child(part)
	part.global_position = point
	var tween := part.create_tween()
	tween.tween_property(part,"transparency",1.0,duration)
	tween.tween_callback(part.queue_free)
	return part

func _draw() -> void:
	if not available(): return
	var corner := get_viewport_rect().size-Vector2(256,84)
	var rounds:int = weapon.mag.get("ammo",0)
	var capacity:int = inv.GOODS[weapon.data.mag_type].capacity
	var accent := Color("71e2ba") if rounds>0 else Color("eac17a")
	var info:String = weapon.data.name
	var reserve:int = inv.ready_mags(weapon)
	if reload_left>0: info = "Перезарядка"
	elif hint_left>0: info = hint
	elif not rounds: info = "R  Зарядить" if reserve else ("Пусто" if weapon.mag else "Нет магазина")
	draw_rect(Rect2(corner,Vector2(232,60)),Color("0c1011ea"))
	draw_string(ThemeDB.fallback_font,corner+Vector2(13,26),info,HORIZONTAL_ALIGNMENT_LEFT,136,16,Color.WHITE)
	draw_string(ThemeDB.fallback_font,corner+Vector2(130,27),"%d/%d" % [rounds,capacity],HORIZONTAL_ALIGNMENT_RIGHT,89,18,accent)
	var fraction:float = 1.0-reload_left/weapon.data.reload_time if reload_left>0 else float(rounds)/capacity
	draw_string(ThemeDB.fallback_font,corner+Vector2(136,48),"Маг. ×%d" % reserve,HORIZONTAL_ALIGNMENT_RIGHT,83,13,Color.WHITE)
	draw_rect(Rect2(corner+Vector2(13,41),Vector2(131,5)),Color("394344"))
	draw_rect(Rect2(corner+Vector2(13,41),Vector2(131*fraction,5)),accent)

