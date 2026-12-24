extends RefCounted

static func draw(canvas: CanvasItem, kind: String) -> void:
	var cloth := Color("8b9774")
	var trim := Color("414c40")
	var cream := Color("eee3c9")
	match kind:
		"wrap":
			canvas.draw_rect(Rect2(-13,-9,26,19),cream)
			for x in [-10,-6,-2,2,6]: canvas.draw_rect(Rect2(x,-9,1,19),Color("c2b9a5"))
			canvas.draw_circle(Vector2(10,0),10,Color("d0c7b0"))
			canvas.draw_circle(Vector2(10,0),5,trim)
		"pills":
			canvas.draw_rect(Rect2(-10,-9,20,23),cream)
			canvas.draw_rect(Rect2(-11,-15,22,6),Color("6496ac"))
			canvas.draw_rect(Rect2(-10,-4,20,11),Color("be643f"))
			canvas.draw_string(ThemeDB.fallback_font,Vector2(-6,6),"+",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color.WHITE)
		"splint":
			for x in [-10,2]: canvas.draw_rect(Rect2(x,-49,8,98),Color("ce995e"))
			for y in [-37,-8,26]: canvas.draw_rect(Rect2(-12,y,24,13),cream)
		"kit":
			canvas.draw_rect(Rect2(-16,-12,32,21),Color("ad453e"))
			canvas.draw_rect(Rect2(-16,-12,32,21),Color("e28a6d"),false,1)
			canvas.draw_rect(Rect2(-7,-16,14,4),trim)
			canvas.draw_rect(Rect2(-7,-4,14,4),cream)
			canvas.draw_rect(Rect2(-2,-9,4,14),cream)
		"cap":
			canvas.draw_circle(Vector2(0,-3),14,cloth)
			canvas.draw_rect(Rect2(-16,0,32,9),trim)
		"boots","pants","cargo":
			var denim := Color("86815c") if kind=="cargo" else Color("627d99")
			for x in [-12,2]:
				if kind=="boots":
					canvas.draw_rect(Rect2(x,-11,10,16),Color("986b4e"))
					canvas.draw_rect(Rect2(x-3,3,13,7),Color("644435"))
					for y in [-6,-2]: canvas.draw_rect(Rect2(x,y,9,1),cream)
				else: canvas.draw_rect(Rect2(x,-10,10,25),denim)
			if kind!="boots": canvas.draw_rect(Rect2(-12,-14,24,9),denim.darkened(.25))
		_:
			if kind=="parka": cloth = Color("b66c44")
			if kind in ["coat","parka"]:
				for x in [-17,12]: canvas.draw_rect(Rect2(x,-10,6,22),cloth)
			if kind=="pack": cloth = Color("aa8157")
			if kind=="vest": cloth = Color("71797b")
			canvas.draw_rect(Rect2(-11,-14,22,28),cloth)
			canvas.draw_rect(Rect2(-11,-14,22,28),trim,false,1)
			canvas.draw_rect(Rect2(-5,-14,10,5),trim)
			for x in [-9,1]:
				canvas.draw_rect(Rect2(x,1,8,9),cloth.darkened(.25))
				canvas.draw_rect(Rect2(x,1,8,9),trim,false,1)
			canvas.draw_rect(Rect2(-1,-8,2,22),trim)
