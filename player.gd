extends CharacterBody3D

@export var walk_speed := 1.65
@export var run_speed := 4.15
@export var guard_speed := 1.08
@export var acceleration := 8.5
@export var braking := 12.5
const Stairs = preload("res://stairs.gd")
var flight: Stairs
var stair_mix := 0.0
var slope := 0.0
var root_offset := 0.0
var cadence := 0.0
var step_started := false
var reversing := false
var launch_time := 1.0
var limp_amount := 0.0
var run_input := 0.0
const Knockdown = preload("res://knockdown.gd")
const Inventory = preload("res://inventory.gd")
const ItemModels = preload("res://item_models.gd")
@export var safe_height := 1.0
@export var prone_height := 1.4
@onready var body_health = $HUD/BodyHealth
var gunplay := preload("res://gunplay.gd").new()
var health: int:
	get:
		return body_health.total()
var fall_peak := 0.0
var down_time := -1.0
@onready var status: Label = $HUD/Health
var air_time := 0.0
var airborne := 0.0
var impact := 0.0
var recovery_time := 1.0
var landing := 0.0
var stop_duration := 0.0
var stop_progress := 0.0
var stop_speed := 0.0
var stop_cycles := 0.0
var stop_phase := 0.0
var stop_load := 0.0
var had_input := false
var plant := 0.0
var brace := 0.0
var turn_rate := 0.0
var upper_blend := 1.0
var arm_guard := 0.0
var pivot_mix := 0.0
var foot_yaw := [0.0,0.0]
var swing_foot := -1
var last_foot := -1
var step_time := 0.0
var step_length := .22
var start_angle := 0.0
var step_lift := 0.0
var weight_shift := 0.0
var gaze := 0.0
var bank := 0.0
@export var turn_degrees := 240.0
@export var aim_turn_degrees := 205.0
var visual_y := 0.0

func _ready() -> void:
	$HUD.add_child(gunplay)
	body_health.health_changed.connect(update_health_status)
	floor_max_angle = deg_to_rad(48.0)
	floor_constant_speed = true
	visual_y = global_position.y

func update_health_status() -> void:
	status.visible = health < 100
	status.text = "Травма   •   ОЗ %d / 100     [Tab]" % health
	if health == 0:
		status.text += "     •     Вы погибли    [R] В убежище"

func apply_fall_damage(height: float) -> void:
	var damage := mini(health,ceili(20.0*pow(maxf(0.0,height-safe_height),1.5)))
	body_health.fall_damage(damage,height >= prone_height)
	if height >= prone_height or health == 0:
		if body_health.inv.active_slot != "": body_health.inv.select_weapon("")
		down_time = 0.0
		velocity = Vector3.ZERO
		stop_duration = 0.0
		had_input = false
		step_started = false
		stride = 0.0
		sprint = 0.0
		turn_rate = 0.0
		airborne = 0.0
		landing = 0.0
		recovery_time = 1.0

func update_knockdown(delta: float) -> void:
	down_time = minf(down_time+delta,Knockdown.PRONE if health==0 else Knockdown.END)
	visual_y = global_position.y
	model.position.y = 0.0
	Knockdown.apply(model,down_time)
	if down_time >= Knockdown.END:
		down_time = -1.0
		model.reset_bone_pose(0)
		root_offset = 0.0
		guard = 0.0
		arm_guard = 0.0
		cadence = 0.0
		stair_mix = 0.0
		pivot_mix = 0.0
		swing_foot = -1
		reversing = false
		travel = Vector3.ZERO
		foot_yaw = [0.0,0.0]
		weight_shift = 0.0
		brace = 0.0
		plant = 0.0
		stop_load = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	if health == 0 and event.physical_keycode == KEY_R:
		get_tree().change_scene_to_file("res://shelter.tscn")
	if health == 0 or down_time >= 0 or body_health.visible: return
	var key:Key = event.physical_keycode if event.physical_keycode else event.keycode
	match key:
		KEY_1, KEY_KP_1: body_health.inv.select_weapon(Inventory.PRIMARY)
		KEY_2, KEY_KP_2: body_health.inv.select_weapon(Inventory.SIDEARM)
		_: return
	get_viewport().set_input_as_handled()

func ground_y(point: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP*.43,point - Vector3.UP*.75,1,[get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else point.y

const STEP := Vector3.UP * 0.3
@onready var camera: Camera3D = $"../Camera3D"
@onready var model: Skeleton3D = $Skeleton3D
var phase := 0.0
var stride := 0.0
var sprint := 0.0
var guard := 0.0
var breath := 0.0
var travel := Vector3.ZERO
var stair_speed := 0.0
@onready var normal_snap := floor_snap_length

func _physics_process(delta: float) -> void:
	var x := int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A))
	var z := int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	var right := camera.basis.x
	walk(Vector3.ZERO if body_health.visible else (right * x + right.cross(Vector3.UP) * z).normalized(), delta)

