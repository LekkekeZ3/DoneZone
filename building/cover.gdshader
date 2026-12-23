shader_type spatial;
render_mode depth_prepass_alpha;
#include "res://building/cover.gdshaderinc"
uniform vec4 tint : source_color;
void fragment() {
	ALPHA = cover_alpha((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,INV_VIEW_MATRIX[2].xyz);
	if (ALPHA < .005) discard;
	ALBEDO = tint.rgb;
	ROUGHNESS = .9;
}

