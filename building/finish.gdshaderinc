#include "res://building/cover.gdshaderinc"
uniform vec4 interior : source_color;
uniform vec4 exterior : source_color;
uniform float outside_sign = 1.0;
varying float outside_face;
varying vec3 world;
#ifdef FADE_BAY
instance uniform vec2 edge_alpha = vec2(1.0);
varying float panel_alpha;
#endif
instance uniform bool brick = false;

void vertex() {
	#ifdef FADE_BAY
	panel_alpha = VERTEX.x < 0.0 ? edge_alpha.x : edge_alpha.y;
#endif
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	// Local +Z faces the street on residential modules. Keep corner returns
	// the same colour as the facade, even when the adjoining bay is lowered.
	outside_face = max(step(0.5, NORMAL.z * outside_sign), step(0.5, abs(NORMAL.x)));
}

void fragment() {
	ALPHA = cover_alpha((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,INV_VIEW_MATRIX[2].xyz);
	if (ALPHA < .005) discard;
	ALBEDO = mix(interior.rgb, exterior.rgb, outside_face);
	if (outside_face > .5 && outside_sign > 0.0) {
		float row = world.y * 6.0;
		float edge = max(fwidth(row),.01);
		if (brick) {
			float col = (world.x+world.z)*2.65 + floor(row)*.5;
			float joint = min(fract(row),fract(col)*2.0);
			float variation = fract(sin(dot(floor(vec2(col,row)),vec2(23.1,74.9)))*642.3);
			vec3 clay = vec3(.38,.132,.075)*(.74+.44*variation);
			ALBEDO = mix(vec3(.39,.29,.22),clay,smoothstep(.04,.08+edge,joint));
		} else {
			ALBEDO *= .72+.28*smoothstep(.03,.16+edge,fract(row));
		}
	}
	ROUGHNESS = 0.9;
#ifdef FADE_BAY
	ALPHA *= panel_alpha;
	float fog = darkness(world);
	ALBEDO *= 1.0-fog;
	EMISSION = HAZE*fog;
#endif
}