func cursor_direction(cursor: Vector2) -> Vector3:
	var pivot := model.global_position + Vector3.UP * (1.23 if body_health.inv.active_slot else .9)
	if cursor.distance_squared_to(camera.unproject_position(pivot)) < 16.0:
		return Vector3.ZERO
	var origin := camera.project_ray_origin(cursor)
	var ray := camera.project_ray_normal(cursor)
	var target := origin + ray * ((pivot.y - origin.y) / ray.y)
	return (target - pivot).normalized()

func walk(direction: Vector3, delta: float) -> void:
	var aiming:bool = not body_health.visible and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var facing := cursor_direction(get_viewport().get_mouse_position()) if aiming else direction
	move_character(direction,facing,Input.is_physical_key_pressed(KEY_SHIFT),aiming,delta)

func move_character(direction: Vector3, facing: Vector3, running: bool, aiming: bool, delta: float) -> void:
	if down_time >= 0.0:
		update_knockdown(delta)
		return
	var left: float = body_health.leg_injury(true)
	var right: float = body_health.leg_injury(false)
	var severity := maxf(left,right)
	var both := minf(left,right)
	var mobility := 1.0-.49*severity-.23*both
	limp_amount = lerpf(limp_amount,severity,1.0-exp(-10*delta))
	flight = null
	var proximity := 0.0

	for stairs: Stairs in get_tree().get_nodes_in_group("stairs"):
		var here := stairs.weight(global_position)
		if here > proximity:
			flight = stairs
			proximity = here

	if not body_health.can_run():
		running = false
		run_input = 0.0
	var start := position
	var previous_yaw := model.rotation.y
	var planar := Vector3(velocity.x,0,velocity.z)
	var alignment := -model.basis.z.dot(direction)
	if aiming or direction.is_zero_approx() or alignment > .86:
		reversing = false
	elif alignment < -.52 and planar.length() > .35:
		reversing = true
	var stopping := reversing and alignment < .12
	brace = lerpf(brace,float(stopping)*smoothstep(.15,2.8,planar.length()),1.0-exp(-14.0*delta))
	var still := aiming and direction.is_zero_approx()
	var look_offset := 0.0
	if facing != Vector3.ZERO:
		var target := atan2(-facing.x,-facing.z)
		var limit := deg_to_rad(aim_turn_degrees if aiming else turn_degrees)
		var offset := angle_difference(previous_yaw,target)
		if absf(offset) > PI-.025 and absf(turn_rate) > .3:
			offset = signf(turn_rate)*absf(offset)
		if still:
			limit = minf(limit,2.85)
			look_offset = clampf(offset,-.46,.46)
		if reversing:
			limit = lerpf(5.35,2.25,brace)
		var rate := clampf(offset*6.2,-limit,limit)
		if reversing:
			rate = clampf(rate,-sqrt(38.0*absf(offset)),sqrt(38.0*absf(offset)))
		model.rotation.y += move_toward(turn_rate,rate,delta*(23.0 if reversing else 17.0))*delta
	gaze = lerpf(gaze,look_offset,1.0-exp(-14.0*delta))
	turn_rate = angle_difference(previous_yaw,model.rotation.y)/delta
	if not had_input and not direction.is_zero_approx() and planar.length() < .08:
		launch_time = 0.0
	launch_time = minf(1.0,launch_time+delta)
	if direction.is_zero_approx():
		launch_time = 1.0
	run_input = move_toward(run_input,float(running and not aiming and not direction.is_zero_approx()),delta/.38)
	var speed := lerpf(walk_speed,run_speed,smoothstep(0.0,1.0,run_input))
	if aiming:
		speed = (guard_speed * (1.65 if running else 1.0)) * (0.84 + 0.16*alignment)
	else:
		alignment = -model.basis.z.dot(direction)
		speed *= smoothstep(-.05,.88,alignment) if reversing else lerpf(.32,1.0,smoothstep(-.8,.85,alignment))
	speed *= mobility*(1.0-.36*severity*run_input)
	if not aiming and running:
		# A badly hurt runner can only manage a hurried hobble.
		speed = minf(speed,lerpf(run_speed,1.42,smoothstep(.15,.55,severity)))
	# A floor snap or landing is not horizontal momentum.
	if proximity > .5 and is_on_floor() and not planar.is_zero_approx():
		planar = planar.normalized()*minf(stair_speed,get_real_velocity().length())
	floor_snap_length = minf(normal_snap,.09) if aiming else normal_snap
	var released := direction.is_zero_approx()
	if not released or aiming or not is_on_floor():
		stop_duration = 0.0
	elif had_input and planar.length() > .55:
		# Capture momentum before Shift is released. Short taps need less follow-through.
		stop_speed = planar.length()
		var intensity := smoothstep(walk_speed,run_speed,stop_speed)
		stop_duration = lerpf(.32,.68,intensity)*minf(1.0,stop_speed/walk_speed)
		stop_cycles = lerpf(.5,1.0,intensity)*minf(1.0,stop_speed/walk_speed)
		stop_phase = phase
		stop_progress = 0.0
	had_input = not released
	var slowing := released or planar.dot(direction) < 0 or planar.length() > speed
	var target_velocity := direction*speed
	if stopping or planar.dot(direction)<-.01:
		target_velocity = Vector3.ZERO
	var response := braking if slowing else acceleration
	if not slowing and not aiming:
		response *= lerpf(.32,1.0,smoothstep(.0,.17,launch_time))
	if stop_duration > 0.0:
		stop_progress = minf(1.0,stop_progress+delta/stop_duration)
		var remaining := stop_speed*pow(1.0-stop_progress,1.4)
		planar = planar.limit_length(remaining)
	else:
		planar = planar.move_toward(target_velocity,response*delta)
	if not body_health.can_run():
		planar = planar.limit_length(walk_speed*mobility)
	stair_speed = planar.length()
	var motion := planar * delta
	if proximity < .1 and is_on_floor() and motion.length_squared() > 0 and test_move(global_transform, motion):
		var raised := global_transform.translated(STEP)
		var probe := motion.limit_length(.08) + motion.normalized() * .045
		var step_hit := KinematicCollision3D.new()
		if not test_move(global_transform, STEP) and not test_move(raised, probe):
			if test_move(raised.translated(probe), -STEP, step_hit) and step_hit.get_normal().y > 0.8:
				var rise := STEP.y + step_hit.get_travel().y
				if rise > .01:
					position.y += rise + .003
	velocity.x = planar.x
	velocity.z = planar.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20 * delta
	var fall_speed := -velocity.y
	if air_time == 0.0:
		fall_peak = global_position.y
	move_and_slide()
	fall_peak = maxf(fall_peak,global_position.y)
	if is_on_floor() and air_time > .10:
		apply_fall_damage(snappedf(fall_peak-global_position.y,.01))
		if down_time >= 0.0:
			air_time = 0.0
			update_knockdown(delta)
			return
	update_fall(delta,fall_speed)
	# The collider takes the step immediately. Follow the surface under the body visually.
	var floor_height := ground_y(global_position) if is_on_floor() else global_position.y
	var previous_height := visual_y
	var surface := lerpf(visual_y,floor_height,1.0-exp(-8.0*delta))
	visual_y = surface
	if flight:
		var local := flight.to_local(global_position)
		visual_y = lerpf(surface,flight.global_position.y+flight.body_height(local.x),flight.weight(global_position))
	if aiming and flight and air_time < .065 and recovery_time >= .12:
		visual_y = move_toward(previous_height,visual_y,maxf(1.35,stair_speed)*delta)
	elif air_time > 0.0 or recovery_time < .12:
		visual_y = global_position.y
	model.position.y = visual_y-global_position.y
	var displacement := position - start
	displacement.y = 0
	if stop_duration > 0.0 and displacement.length() < planar.length()*delta*.25:
		stop_duration = 0.0
	animate_body(model.basis.inverse() * displacement, running, aiming, delta)
	if stop_progress >= 1.0:
		stop_duration = 0.0


