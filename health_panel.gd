extends Control

const NAMES := ["Голова","Туловище","Правая рука","Левая рука","Правая нога","Левая нога"]
const MAX_HP := [15,35,10,10,15,15]
const MINT := Color("71e2ba")
const WHITE := Color("eef5f5")
const MUTED := Color("a3b6bc")
var hp := MAX_HP.duplicate()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(fit)
	fit()
	hide()

func fit() -> void:
	var viewport := get_viewport_rect().size
	scale = Vector2.ONE * minf(1.0,minf((viewport.x-32)/450,(viewport.y-72)/422))
	position = Vector2(16,maxf(55,(viewport.y-422*scale.y)*.5))

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB or event.physical_keycode == KEY_TAB or (visible and event.keycode == KEY_ESCAPE):
			visible = not visible
			get_viewport().set_input_as_handled()

func leg_injury(left: bool) -> float:
	var index := 5 if left else 4
	return 1.0-float(hp[index])/MAX_HP[index]

func can_run() -> bool:
	var left := leg_injury(true)
	var right := leg_injury(false)
	return maxf(left,right)<.65 and minf(left,right)<.40

func total() -> int:
	var result := 0
	for value in hp:
		result += value
	return result

func fall_damage(amount: int, prone: bool) -> void:
	# Spread integer damage over limbs, preferring legs on impact.
	var weights := [1,5,3,3,8,8] if prone else [0,1,0,0,5,5]
	var assigned := [0,0,0,0,0,0]
	for point in mini(amount,total()):
		var best := -1
		var priority := -1.0
		for i in hp.size():
			var score: float = weights[i]/(assigned[i]+1.0)
			if hp[i]>0 and score>priority:
				best = i
				priority = score
		hp[best] -= 1
		assigned[best] += 1
	queue_redraw()

func box(x: float,y: float,w: float,h: float,color: Color,r:=5) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(r)
	draw_style_box(style,Rect2(x,y,w,h))

func label_at(s: String,x: int,y: int,font_size: int,color: Color,width := -1) -> void:
	draw_string(ThemeDB.fallback_font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_RIGHT if width>0 else HORIZONTAL_ALIGNMENT_LEFT,width,font_size,color)

func tone(ratio: float) -> Color:
	var amber := Color("f5ba66")
	if ratio <= .55:
		return Color("ff6468").lerp(amber,smoothstep(.15,.55,ratio))
	return amber.lerp(MINT,smoothstep(.55,1.0,ratio))

func bar(x: int,y: int,w: int,h: int,ratio: float) -> void:
	box(x,y,w,h,Color("304349"),3)
	if ratio>0: box(x,y,w*ratio,h,tone(ratio),3)

func _draw() -> void:
	box(3,5,450,422,Color("00000042"),17)
	box(0,0,450,422,Color("101c23fa"),16)
	box(22,25,20,6,MINT,1)
	box(29,18,6,20,MINT,1)
	label_at("Здоровье",54,36,23,WHITE)
	box(378,15,50,26,Color("293b43"))
	label_at("TAB",390,34,14,WHITE)
	label_at("Общие ОЗ",22,74,16,MUTED)
	label_at("%d / 100" % total(),260,75,21,WHITE,168)
	bar(22,88,406,10,total()/100.0)
	box(21,119,135,280,Color("192b33"),9)
	var colors: Array[Color] = []
	var y := 137
	for i in hp.size():
		var ratio: float = float(hp[i])/MAX_HP[i]
		colors.append(tone(ratio))
		if hp[i] >= MAX_HP[i]:
			continue
		var injury := "Лёгкая травма"
		if ratio <= .35:
			injury = "Тяжёлая травма"
		elif ratio <= .75:
			injury = "Умеренная травма"
		label_at(NAMES[i],177,y,16,WHITE)
		if i >= 4 and not can_run() and ratio <= .61:
			injury += " · Бег недоступен"
		label_at(injury,177,y+19,14,colors[i])
		y += 47
	# Front view: the character's right side appears on the left.
	box(74,146,29,34,colors[0],13)
	box(65,185,47,63,colors[1],12)
	box(67,251,43,22,colors[1],7)
	for i in 2:
		var s := -1 if i==0 else 1
		var arm := colors[2+i]
		var leg := colors[4+i]
		draw_line(Vector2(88+s*34,195),Vector2(88+s*42,234),arm,14,true)
		draw_circle(Vector2(88+s*34,195),7,arm)
		draw_line(Vector2(88+s*43,238),Vector2(88+s*47,277),arm,12,true)
		draw_circle(Vector2(88+s*47,280),6,arm)
		box(79+s*12,277,19,45,leg,7)
		box(81+s*12,325,15,38,leg,6)
		box(78+s*15,365,21,9,leg,4)
	label_at("П",37,311,13,MUTED)
	label_at("Л",130,311,13,MUTED)



