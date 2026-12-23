extends RefCounted

# Time, pelvis height, torso pitch, thigh/shin pitches per side,
# upper arm pitch, elbow bend, arm spread and head lift (degrees).
const KEYS := [
	[0.0,.90,-12, 24,-19, 18,-18, 18,24,46, 9],
	[.14,.625,-44, 58,-48, 37,-70, 38,18,24, 21],
	[.30,.50,-68, 0,-105, -15,-111, 21,55,33, 22],
	[.39,.31,-83, -56,-109, -55,-114, 59,29,34, 9],
	[.47,.145,-90, -88,-100, -86,-105, 78,21,32, 3],
	[.57,.165,-86, -85,-98, -87,-98, 74,28,30, 4],
	[.73,.142,-90, -89,-96, -88,-100, 79,22,33, 2],
	[1.20,.142,-90, -89,-96, -88,-100, 79,22,33, 2],
	[1.53,.208,-78, -74,-109, -78,-105, -45,120,36, 24],
	[1.91,.438,-62, -37,-122, -36,-124, -13,24,12, 25],
	[2.09,.515,-55, 19,-106, -22,-122, -6,33,13,22],
	[2.26,.603,-38, 77,-17, -17,-116, 10,35,12, 20],
	[2.62,.745,-30, 50,-28, 8,-79, 32,34,13, 17],
	[3.01,.92,-8, 11,-9, 4,-16, -8,14,7, 6],
	[3.26,.934,0, 6,-6, 6,-6, -5,10,6, 0]
]
const END := 3.26
const PRONE := .73

static func rotate(rig: Skeleton3D, label: String, x: float, y:=0.0, z:=0.0) -> void:
	rig.set_bone_pose_rotation(rig.find_bone(label),Quaternion.from_euler(Vector3(x,y,z)*(PI/180.0)))

static func apply(rig: Skeleton3D, time: float) -> void:
	var i := 0
	while i < KEYS.size()-2 and time > KEYS[i+1][0]:
		i += 1
	var u := smoothstep(KEYS[i][0],KEYS[i+1][0],time)
	var k: Array[float] = []
	for j in KEYS[i].size():
		k.append(lerpf(KEYS[i][j],KEYS[i+1][j],u))
	var pitch := k[2]
	var flat := smoothstep(.3,.55,time)*(1.0-smoothstep(1.2,1.8,time))
	rig.set_bone_pose_position(0,Vector3(0,k[1],0))
	rotate(rig,"Hips",pitch)
	rotate(rig,"Spine",0)
	rotate(rig,"Chest",0)
	rotate(rig,"Head",k[10],55*flat)
	for side: int in [-1,1]:
		var suffix := "_L" if side==1 else "_R"
		var j := 3 if side==1 else 5
		var thigh := k[j]
		var shin := k[j+1]
		rotate(rig,"UpperLeg"+suffix,thigh-pitch,0,side*(2+6*flat))
		rotate(rig,"LowerLeg"+suffix,shin-thigh)
		rotate(rig,"Foot"+suffix,-shin-125*smoothstep(45,99,-shin))
		rotate(rig,"UpperArm"+suffix,k[7]-pitch,0,side*k[9])
		rotate(rig,"LowerArm"+suffix,k[8])
		rotate(rig,"Hand"+suffix,78*smoothstep(1.58,1.87,time)*(1.0-smoothstep(1.95,2.25,time)))