# Ignore short losses of floor contact at seams and shallow drops.
func update_fall(delta: float, fall_speed: float) -> void:
	if not is_on_floor():
		air_time += delta
		airborne = smoothstep(.055,.235,air_time)
		recovery_time = 1.0
	else:
		if air_time > .10:
			impact = smoothstep(2.0,8.0,fall_speed)
			recovery_time = 0.0
		air_time = 0.0
		recovery_time += delta
		airborne = move_toward(airborne,0.0,delta*11.0)
	landing = impact*smoothstep(0.0,.105,recovery_time)*(1.0-smoothstep(.105,.5,recovery_time))

# One full stride, sampled at eighths. Each key is the local rotation
# of the thigh, shin and foot in degrees. The opposite leg is half a cycle later.
const WALK := [
	Vector3(29,-11,-10), Vector3(23,-22,-1), Vector3(9,-18,9), Vector3(-4,-16,19),
	Vector3(-12,-25,23), Vector3(-1,-51,25), Vector3(22,-55,16), Vector3(33,-32,-3)]
# The hurt leg touches down briefly and trails behind; the sound leg
# absorbs the weight and pushes off through a longer arc.
const LIMP_TRAIL := [
	Vector3(21,-32,7), Vector3(24,-46,20), Vector3(20,-49,26), Vector3(9,-40,24),
	Vector3(-2,-30,20), Vector3(-3,-34,19), Vector3(2,-40,19), Vector3(15,-40,11)]
