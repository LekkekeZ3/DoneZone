extends RefCounted

static func draw(canvas: CanvasItem, kind: String, center: Vector2) -> void:
	var ivory := Color("eee4cb")
	match kind:
		"cloth","leather","metal":
			var tint: Color = {"cloth":ivory,"leather":Color("c58153"),"metal":Color("97afbf")}[kind]
			for i in 3:
				var p := center + Vector2(-15+i*2,3-i*6)
				canvas.draw_rect(Rect2(p,Vector2(26,8)),tint.darkened(.17*(2-i)))
				canvas.draw_line(p,p+Vector2(26,0),tint.lightened(.4),1)
			if kind!="metal": canvas.draw_rect(Rect2(center+Vector2(-3,-9),Vector2(6,20)),Color("856144"))
		"cord":
			for i in 4:
				canvas.draw_arc(center+Vector2(i*3-5,0),9,0,TAU,24,Color("f2bc64"),2,true)
			canvas.draw_line(center+Vector2(5,7),center+Vector2(16,11),ivory,2)
		"antiseptic":
			canvas.draw_rect(Rect2(center+Vector2(-5,-12),Vector2(10,5)),ivory)
			canvas.draw_rect(Rect2(center+Vector2(-8,-7),Vector2(16,18)),Color("47baac"))
			canvas.draw_rect(Rect2(center+Vector2(-8,-2),Vector2(16,7)),ivory)
