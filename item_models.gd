extends RefCounted

# One surface per item, in metres. Worn pieces use the mannequin's rest skeleton.
const COLORS := {
	"coat":"667856","parka":"c26536","cargo":"88825b","pants":"476789",
	"cap":"586946","boots":"75482f","vest":"414b50","pack":"986239"
}
const BLACK := "25292b"
const WEB := "493c30"
const BRASS := "d4a565"
const WHITE := "efe5c8"
const RED := "bd3f35"
const SIDES := 16
var rig:Skeleton3D
var surface:SurfaceTool
var bone_id := 0
var frame := Transform3D.IDENTITY
var cache := {}
var worn := {}
var skin:Skin
var has_pack := false

func _init(skeleton:Skeleton3D) -> void:
	rig = skeleton
	skin = rig.create_skin_from_rest_transforms()

func dress(gear:Dictionary,active_slot:="") -> void:
	has_pack = gear.has("Рюкзак")
	for slot in worn.keys():
		if not gear.has(slot):
			worn[slot].hide()
			worn[slot].queue_free()
			worn.erase(slot)
	for slot in gear:
		var kind:String = gear[slot].kind
		var mesh := model(kind,true,slot==active_slot,gear[slot].has("mag") and not gear[slot].mag)
		if worn.has(slot):
			if worn[slot].mesh != mesh: worn[slot].mesh = mesh
			continue
		var part := MeshInstance3D.new()
		part.name = kind
		part.mesh = mesh
		part.skeleton = NodePath("..")
		part.skin = skin
		rig.add_child(part)
		worn[slot] = part

func reload_frame(item:Dictionary,in_hand:bool) -> void:
	var part:MeshInstance3D = worn.get(item.data.slot)
	if not part: return
	var mesh := model(item.kind,true,true,in_hand or not item.mag,in_hand)
	if part.mesh!=mesh: part.mesh = mesh

func model(kind:String,equipped:=false,held:=false,detached:=false,in_hand:=false) -> ArrayMesh:
	var key := kind+("_worn" if equipped else "_ground")
	if held: key = kind+"_held"
	elif equipped and kind=="carbine" and has_pack: key += "_pack"
	if in_hand: key += "_reload"
	elif detached: key += "_empty"
	if cache.has(key): return cache[key]
	surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	frame = Transform3D.IDENTITY
	bone_id = -1
	if held:
		bind_to("Hand_R")
		var grip := Vector3(-.153,-.075,0) if kind=="carbine" else Vector3(-.061,-.069,0)
		var rotation := Basis(Vector3.RIGHT,-GRIP_ANGLE)*Basis(Vector3.UP,PI*.5)
		frame *= Transform3D(rotation,PALM-rotation*grip)
		weapon(kind,detached)
		if in_hand:
			bind_to("Hand_L")
			frame.origin += PALM
			frame.basis = Basis(Vector3.RIGHT,-1.55)
			var width := .078 if kind=="carbine" else .042
			panel(0,0,0,width,.135,.047,"404749")
			panel(0,-.068,0,width+.01,.015,.051,BLACK)
	elif equipped: outfit(kind,detached)
	else: ground(kind,detached)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = .87
	surface.set_material(mat)
	surface.generate_normals()
	surface.index()
	var mesh := surface.commit()
	mesh.resource_name = key
	cache[key] = mesh
	return mesh

func bind_to(label:String) -> void:
	bone_id = rig.find_bone(label)
	frame = rig.get_bone_global_rest(bone_id)

func tri(a:Vector3,b:Vector3,c:Vector3,tint:String) -> void:
	surface.set_color(Color(tint))
	if bone_id>=0:
		surface.set_bones(PackedInt32Array([bone_id,0,0,0]))
		surface.set_weights(PackedFloat32Array([1,0,0,0]))
	for v:Vector3 in [a,b,c]: surface.add_vertex(frame*v)

# Rings in ascending order: height, lateral radius, depth radius, optional z offset.
func shell(rows:Array,tint:String,p:=Vector3.ZERO,power:=.82) -> void:
	var last := PackedVector3Array()
	for row in rows:
		var center := p+Vector3(0,row[0],row[3] if row.size()>3 else 0.0)
		var ring := PackedVector3Array()
		for i in SIDES:
			var u := cos(TAU*i/SIDES)
			var v := sin(TAU*i/SIDES)
			ring.append(center+Vector3(signf(u)*pow(absf(u),power)*row[1],0,signf(v)*pow(absf(v),power)*row[2]))
		for i in SIDES:
			var j := (i+1)%SIDES
			if last.is_empty(): tri(center,ring[j],ring[i],tint)
			else:
				tri(last[i],last[j],ring[j],tint)
				tri(last[i],ring[j],ring[i],tint)
			if row==rows.back(): tri(center,ring[i],ring[j],tint)
		last = ring