const LIMP_SUPPORT := [
	Vector3(29,-21,-5), Vector3(21,-26,5), Vector3(8,-18,10), Vector3(-3,-17,18),
	Vector3(-6,-29,21), Vector3(10,-56,30), Vector3(37,-60,14), Vector3(39,-38,-2)]
const RUN := [
	Vector3(26,-31,5), Vector3(12,-40,28), Vector3(-13,-30,18), Vector3(-22,-67,29),
	Vector3(5,-105,35), Vector3(35,-116,32), Vector3(46,-90,21), Vector3(39,-55,10)]
# The sound leg takes the high step. The right boot lifts late and
# comes back under the hip instead of reaching past the left foot.
const TRAIL_UP := [
	Vector3(33,-57,22), Vector3(24,-48,23), Vector3(11,-39,26), Vector3(-3,-34,22),
	Vector3(-10,-38,22), Vector3(-4,-58,30), Vector3(24,-86,43), Vector3(49,-84,30)]
const TRAIL_DOWN := [
	Vector3(12,-29,11), Vector3(10,-36,24), Vector3(9,-41,28), Vector3(5,-44,31),
	Vector3(2,-48,32), Vector3(6,-59,37), Vector3(19,-61,32), Vector3(23,-47,20)]

const ASCEND := [
	Vector3(52,-71,19), Vector3(34,-57,23), Vector3(12,-35,21), Vector3(-9,-32,13),
	Vector3(3,-83,29), Vector3(43,-115,40), Vector3(73,-112,26), Vector3(69,-91,20)]
const DESCEND := [
	Vector3(14,-16,0), Vector3(14,-34,15), Vector3(16,-54,29), Vector3(14,-68,37),
	Vector3(12,-84,36), Vector3(28,-92,34), Vector3(43,-74,20), Vector3(30,-41,5)]
# The guard has a low passing pose. The lead foot reaches back toe first
# on retreat, while the other leg remains flexed under the body.
const ADVANCE := [
	Vector3(37,-38,3), Vector3(31,-44,0), Vector3(22,-44,0), Vector3(12,-42,0),
	Vector3(3,-40,-6), Vector3(12,-60,-17), Vector3(33,-69,-10), Vector3(43,-56,1)]
const RETREAT := [
	Vector3(3,-40,-9), Vector3(12,-42,-2), Vector3(22,-44,0), Vector3(31,-44,0),
	Vector3(37,-38,4), Vector3(42,-57,0), Vector3(31,-67,-6), Vector3(13,-57,-12)]
const SHUFFLE := [
	Vector3(19,-38,0), Vector3(21,-42,0), Vector3(22,-44,0), Vector3(21,-42,0),
	Vector3(19,-38,0), Vector3(28,-55,-4), Vector3(31,-62,-6), Vector3(27,-54,-3)]
# Horizontal reach as a fraction of a full stride. Linear through stance.
const REACH := [.25,.125,0.0,-.125,-.25,-.185,0.0,.185]

func stride_reach(t: float) -> float:
	var frame := t*8.0
	var i := floori(frame)%8
	return cubic_interpolate(REACH[i],REACH[(i+1)%8],REACH[(i+7)%8],REACH[(i+2)%8],frame-floorf(frame))

func guard_leg(t: float, side: int, period: float) -> Vector3:
	var key := sample_leg(ADVANCE if travel.z<=0 else RETREAT,t)
	var leg := sample_leg(SHUFFLE,t).lerp(key,absf(travel.z))
	var reach := stride_reach(t)
	var offset := -travel.z*reach*period
	# Pitch the whole leg about the hip and keep the sole flat during support.
	leg.x = -leg.y*.5 + side*5.0 + offset*73.0
	leg.z -= leg.x+leg.y
	return leg

func sample_leg(keys: Array, t: float) -> Vector3:
	var frame := t*8.0
	var i := floori(frame)%8
	return keys[i].cubic_interpolate(keys[(i+1)%8],keys[(i+7)%8],keys[(i+2)%8],frame-floorf(frame))

