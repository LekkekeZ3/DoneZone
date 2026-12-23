#include "res://sight_lines.gdshaderinc"
uniform sampler2D explored : filter_linear, repeat_disable;
const vec3 HAZE = vec3(.034,.047,.061);

float darkness(vec3 point) {
	float fog = obstruction(point);
	// Feather only the rendering. Exploration and targets use the actual opening.
	if (in_room(point)) {
		float edge = 1.0-smoothstep(.0,.32,window_margin(point));
		return max(edge,fog)*.62;
	}
	if (fog <= 0.0) return 0.0;
	vec2 pos = point.xz;
	// Sample compact props as a unit, including their trim.
	for (int i=0;i<count;i++) {
		vec2 extent = high[i].xz-low[i].xz;
		if (max(extent.x,extent.y)<1.6 && all(greaterThanEqual(point,low[i]-.012))
				&& all(lessThanEqual(point,high[i]+.012))) {
			pos = (low[i].xz+high[i].xz)*.5;
			break;
		}
	}
	vec2 uv = pos/MAP_SIZE + .5;
	float known = 0.0;
	for (int x=-2;x<=2;x++) {
		for (int z=-2;z<=2;z++) {
			float weight = float((3-abs(x))*(3-abs(z)))/81.0;
			known += weight*textureLod(explored,uv+vec2(float(x),float(z))*.21/MAP_SIZE,0.0).a;
		}
	}
	return fog*mix(.87,.53,known);
}