func panel(x:float,y:float,z:float,w:float,h:float,d:float,tint:String,angle:=0.0) -> void:
	var old := frame
	frame *= Transform3D(Basis(Vector3.BACK,angle),Vector3(x,y,z))
	var edge := minf(.009,minf(w,minf(h,d))*.22)
	shell([[-h*.5,w*.5-edge,d*.5-edge],[-h*.5+edge,w*.5,d*.5],
		[h*.5-edge,w*.5,d*.5],[h*.5,w*.5-edge,d*.5-edge]],tint,Vector3.ZERO,.24)
	frame = old

func beanie() -> void:
	shell([[0,.108,.12],[.046,.111,.123],[.101,.087,.099],[.133,.046,.054],[.14,.014,.016]],COLORS.cap)
	shell([[-.018,.113,.124],[.024,.114,.125],[.03,.107,.119]],"394c37")
	panel(0,.002,-.126,.045,.026,.005,BRASS)

func boot() -> void:
	shell([[-.088,.067,.135,-.066],[-.066,.072,.14,-.066]],BLACK,Vector3.ZERO,.58)
	shell([[-.066,.072,.139,-.066],[-.036,.072,.135,-.064],[-.017,.067,.115,-.038],
		[.016,.066,.071],[.093,.07,.078]],COLORS.boots,Vector3.ZERO,.66)
	shell([[.077,.074,.081],[.109,.075,.082]],WEB)
	for i in 4: panel(0,.001+i*.02,-.079,.069,.008,.015,BRASS)

func backpack() -> void:
	panel(0,.213,0,.116,.062,.032,WEB)
	panel(0,0,0,.339,.425,.168,COLORS.pack)
	panel(0,.116,.085,.35,.17,.058,"b77e47")
	panel(0,-.091,.101,.272,.176,.083,"81512e")
	panel(0,-.044,.144,.23,.012,.008,BLACK)
	for s in [-1,1]:
		panel(s*.105,.103,.118,.029,.194,.018,WEB)
		panel(s*.105,.047,.132,.039,.038,.011,BRASS)
		panel(s*.181,-.078,0,.062,.18,.115,WEB)

func armor() -> void:
	panel(0,0,0,.33,.29,.063,COLORS.vest)
	panel(0,.04,-.033,.246,.154,.033,"566268")
	for s in [-1,1]:
		panel(s*.097,.166,0,.064,.108,.052,BLACK)
		panel(s*.097,.138,-.032,.066,.026,.015,"788081")
	for i in 3:
		var x := (i-1)*.083
		panel(x,-.066,-.059,.077,.132,.056,"323c40")
		panel(x,-.03,-.089,.078,.045,.011,"596568")

const GRIP_ANGLE := 1.12
const PALM := Vector3(0,-.085,0)

func weapon(kind:String,detached:bool) -> void:
	if kind=="carbine":
		panel(-.33,-.025,0,.29,.108,.054,"81482c",.09)
		panel(-.065,0,0,.29,.081,.06,BLACK)
		panel(.158,0,0,.205,.062,.052,"965331")
		panel(.36,.018,0,.24,.026,.027,"41474b")
		panel(.44,.04,0,.018,.046,.024,BLACK)
		if not detached: panel(-.018,-.084,0,.085,.102,.044,"40464a",.12)
		panel(-.153,-.075,0,.048,.104,.046,WEB,-.3)
	else:
		panel(0,0,0,.212,.056,.039,"434b52")
		panel(-.061,-.069,0,.065,.117,.041,WEB,-.18)
		panel(-.061,-.067,.022,.045,.084,.006,"985332",-.18)
		if not detached: panel(-.072,-.129,0,.068,.014,.044,BLACK,-.18)

