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
instance uniform float clad_end = 0.0;
instance uniform bool brick = false;

void vertex() {
	#ifdef FADE_BAY
	panel_alpha = VERTEX.x < 0.0 ? edge_alpha.x : edge_alpha.y;
#endif
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	// Only the outward plane carries cladding. Exposed ends are plaster.
	outside_face = step(0.5, max(NORMAL.z * outside_sign, NORMAL.x * clad_end));
}

float plaster_grain(vec2 uv) {
	vec2 cell = floor(uv);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(uv));
	vec4 seed = dot(cell,vec2(23.1,74.9)) + vec4(0.,23.1,74.9,98.);
	vec4 noise = fract(sin(seed)*642.3);
	return mix(mix(noise.x,noise.y,f.x),mix(noise.z,noise.w,f.x),f.y)-.5;
}

void fragment() {
	ALPHA = section_alpha * interior_alpha * level_alpha;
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
	if (outside_face < .5 && outside_sign > 0.0) {
		vec2 uv = vec2(world.x+world.z,world.y);
		float fine = 1.0-smoothstep(.015,.045,length(fwidth(uv)));
		ALBEDO *= 1.0+.055*plaster_grain(uv*5.)+.12*fine*plaster_grain(uv*32.);
	}
	ROUGHNESS = 0.9;
#ifdef FADE_BAY
	ALPHA *= panel_alpha;
	float fog = darkness(world);
	ALBEDO *= 1.0-fog;
	EMISSION = HAZE*fog;
#endif
}



