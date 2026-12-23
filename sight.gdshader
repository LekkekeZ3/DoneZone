shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
#include "res://visibility.gdshaderinc"
void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = textureLod(depth_map, SCREEN_UV, 0.0).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.0-1.0,mix(CLIP_SPACE_FAR,1.0,depth),1.0);
	vec3 point = (INV_VIEW_MATRIX * vec4(view.xyz/view.w,1.0)).xyz;
	ALBEDO = HAZE;
	ALPHA = darkness(point);
}