# Foot headings lag behind the torso until the next weight transfer.
# Only one leg can play the lift / swing / settle pose at a time.
func update_pivot(active: bool, delta: float) -> void:
	pivot_mix = lerpf(pivot_mix,float(active),1.0-exp(-14.0*delta))
	step_lift = 0.0
	if not active:
		for k in 2:
			foot_yaw[k] = lerpf(foot_yaw[k],0.0,1.0-exp(-12.0*delta))
		if pivot_mix < .04:
			swing_foot = -1
			last_foot = -1
	else:
		for k in 2:
			foot_yaw[k] = clampf(foot_yaw[k]-turn_rate*delta,-.88,.88)
		if swing_foot < 0:
			var first := 0 if turn_rate < 0 else 1
			var next := first if last_foot < 0 else 1-last_foot
			if absf(foot_yaw[next]) < absf(foot_yaw[1-next])-.12:
				next = 1-next
			var threshold := .15 if last_foot < 0 else .09
			if absf(foot_yaw[next]) > threshold:
				swing_foot = next
				start_angle = foot_yaw[next]
				step_time = 0.0
				step_length = lerpf(.265,.185,smoothstep(.15,2.85,absf(turn_rate)))
			elif absf(turn_rate)<.04:
				last_foot = -1
	if swing_foot >= 0:
		step_time = minf(1.0,step_time+delta/step_length)
		var u := step_time
		var lead := turn_rate*.075
		if active:
			foot_yaw[swing_foot] = lerpf(start_angle,lead,smoothstep(.07,.94,u))
		step_lift = pow(sin(PI*u),2)*pivot_mix
		if u >= 1.0:
			last_foot = swing_foot
			swing_foot = -1
	var support_side := -1.0 if swing_foot==0 else 1.0
	weight_shift = lerpf(weight_shift,support_side*.048*step_lift,1.0-exp(-22.0*delta))

