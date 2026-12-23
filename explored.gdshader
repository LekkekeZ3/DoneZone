shader_type canvas_item;
render_mode unshaded;
#include "res://sight_lines.gdshaderinc"

void fragment() {
	vec2 pos = (UV-.5)*MAP_SIZE;
	if (distance(pos,feet.xz)>range_limit) discard;
	// Record the top surface of static cover instead of the floor beneath it.
	float y = .14;
	for (int i=0;i<count;i++) {
		if (all(greaterThanEqual(pos,low[i].xz)) && all(lessThanEqual(pos,high[i].xz))) {
			y = max(y,high[i].y);
		}
	}
	if (obstruction(vec3(pos.x,y,pos.y))>.45) discard;
	COLOR = vec4(1.0);
}