func outfit(kind:String,detached:bool) -> void:
	var fabric:String = COLORS.get(kind,BLACK)
	match kind:
		"carbine":
			bind_to("Chest")
			var mount := Vector3(.06,-.072,.411) if has_pack else Vector3(0,-.072,.182)
			frame *= Transform3D(Basis(Vector3.BACK,1.16),mount)
			weapon(kind,detached)
		"pistol":
			bind_to("UpperLeg_R")
			frame *= Transform3D(Basis(Vector3.UP,-PI*.5)*Basis(Vector3.BACK,-1.25),Vector3(-.124,-.145,-.045))
			weapon(kind,detached)
		"cap":
			bind_to("Head")
			frame.origin += Vector3(0,.133,-.008)
			beanie()
		"boots":
			for side in ["_L","_R"]:
				bind_to("Foot"+side)
				boot()
		"vest":
			bind_to("Chest")
			frame.origin += Vector3(0,.05,-.143)
			armor()
			for s in [-1,1]:
				panel(s*.103,.191,.135,.063,.04,.274,BLACK)
			panel(0,.01,.281,.32,.288,.057,COLORS.vest)
			bind_to("Spine")
			shell([[.104,.176,.143],[.163,.178,.147]],BLACK)
		"pack":
			bind_to("Chest")
			frame.origin += Vector3(0,.027,.232)
			backpack()
			for s in [-1,1]:
				panel(s*.134,.186,-.211,.049,.041,.321,WEB)
				panel(s*.134,.076,-.342,.045,.215,.039,WEB)
		"parka","coat":
			bind_to("Spine")
			shell([[-.057,.19,.14],[.02,.175,.13],[.132,.166,.122],[.204,.171,.128]],fabric)
			shell([[-.065,.191,.141],[-.032,.19,.142]],WEB)
			panel(0,.085,-.126,.013,.234,.012,BLACK)
			bind_to("Chest")
			shell([[-.042,.165,.125],[.046,.18,.134],[.134,.208,.15],[.207,.19,.128],[.247,.146,.106],[.27,.085,.083]],fabric)
			shell([[.237,.128,.109],[.295,.095,.093]],WHITE if kind=="parka" else WEB)
			panel(0,.079,-.145,.015,.19,.022,BLACK)
			panel(0,.199,-.133,.015,.069,.012,BLACK)
			for s in [-1,1]:
				panel(s*.089,.096,-.143,.1,.087,.022,fabric)
				panel(s*.089,.124,-.16,.105,.035,.016,WEB)
				var side := "_L" if s==1 else "_R"
				bind_to("UpperArm"+side)
				shell([[-.311,.061,.063],[-.209,.069,.074],[-.078,.091,.095],[.017,.089,.088],[.069,.059,.057],[.078,.024,.023]],fabric)
				if kind=="parka": shell([[-.166,.084,.088],[-.132,.087,.09]],WHITE)
				bind_to("LowerArm"+side)
				shell([[-.25,.047,.054],[-.112,.065,.071],[-.023,.068,.071],[.036,.056,.056]],fabric)
				shell([[-.265,.045,.051],[-.223,.051,.059]],WEB)
		"pants","cargo":
			bind_to("Hips")
			shell([[-.096,.099,.088],[-.041,.176,.124],[.018,.181,.13],[.078,.165,.116]],fabric)
			shell([[.04,.179,.131],[.08,.171,.123]],WEB)
			for s in [-1,1]:
				var side := "_L" if s==1 else "_R"
				bind_to("UpperLeg"+side)
				shell([[-.45,.073,.078],[-.321,.081,.089],[-.153,.094,.105],[-.062,.098,.113],[.023,.085,.094]],fabric)
				if kind=="cargo":
					panel(s*.091,-.244,0,.05,.142,.146,"716b49")
					panel(s*.117,-.195,0,.018,.049,.147,fabric)
				bind_to("LowerLeg"+side)
				shell([[-.39,.057,.062],[-.256,.068,.075],[-.116,.081,.092,.008],[.02,.075,.079]],fabric)
				shell([[-.399,.06,.064],[-.361,.063,.068]],"393e37" if kind=="cargo" else "354f69")


