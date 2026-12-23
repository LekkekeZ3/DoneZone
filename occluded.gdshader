shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 tint : source_color = vec4(0.16, 0.94, 0.84, 0.63);

void fragment() {
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, mix(CLIP_SPACE_FAR, 1.0, depth));
	vec4 surface = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float gap = surface.z / surface.w - VERTEX.z;
	// Ignore small depth differences between overlapping body parts.
	float hidden = smoothstep(0.48, 0.60, gap);
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.0);
	ALBEDO = mix(tint.rgb, vec3(0.84, 1.0, 0.98), edge);
	ALPHA = hidden * mix(tint.a, 1.0, edge);
}