func animate_body(motion: Vector3, running: bool, aiming: bool, delta: float) -> void:
	var speed := motion.length()/delta
	var blend := 1.0-exp(-11.0*delta)
	upper_blend = 1.0-exp(-delta*lerpf(22.0,14.0,sprint))
	update_pivot((aiming and speed < .08) or (reversing and speed < .65),delta)
	var pivot := smoothstep(.3,3.4,absf(turn_rate))*(1.0-pivot_mix)*(1.0-guard)
	plant = lerpf(plant,float(reversing)*(1.0-smoothstep(.35,2.1,speed)),blend)
	var effort := smoothstep(.03,.62,speed)
	var launch := sin(PI*minf(launch_time/.38,1.0))*(1.0-guard)*(1.0-airborne)
	effort *= smoothstep(.0,.18,launch_time)
	var load_target := 0.0
	if stop_duration > 0.0:
		effort = (1.0-smoothstep(.04,.96,stop_progress))*minf(1.0,stop_speed/walk_speed)
		load_target = sin(PI*pow(stop_progress,.70))*minf(1.0,stop_speed/run_speed)
	stop_load = lerpf(stop_load,load_target,blend)
	if speed < .04 and stride < .10:
		step_started = false
	if not step_started and speed > .08:
		# Begin in double support. The foot on the moving side lifts first.
		if aiming:
			var left_first := motion.x > 0 if absf(motion.x) > absf(motion.z)*.5 else motion.z < 0
			phase = .5 if left_first else 0.0
		else:
			phase = .17
		step_started = true
	var stair := flight.weight(global_position) if flight else 0.0
	var climb := 0.0
	if flight:
		climb = flight.global_basis.x.dot(model.global_basis*motion.normalized())
	stair_mix = lerpf(stair_mix,stair*absf(climb),blend)
	slope = lerpf(slope,climb*stair,blend)
	stride = lerpf(stride,maxf(effort,.54*pivot),blend)
	var fast := 0.0 if aiming or not body_health.can_run() else smoothstep(1.65,4.0,speed)
	sprint = lerpf(sprint,fast,1.0-exp(-9.0*delta))
	if not body_health.can_run():
		sprint = 0.0
	guard = lerpf(guard,float(aiming),blend)
	arm_guard = lerpf(arm_guard,guard,1.0-exp(-14.0*delta))
	travel = travel.lerp(motion.normalized() if speed>.05 else Vector3.ZERO,blend)
	bank = lerpf(bank,clampf(turn_rate*.04,-.16,.16)*sprint,blend)
	var lateral := absf(travel.x)
	var period := lerpf(1.43,2.18,sprint)
	var guard_period := lerpf(.94,.64,lateral*lateral)
	period = lerpf(period,guard_period,guard)
	var injury := limp_amount
	var strength := smoothstep(0.0,.73,injury)
	# The gait always favours the left leg, regardless of the damage location.
	var bias := -strength
	var frequency := speed/(period*(1.0-.34*strength))
	frequency = lerpf(frequency,lerpf(1.16,1.91,sprint),launch*.75)
	var stair_rate := lerpf(minf(1.1,speed/1.12),2.05,sprint)*effort
	var retreat := guard*smoothstep(.15,.85,travel.z)
	stair_rate = lerpf(stair_rate,clampf(speed/1.04,0.0,1.22),guard)
	stair_rate *= 1.0+.16*strength*(1.0-sprint)
	frequency = lerpf(frequency,stair_rate,stair_mix)
	frequency *= 1.0-.08*strength
	cadence = lerpf(cadence,maxf(frequency,.8*pivot),1-exp(-20*delta))
	if stop_duration > 0.0:
		var cycle_time := stop_progress*(1.24-.24*stop_progress)
		phase = fposmod(stop_phase+stop_cycles*cycle_time,1.0)
	else:
		phase = fposmod(phase+cadence*delta*(1.0-airborne),1.0)
	breath += delta*(2.25+2.6*sprint)
	# Warp contact timing without changing the duration of a complete stride.
	var gait := fposmod(phase+.111*bias*(1.0-cos(phase*TAU)),1.0)
	var stair_limp := stair_mix*strength*(1.0-.65*sprint)
	var beat := gait*TAU
	var grounded := stride*(1.0-airborne)*(1.0-landing)
	var loading := sin(beat)
	var pain := injury*maxf(0,-loading)*grounded
	var swing := cos(beat-.32)*stride
	var bounce := cos(2*beat-1.42)
	var drop := lerpf(.041+.028*cos(2*beat),.033+.029*bounce,sprint)
	drop = lerpf(.006,drop,stride)
	drop = lerpf(drop,.091+.009*cos(beat*2)*stride,guard)+.038*stair_mix+.052*brace+.048*plant+.042*stop_load
	drop += .108*pain+.018*strength*grounded
	drop = lerpf(drop+.025*launch,.012,airborne)
	drop = lerpf(drop,.29,landing)
	var shift := .034*launch+sin(beat)*stride*lerpf(.022,.035,guard)+weight_shift
	shift -= (.079*bias-.026*loading*strength)*grounded
	shift += .021*stair_limp*grounded*maxf(0,loading)
	var hips := model.find_bone("Hips")
	model.set_bone_pose_position(hips,Vector3(shift,.94-drop,0))
	# Counter-rotation starts at the waist. The head stays close to the look direction.
	var twist := swing*travel.z*(.19+.24*sprint)*(1.0-.65*guard)+guard*(.25+.08*travel.x)+gaze*.45
	var lean := stride*.07+sprint*(.30+.024*bounce)+guard*(.15-.08*travel.z)+.1*slope*(1.0-1.6*retreat)-.25*brace-.16*stop_load
	lean = lerpf(lean+.13*launch,-.09,airborne)
	lean = lerpf(lean,.72,landing)
	twist *= 1.0-.85*maxf(landing,airborne)
	var roll := (.046+.036*sprint)*sin(beat-.45)*stride-.08*guard*travel.x
	roll += .19*bias*grounded-.18*loading*pain
	lean += .15*strength*grounded+.19*pain+.075*stair_limp*grounded
	twist *= 1.0-.42*strength
	pose("Spine",Vector3(-lean*.53,twist*.42,bank+roll*.37))
	pose("Chest",Vector3(-lean*.47+.015*sin(breath),twist*.58,roll*.63))
	pose("Head",Vector3(lean*.77,-twist*.87+turn_rate*.014+gaze*.85,-roll*.7-bank*.55))
	var clearance := -.065*retreat*stair
	for side: int in [-1,1]:
		var suffix := "_L" if side==1 else "_R"
		var t := fposmod(gait+(.5 if side<0 else 0.0),1.0)
		var walk := sample_leg(WALK,t)
		var leg := walk.lerp(sample_leg(RUN,t),sprint)
		var hurt := injury if side < 0 else 0.0
		var limp := sample_leg(LIMP_TRAIL if side < 0 else LIMP_SUPPORT,t)
		leg = leg.lerp(limp,strength*(1.0-.48*sprint))
		var guarded := guard_leg(t,side,guard_period)
		# The trailing foot catches up late even when strafing or retreating.
		var drag := strength*guard*(1.0-stair_mix)
		if side < 0:
			var late := t-.115*maxf(0.0,-sin(t*TAU))
			var trailing := guard_leg(late,side,guard_period*.83)
			trailing.y = lerpf(trailing.y,-48.0,.62)
			trailing.x = -.5*trailing.y-7.0-travel.z*stride_reach(late)*guard_period*60.0
			trailing.z = -trailing.x-trailing.y-10.0*maxf(0.0,-sin(t*TAU))
			guarded = guarded.lerp(trailing,drag)
		leg = leg.lerp(guarded,maxf(guard,pivot*.48))
		var stairs_pose := sample_leg(ASCEND if slope>0 else DESCEND,t)
		var reverse_pose := sample_leg(DESCEND if slope>0 else ASCEND,fposmod(.5-t,1.0))
		leg = leg.lerp(stairs_pose.lerp(reverse_pose,retreat),stair_mix*(1.0-.36*guard))
		if side < 0:
			var delayed := t-.075*maxf(0.0,-sin(t*TAU))
			var trailing_step := sample_leg(TRAIL_UP if slope>0 else TRAIL_DOWN,delayed)
			var reverse_step := sample_leg(TRAIL_DOWN if slope>0 else TRAIL_UP,fposmod(.5-delayed,1.0))
			leg = leg.lerp(trailing_step.lerp(reverse_step,retreat),stair_limp)
		else:
			# Flex the loaded knee as the injured side catches up.
			leg += Vector3(8,-16,8)*stair_limp*maxf(0.0,loading)
		var rest := Vector3(6,-12,6).lerp(Vector3(21,-40,19),maxf(plant,stop_load)).lerp(Vector3(25+side*5,-50,25-side*5),guard)
		leg = rest.lerp(leg,stride)*(PI/180.0)
		var carry := maxf(0.0,-sin(t*TAU))
		var relief := grounded*hurt*(1.0-.6*stair_mix)
		leg += Vector3(.10,-.19,.06)*relief*(.35+.65*carry)
		# Keep the closing foot clear as the stride shortens.
		if stop_duration > 0.0:
			var closing := smoothstep(.34,.66,stop_progress)*(1.0-smoothstep(.86,1.0,stop_progress))
			var lift_end := closing*pow(maxf(0.0,-sin(t*TAU)),2)*stop_cycles
			leg += Vector3(.21,-.37,.11)*lift_end
		if side < 0:
			leg += Vector3(.22,-.32,.09)*launch
		leg = leg.lerp(Vector3(.56,-.63,-.26) if side>0 else Vector3(-.12,-.79,.32),airborne)
		leg = leg.lerp(Vector3(.85+side*.09,-1.69,.84-side*.09),landing)
		var reach := stride_reach(t)
		if side < 0:
			reach = lerpf(reach,stride_reach(t-.115*carry)*.83,drag)
		var across := travel.x*guard_period*reach*stride*(1.0-.35*injury)
		var spread := side*(.022+.115*guard+.045*guard*lateral)+(across-shift)*guard/0.79
		var slot := 0 if side==1 else 1
		var yaw: float = foot_yaw[slot]*pivot_mix
		var lift := step_lift if slot==swing_foot else 0.0
		# A bent knee lifts the boot while the other foot carries the weight.
		var pitch := side*(.24*sin(yaw)+.09*(cos(yaw)-1.0))
		leg += Vector3(pitch+.24*lift,-.38*lift,-pitch+.08*lift)
		spread += side*(.24*(cos(yaw)-1.0)-.09*sin(yaw))
		pose("UpperLeg"+suffix,Vector3(leg.x,0,spread))
		pose("LowerLeg"+suffix,Vector3(leg.y,0,0))
		pose("Foot"+suffix,Vector3(leg.z,yaw,-spread))
		# Forward projection of the keyed pose. Only the whole model moves vertically.
		var thigh_pose := model.get_bone_pose(model.find_bone("UpperLeg"+suffix))
		var shin_pose := model.get_bone_pose(model.find_bone("LowerLeg"+suffix))
		var foot_pose := model.get_bone_pose(model.find_bone("Foot"+suffix))
		var boot := model.get_bone_pose(hips)*thigh_pose*shin_pose*foot_pose
		for z: float in [-.19,-.12,0,.06]:
			var sole := boot*Vector3(0,-.085,z)
			if stair > 0.0:
				var point := flight.to_local(Vector3(global_position.x,visual_y,global_position.z)+model.global_basis*sole)
				var u := point.x/flight.depth
				var i := floori(u)
				var top := lerpf(flight.level(i),flight.level(i+1),smoothstep(.57+.25*retreat,1.0,u-i))
				clearance = maxf(clearance,top-point.y)
			else:
				clearance = maxf(clearance,-sole.y)
		if body_health.inv.active_slot != "":
			weapon_arm(side,suffix,body_health.inv.active_slot == Inventory.PRIMARY)
			continue
		var pump := side*cos(beat-.15)*stride*travel.z
		var arm := pump*(.39+.25*sprint)-.08-.12*sprint+.12*stop_load
		arm = lerpf(arm,-.18+.1*pump,hurt*grounded)
		arm += .15*side*bias*pain
		var elbow := .17+.25*stride+1.02*sprint-.08*pump
		elbow += .48*hurt*grounded
		var shoulder := Vector3(lerpf(arm,.50+side*.17+.05*side*swing+.04*sin(breath),arm_guard),side*(.24*arm_guard+.14*sprint),side*(.105+.04*arm_guard+.065*sprint))
		shoulder.z += side*.23*pain*(1.0-hurt)*(1.0-guard)
		shoulder = shoulder.lerp(Vector3(.14+side*.21,0,side*1.22),airborne)
		shoulder = shoulder.lerp(Vector3(.55,0,side*.44),landing)
		pose("UpperArm"+suffix,shoulder)
		elbow = lerpf(elbow,.46,airborne)
		pose("LowerArm"+suffix,Vector3(lerpf(elbow,1.97-side*.18-.045*side*swing,arm_guard),0,-side*(.27*arm_guard+.13*sprint)))
		pose("Hand"+suffix,Vector3(.06+.16*arm_guard,0,0))

	var desired := clearance*(1.0-airborne)
	root_offset = maxf(desired,lerpf(root_offset,desired,1.0-exp(-delta*(12.0+10.0*retreat))))
	model.position.y += root_offset

