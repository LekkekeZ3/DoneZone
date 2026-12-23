# Rebuild with Godot --headless --script build_dummy.gd
extends SceneTree

const YELLOW := Color("ffe218")
const DARK := Color("191d26")
const STEEL := Color("49505a")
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
	var normal := (c-a).cross(b-a).normalized()
	for point: Vector3 in [a,b,c]:
		surface.set_normal(normal)
		surface.set_color(color)
		surface.set_bones(PackedInt32Array([index,0,0,0]))
		surface.set_weights(PackedFloat32Array([1,0,0,0]))
		surface.add_vertex(center+point)

# Cross sections in local bone space: height, half-width, half-depth, depth offset.
func shell(rows: Array, color := YELLOW, x := 0.0, roundness := 0.64) -> void:
	var previous: Array[Vector3] = []
	for row in rows:
		var ring: Array[Vector3] = []
		var pivot := Vector3(x,row[0],row[3] if row.size()>3 else 0.0)
		for i in 12:
			var a := TAU*i/12
			var u := cos(a)
			var v := sin(a)
			ring.append(pivot+Vector3(row[1]*signf(u)*pow(absf(u),roundness),0,row[2]*signf(v)*pow(absf(v),roundness)))
		for i in 12:
			var j := (i+1)%12
			if previous.is_empty():
				triangle(pivot,ring[j],ring[i],color)
			else:
				triangle(previous[i],previous[j],ring[j],color)
				triangle(previous[i],ring[j],ring[i],color)
			if row == rows.back():
				triangle(pivot,ring[i],ring[j],color)
		previous = ring

func joint(r: float) -> void:
	shell([[-r,r*.28,r*.28],[-r*.65,r*.8,r*.8],[0,r,r],[r*.65,r*.8,r*.8],[r,r*.28,r*.28]],DARK,0,1)

func mark(y: float,z: float,r: float,side := 0) -> void:
	var horizontal := Vector3.RIGHT if side == 0 else Vector3.BACK*side
	var p := Vector3(0,y,z) if side == 0 else Vector3(side*z,y,0)
	for quadrant in [0,2]:
		for i in 8:
			var a: float = quadrant*PI/2+i*PI/16
			var b := a+PI/16
			triangle(p,p+r*(horizontal*cos(a)+Vector3.UP*sin(a)),p+r*(horizontal*cos(b)+Vector3.UP*sin(b)),DARK)

func torso() -> void:
	bone("Hips","",0,.94)
	shell([[-.09,.065,.078],[-.045,.13,.10],[.055,.165,.11],[.08,.14,.085]])
	bone("Spine","Hips",0,1.015)
	joint(.084)
	shell([[.026,.092,.075],[.09,.11,.088],[.16,.11,.088],[.174,.09,.07]])
	mark(.114,-.089,.032)
	bone("Chest","Spine",0,1.19)
	joint(.085)
	shell([[.012,.135,.091],[.044,.165,.114],[.14,.18,.114],[.24,.148,.096],[.267,.125,.075]])
	shell([[.04,.105,.018,-.104],[.075,.129,.024,-.107],[.184,.115,.024,-.107],[.235,.097,.012,-.094]])
	mark(.128,-.132,.047)
	bone("Neck","Chest",0,1.477)
	joint(.059)
	bone("Head","Neck",0,1.535)
	joint(.046)
	shell([[0,.067,.067,-.01],[.032,.094,.097,-.01],[.211,.094,.097,-.01],[.25,.071,.071,-.01]])
	mark(.116,-.108,.039)
	for s in [-1,1]:
		mark(.138,.095,.037,s)

func limbs(s: int, suffix: String) -> void:
	bone("UpperArm"+suffix,"Chest",s*.211,1.387)
	joint(.069)
	shell([[-.249,.048,.052],[-.087,.059,.067],[.023,.069,.075],[.057,.05,.056]],YELLOW,s*.016)
	shell([[-.215,.024,.043],[-.075,.03,.048]],DARK,-s*.032)
	bone("LowerArm"+suffix,"UpperArm"+suffix,s*.229,1.095)
	joint(.052)
	shell([[-.251,.037,.04],[-.105,.056,.056],[-.042,.059,.06]])
	shell([[-.209,.018,.033],[-.073,.023,.04]],DARK,-s*.032)
	shell([[-.26,.048,.049],[-.231,.048,.049]])
	bone("Hand"+suffix,"LowerArm"+suffix,s*.229,.812)
	joint(.034)
	shell([[-.084,.025,.048],[-.022,.028,.04]],DARK)
	for i in 4:
		var z := (i-1.5)*.023
		shell([[-.16+absf(z)*.6,.01,.009,z*1.35],[-.077,.012,.01,z]],DARK)
	shell([[-.106,.013,.012,-.075],[-.041,.016,.018,-.028]],DARK,-s*.018)
	bone("UpperLeg"+suffix,"Hips",s*.099,.936)
	joint(.079)
	shell([[-.382,.056,.067],[-.17,.078,.09],[-.061,.079,.086],[-.026,.063,.071]])
	mark(-.119,-.09,.032)
	bone("LowerLeg"+suffix,"UpperLeg"+suffix,s*.099,.505)
	joint(.061)
	shell([[-.069,.041,.023,-.053],[.004,.052,.025,-.055],[.048,.033,.018,-.05]])
	shell([[-.368,.046,.048],[-.14,.067,.079,.01],[-.054,.058,.06]])
	shell([[-.337,.026,.014,-.044],[-.18,.032,.016,-.059]],DARK)
	shell([[-.37,.054,.056],[-.337,.054,.056]])
	bone("Foot"+suffix,"LowerLeg"+suffix,s*.099,.085)
	joint(.052)
	shell([[-.085,.067,.129,-.061],[-.064,.07,.131,-.061]],STEEL)
	shell([[-.064,.07,.131,-.061],[-.025,.069,.129,-.061],[.016,.054,.071,-.045]])

func _initialize() -> void:
	rig.name = "Skeleton3D"
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	torso()
	limbs(1,"_L")
	limbs(-1,"_R")
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = .36
	surface.set_material(material)
	var body := MeshInstance3D.new()
	body.name = "CrashDummy"
	body.mesh = surface.commit()
	rig.add_child(body)
	body.owner = rig
	body.skeleton = NodePath("..")
	body.skin = rig.create_skin_from_rest_transforms()
	var scene := PackedScene.new()
	scene.pack(rig)
	print(rig.get_bone_count()," bones ",body.mesh.get_aabb())
	var result := ResourceSaver.save(scene,"res://dummy.scn",ResourceSaver.FLAG_COMPRESS)
	rig.free()
	quit(result)

