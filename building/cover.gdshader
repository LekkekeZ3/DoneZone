shader_type spatial;
render_mode depth_prepass_alpha;
#include "res://building/cover.gdshaderinc"
uniform vec4 tint : source_color;
uniform bool wall_base = false;
uniform bool upper_base = false;

void fragment() {
	ALPHA = section_alpha * interior_alpha * level_alpha;
	ALBEDO = tint.rgb;
	if (wall_base) {
		// A removed storey takes its plinth with it.
		float wall = interior_alpha * (upper_base ? 1.0 : section_alpha);
		ALPHA = level_alpha * (upper_base ? section_alpha : 1.0);
		float top = step(.9,(mat3(INV_VIEW_MATRIX)*NORMAL).y);
		vec3 cut = mix(vec3(.075,.043,.031),vec3(.58,.39,.22),top);
		ALBEDO = tint.rgb * wall;
		EMISSION = cut * (1.0-wall);
	}
	if (ALPHA < .005) discard;
	ROUGHNESS = .9;
}

