extends Node3D

# Local +X points uphill. The origin is at the bottom edge of the first riser.
@export_range(.08,.30,.01) var rise := .18
@export_range(.3,.9,.01) var depth := .4
@export var count := 7
@export var width := 1.95
@export var landing := 1.15
@export var tint := Color("75848a")

func _ready() -> void:
	add_to_group("stairs")
	for i in count:
		var h := rise*(i+1)
		var x := depth*(i+.5)
		box(Vector3(x,h*.5,0),Vector3(depth,h,width),tint)
		box(Vector3(x-depth*.5+.032,h+.001,0),Vector3(.048,.002,width-.06),tint.lightened(.42))
	box(Vector3(depth*count+landing*.5,rise*count*.5,0),Vector3(landing,rise*count,width),tint)

	# A solid wedge avoids catching the rounded edge of the player cylinder.
	var hull := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for z in [-width*.5,width*.5]:
		points.append(Vector3(-depth*.5-.12*depth/rise,-.12,z))
		points.append(Vector3(depth*(count-.5),rise*count,z))
		points.append(Vector3(depth*count+landing,rise*count,z))
		points.append(Vector3(depth*count+landing,-.12,z))
	hull.margin = .002
	hull.points = points
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = hull
	body.add_child(collider)
	add_child(body)

func box(center: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = center
	add_child(part)

func weight(world: Vector3) -> float:
	var p := to_local(world)
	if absf(p.y-body_height(p.x)) > .52:
		return 0
	var entry := smoothstep(-1.0,-.32,p.x)
	var exit := 1.0-smoothstep(depth*(count-1),depth*count+.52,p.x)
	return entry*exit*(1.0-smoothstep(width*.5-.24,width*.5+.02,absf(p.z)))

func level(i: int) -> float:
	return rise*clampi(i+1,0,count)

func body_height(x: float) -> float:
	var u := x/depth-.5
	var i := floori(u)
	return lerpf(level(i),level(i+1),u-i)