func ground(kind:String,detached:bool) -> void:
	var fabric:String = COLORS.get(kind,WHITE)
	match kind:
		"cloth","leather":
			for i in 3:
				panel(0,.019+i*.038,i*.012,.28,.036,.19,"d2c2a1" if kind=="cloth" else "995a37")
			panel(0,.118,.012,.045,.01,.22,WEB)
		"metal":
			for i in 3:
				panel(0,.025+i*.048,i*.022,.28,.045,.13,"819298")
		"cord":
			for i in 5:
				panel(-.08+i*.04,.035,0,.036,.07,.21,"dcb455")
			panel(0,.076,0,.2,.015,.04,WEB)
		"antiseptic":
			panel(0,.075,0,.115,.15,.095,"4ab7ab")
			panel(0,.17,0,.066,.04,.065,WHITE)
			panel(0,.076,0,.117,.05,.098,WHITE)
		"mag_carbine","mag_pistol":
			var large := kind=="mag_carbine"
			var w := .086 if large else .048
			var length := .166 if large else .128
			panel(0,.022,0,w,.044,length,"404749")
			panel(0,.022,length*.48,w+.012,.052,.018,BLACK)
			for x in [-.23,.23]: panel(x*w,.045,0,.007,.005,length*.72,BLACK)
			panel(0,.046,-length*.32,w,.006,.014,"819557" if large else "5987ac")
		"ammo_carbine","ammo_pistol":
			var long_round := kind=="ammo_carbine"
			var tint := "647644" if long_round else "476d91"
			var depth := .125 if long_round else .085
			panel(0,.04,0,.18,.08,depth,tint)
			panel(0,.081,0,.105,.005,depth*.75,WHITE)
			for i in [-1,0,1]:
				panel(i*.025,.085,0,.012,.004,depth*.55,WEB)
		"carbine","pistol":
			frame = Transform3D(Basis(Vector3.RIGHT,-PI*.5),Vector3(0,.031,0))
			weapon(kind,detached)
		"cap":
			frame.origin.y = .018
			beanie()
		"boots":
			for s in [-1,1]:
				frame = Transform3D(Basis(Vector3.UP,s*-.13),Vector3(s*.091,.088,.065))
				boot()
		"pack":
			frame = Transform3D(Basis(Vector3.RIGHT,-PI*.5),Vector3(0,.085,0))
			backpack()
		"vest":
			frame = Transform3D(Basis(Vector3.RIGHT,PI*.5),Vector3(0,.033,0))
			armor()
		"pants","cargo":
			panel(0,.028,0,.293,.056,.284,fabric)
			panel(0,.076,-.018,.306,.053,.254,fabric)
			panel(0,.102,-.12,.31,.019,.039,WEB)
			panel(0,.114,-.12,.06,.011,.037,BRASS)
			for s in [-1,1]:
				panel(s*.084,.105,-.025,.107,.015,.099,"746e4a" if kind=="cargo" else "354f69")
				panel(s*.084,.115,-.055,.11,.012,.033,fabric)
		"coat","parka":
			panel(0,.048,0,.318,.096,.309,fabric)
			panel(0,.099,0,.014,.009,.296,BLACK)
			for s in [-1,1]:
				panel(s*.109,.114,.013,.091,.061,.253,fabric,-s*.07)
				panel(s*.109,.119,.118,.092,.062,.042,WEB)
				if kind=="parka": panel(s*.109,.118,-.038,.094,.062,.028,WHITE)
			shell([[0,.08,.045],[.036,.091,.051]],WHITE if kind=="parka" else WEB,Vector3(0,.097,-.12))
			shell([[0,.067,.035],[.005,.067,.035]],BLACK,Vector3(0,.133,-.12))
		"kit":
			panel(0,.055,0,.302,.11,.221,RED)
			panel(0,.059,0,.307,.014,.226,WEB)
			panel(0,.112,0,.142,.007,.04,WHITE)
			panel(0,.113,0,.04,.008,.14,WHITE)
			panel(0,.065,-.129,.114,.033,.044,BLACK)
		"wrap":
			shell([[0,.075,.075],[.08,.075,.075]],WHITE,Vector3.ZERO,1)
			shell([[.08,.031,.031],[.081,.031,.031]],WEB,Vector3.ZERO,1)
			panel(.091,.007,.034,.107,.014,.079,WHITE)
		"pills":
			shell([[0,.047,.047],[.113,.047,.047],[.133,.036,.036]],"ae5022",Vector3.ZERO,1)
			shell([[.027,.048,.048],[.095,.048,.048]],WHITE,Vector3.ZERO,1)
			shell([[.127,.049,.049],[.162,.049,.049]],"478599",Vector3.ZERO,1)
			panel(0,.164,0,.058,.005,.013,WHITE)
			panel(0,.164,0,.013,.005,.058,WHITE)
		"splint":
			for s in [-1,1]: panel(.039*s,.025,0,.061,.036,.468,BRASS)
			for z in [-.154,0,.154]: panel(0,.026,z,.154,.052,.061,WHITE)