# Solve both arms in chest space so the support hand follows the same weapon.
func weapon_arm(side:int,suffix:String,long_gun:bool) -> void:
	var chest := model.get_bone_global_pose(model.find_bone("Chest")).basis
	var resting := Basis.from_euler(Vector3(-.27-.22*sprint,-.67 if long_gun else -.22,0))
	var aim := resting.slerp(chest.inverse(),arm_guard)
	aim *= Basis(Vector3.RIGHT,gunplay.kick*.14-gunplay.reload_pose*.66)
	var grip := Vector3(-.135,-.012,-.355).lerp(Vector3(-.105,.15,-.405),arm_guard)
	if not long_gun:
		grip = Vector3(-.06,-.035,-.38).lerp(Vector3(-.012,.188,-.526),arm_guard)
	grip += Vector3(0,.035,.055)*gunplay.kick + Vector3(0,-.135,.06)*gunplay.reload_pose
	var hand := aim*Basis(Vector3.RIGHT,ItemModels.GRIP_ANGLE)
	if side==1:
		grip += aim*(Vector3(.016,.04,-.266) if long_gun else Vector3(.044,-.018,.012))
		if gunplay.reload_left>0:
			var phase_reload:float = 1.0-gunplay.reload_left/gunplay.weapon.data.reload_time
			var socket := grip+aim*Vector3(0,-.097,.14 if long_gun else 0.0)
			var pouch := Vector3(.19,-.26,-.18)
			grip = grip.lerp(socket.lerp(pouch,smoothstep(.1,.98,gunplay.reload_pose)),smoothstep(0,.15,minf(phase_reload,1-phase_reload)))
		hand = aim*Basis(Vector3.RIGHT,1.55)*Basis(Vector3.DOWN,1.35)
	var wrist := grip-hand*ItemModels.PALM
	var upper := model.find_bone("UpperArm"+suffix)
	var lower := model.find_bone("LowerArm"+suffix)
	var palm := model.find_bone("Hand"+suffix)
	var reach := wrist-model.get_bone_rest(upper).origin
	var a := model.get_bone_rest(lower).origin.length()
	var b := model.get_bone_rest(palm).origin.length()
	var d := clampf(reach.length(),absf(a-b)+.001,a+b-.001)
	var axis := reach.normalized()
	var bend := Vector3(side*.68,-1,.18).slide(axis).normalized()
	var along := (a*a-b*b+d*d)/(2*d)
	var elbow := axis*along+bend*sqrt(maxf(0,a*a-along*along))
	var shoulder := Quaternion(Vector3.DOWN,elbow.normalized())
	var forearm := Quaternion(Vector3.DOWN,(axis*d-elbow).normalized())
	blend_arm(upper,shoulder)
	blend_arm(lower,shoulder.inverse()*forearm)
	blend_arm(palm,forearm.inverse()*hand.get_rotation_quaternion())

func blend_arm(index:int,target:Quaternion) -> void:
	var current := model.get_bone_pose_rotation(index)
	model.set_bone_pose_rotation(index,current.slerp(target,upper_blend))

func pose(label: String, angles: Vector3) -> void:
	var index := model.find_bone(label)
	var target := Quaternion.from_euler(angles)
	if label.begins_with("UpperLeg") or label.begins_with("LowerLeg") or label.begins_with("Foot"):
		model.set_bone_pose_rotation(index,target)
	else:
		var current := model.get_bone_pose_rotation(index)
		model.set_bone_pose_rotation(index,current.slerp(target,upper_blend))













