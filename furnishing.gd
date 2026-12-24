extends StaticBody3D

# IDs 0–3 are also used by the original shelter saves.
const NAMES := ["Ящик", "Кровать", "Светильник", "Клумба", "Верстак", "Стеллаж"]
const COSTS := [2, 2, 1, 1, 3, 2]
const SIZES := [Vector2i.ONE, Vector2i(1,2), Vector2i.ONE, Vector2i(2,1), Vector2i(2,1), Vector2i(2,1)]
const HEIGHTS := [.88,.67,2.1,.85,1.04,1.55]
const WORKBENCH := 4
const STORAGE := [0,5]
var tint: StandardMaterial3D

func part(p: Vector3, size: Vector3, color: String) -> void:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	if tint:
		mesh.material = tint
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mesh.material = mat
	piece.mesh = mesh
	piece.position = p
	add_child(piece)

func _init(kind: int, preview := false) -> void:
	if preview:
		tint = StandardMaterial3D.new()
		tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tint.no_depth_test = true
		tint.render_priority = 4
	else:
		var shape := BoxShape3D.new()
		var cells: Vector2i = SIZES[kind]
		shape.size = Vector3(cells.x-.1,HEIGHTS[kind],cells.y-.1)
		if kind == 2: shape.size = Vector3(.48,2.1,.48)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position.y = shape.size.y*.5
		add_child(collider)
		if kind in STORAGE: add_to_group("loot_crates")
	match kind:
		0:
			part(Vector3(0,.43,0),Vector3(.88,.84,.88),"ad7745")
			for s in [-.31,.31]:
				part(Vector3(s,.44,0),Vector3(.09,.88,.91),"543e31")
				part(Vector3(0,.44+s,0),Vector3(.91,.08,.91),"ce995f")
			part(Vector3(0,.7,.46),Vector3(.16,.2,.04),"344349")
		1:
			part(Vector3(0,.22,0),Vector3(.9,.36,1.92),"39484d")
			part(Vector3(0,.49,0),Vector3(.89,.18,1.9),"d6cfb6")
			part(Vector3(0,.58,.29),Vector3(.91,.14,1.32),"498780")
			part(Vector3(0,.64,-.67),Vector3(.68,.15,.36),"fff1d6")
			part(Vector3(0,.66,.68),Vector3(.91,.02,.12),"dea958")
		2:
			part(Vector3(0,.07,0),Vector3(.52,.14,.52),"293339")
			part(Vector3(0,.92,0),Vector3(.085,1.65,.085),"323d40")
			part(Vector3(0,1.85,0),Vector3(.5,.48,.5),"ffdb85")
			part(Vector3(0,2.1,0),Vector3(.58,.08,.58),"343d42")
			if not preview:
				var light := OmniLight3D.new()
				light.position = Vector3(0,1.85,0)
				light.light_color = Color("ffb14d")
				light.light_energy = 7
				light.omni_range = 5
				add_child(light)
		3:
			part(Vector3(0,.23,0),Vector3(1.88,.46,.86),"984f35")
			part(Vector3(0,.47,0),Vector3(1.8,.04,.8),"47352c")
			for j in 8:
				var p := Vector3(-.66+(j%4)*.44,.63,-.19+floorf(j/4.0)*.38)
				part(p,Vector3(.32,.28,.32),"53804b")
				part(p+Vector3.UP*.2,Vector3(.18,.15,.18),"ffb14a" if j%3 else "de6147")
		4,5:
			for x in [-.85,.85]:
				for z in [-.36,.36]:
					part(Vector3(x,HEIGHTS[kind]*.5,z),Vector3(.095,HEIGHTS[kind],.095),"324149")
			if kind == 4:
				part(Vector3(0,.99,0),Vector3(1.94,.13,.92),"ba8752")
				part(Vector3(-.53,.66,0),Vector3(.75,.51,.79),"576669")
				for y in [.56,.8]:
					part(Vector3(-.53,y,.41),Vector3(.36,.05,.05),"232f33")
				part(Vector3(.53,1.15,.28),Vector3(.32,.2,.34),"456681")
				part(Vector3(.53,1.28,.28),Vector3(.46,.07,.35),"929ca2")
			else:
				for y in [.12,.82,1.52]:
					part(Vector3(0,y,0),Vector3(1.9,.08,.85),"7b8f94")
				for j in 3:
					part(Vector3(-.53+j*.52,.37,0),Vector3(.49,.4,.67),"ad784b")
				part(Vector3(-.3,1.07,0),Vector3(.92,.42,.64),"748355")
				part(Vector3(-.3,1.07,.33),Vector3(.36,.13,.02),"d2c49f")
