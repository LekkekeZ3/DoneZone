# Rebuild with Godot --headless --script build_mannequin.gd
extends SceneTree

const IVORY := Color("efd4af")
const DARK := Color("b19679")
const SIDES := 24
var rig := Skeleton3D.new()
var surface := SurfaceTool.new()
var index := 0
var center := Vector3.ZERO

func bone(label: String, parent: String, x: float, y: float) -> void:
	index = rig.get_bone_count()
	rig.add_bone(label)
	center = Vector3(x,y,0)
	var offset := center
	if parent != "":
		var p := rig.find_bone(parent)
		rig.set_bone_parent(index,p)
		offset -= rig.get_bone_global_rest(p).origin
	rig.set_bone_rest(index,Transform3D(Basis.IDENTITY,offset))
	rig.reset_bone_pose(index)

func triangle(a: Vector3,b: Vector3,c: Vector3,color: Color) -> void:
	for point: Vector3 in [a,b,c]:
		surface.set_color(color)
		surface.set_bones(PackedInt32Array([index,0,0,0]))
		surface.set_weights(PackedFloat32Array([1,0,0,0]))
		surface.add_vertex(center+point)

# Cross sections in local bone space: height, half-width, half-depth, depth offset.
func shell(rows: Array, color := IVORY, x := 0.0, roundness := 1.0) -> void:
	var previous: Array[Vector3] = []
	for row in rows:
		var ring: Array[Vector3] = []
		var pivot := Vector3(x,row[0],row[3] if row.size()>3 else 0.0)
		for i in SIDES:
			var a := TAU*i/SIDES
			var u := cos(a)
			var v := sin(a)
			ring.append(pivot+Vector3(row[1]*signf(u)*pow(absf(u),roundness),0,row[2]*signf(v)*pow(absf(v),roundness)))
		for i in SIDES:
			var j := (i+1)%SIDES
			if previous.is_empty():
				triangle(pivot,ring[j],ring[i],color)
			else:
				triangle(previous[i],previous[j],ring[j],color)
				triangle(previous[i],ring[j],ring[i],color)
			if row == rows.back():
				triangle(pivot,ring[i],ring[j],color)
		previous = ring

func joint(r: float) -> void:
	var rings := []
	for i in range(-5,6):
		var angle := i*PI/11
		rings.append([r*sin(angle),r*cos(angle),r*cos(angle)])
	shell(rings,DARK)

func torso() -> void:
	bone("Hips","",0,.94)
	shell([[-.092,.042,.056],[-.074,.095,.085],[-.036,.15,.113],[.005,.168,.117],[.055,.16,.107],[.073,.142,.094],[.077,.125,.085]])
	bone("Spine","Hips",0,1.015)
	joint(.089)
	shell([[.003,.117,.086],[.012,.133,.096],[.066,.128,.09],[.145,.136,.096],[.168,.126,.091]],IVORY,0,.84)
	bone("Chest","Spine",0,1.19)
	joint(.098)
	shell([[-.018,.117,.083],[-.012,.137,.096],[.046,.151,.108],[.118,.179,.124,-.006],[.163,.184,.122,-.004],[.214,.172,.102],[.237,.148,.085],[.256,.102,.069],[.269,.064,.06]],IVORY,0,.82)
	bone("Neck","Chest",0,1.477)
	shell([[-.032,.063,.065],[.007,.06,.062],[.057,.055,.057,-.009]],DARK)
	bone("Head","Neck",0,1.535)
	shell([[-.023,.031,.047,-.045],[-.012,.056,.072,-.033],[.029,.075,.09,-.02],[.102,.094,.108,-.011],[.143,.096,.109,-.006],[.182,.088,.101,-.004],[.214,.071,.085],[.24,.043,.053],[.25,.017,.021],[.251,.003,.004]])

func limbs(s: int, suffix: String) -> void:
	bone("UpperArm"+suffix,"Chest",s*.208,1.387)
	joint(.056)
	shell([[-.277,.037,.04],[-.264,.046,.048],[-.195,.049,.054],[-.124,.059,.067],[-.056,.073,.076],[-.01,.073,.074],[.029,.064,.067],[.052,.045,.045],[.064,.016,.018]])
	bone("LowerArm"+suffix,"UpperArm"+suffix,s*.208,1.095)
	joint(.041)
	shell([[-.258,.027,.035],[-.246,.032,.039],[-.17,.039,.045],[-.084,.053,.058],[-.036,.051,.054],[-.015,.042,.046]])
	bone("Hand"+suffix,"LowerArm"+suffix,s*.208,.82)
	joint(.032)
	shell([[-.163,.009,.023,-.009],[-.152,.014,.04,-.005],[-.094,.021,.049],[-.068,.026,.051],[-.024,.024,.039],[-.012,.021,.031]])
	shell([[-.107,.008,.01,-.066],[-.086,.014,.016,-.058],[-.05,.017,.019,-.036],[-.033,.01,.012,-.025]],IVORY,-s*.014)
	bone("UpperLeg"+suffix,"Hips",s*.094,.936)
	joint(.071)
	shell([[-.408,.047,.051],[-.397,.058,.066],[-.31,.064,.071],[-.176,.079,.091],[-.088,.087,.096],[-.053,.085,.092],[-.024,.073,.079],[0,.045,.05]])
	bone("LowerLeg"+suffix,"UpperLeg"+suffix,s*.094,.505)
	joint(.052)
	shell([[-.396,.035,.041],[-.384,.041,.045],[-.298,.043,.049,.004],[-.153,.063,.071,.012],[-.095,.067,.073,.012],[-.036,.062,.066],[-.019,.051,.056]])
	bone("Foot"+suffix,"LowerLeg"+suffix,s*.094,.085)
	joint(.038)
	shell([[-.085,.049,.107,-.064],[-.08,.059,.124,-.066],[-.06,.062,.128,-.067],[-.04,.061,.118,-.058],[-.016,.052,.082,-.024],[-.005,.041,.051,-.002]],IVORY,0,.78)

func _initialize() -> void:
	rig.name = "Skeleton3D"
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	torso()
	limbs(1,"_L")
	limbs(-1,"_R")
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = .66
	surface.generate_normals()
	surface.index()
	surface.set_material(material)
	var body := MeshInstance3D.new()
	body.name = "Mannequin"
	body.mesh = surface.commit()
	rig.add_child(body)
	body.owner = rig
	body.skeleton = NodePath("..")
	body.skin = rig.create_skin_from_rest_transforms()
	var scene := PackedScene.new()
	scene.pack(rig)
	print(rig.get_bone_count()," bones ",body.mesh.get_aabb())
	var result := ResourceSaver.save(scene,"res://mannequin.scn",ResourceSaver.FLAG_COMPRESS)
	rig.free()
	quit(result)


