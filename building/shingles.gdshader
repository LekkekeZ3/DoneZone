shader_type spatial;
render_mode depth_prepass_alpha;
#include "res://building/cover.gdshaderinc"
uniform vec3 tint : source_color;
varying vec2 tile;
void vertex() {
	tile = VERTEX.xz * vec2(2.8,5.0);
}
void fragment() {
	ALPHA = cover_alpha((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,INV_VIEW_MATRIX[2].xyz);
	if (ALPHA < .005) discard;
	vec2 cell = vec2(tile.x+floor(tile.y)*.5,tile.y);
	float shade = fract(sin(dot(floor(cell),vec2(11.5,53.1)))*453.83);
	vec2 seam = smoothstep(vec2(.01),vec2(.045)+fwidth(tile),fract(cell));
	ALBEDO = tint*(.78+.32*shade)*(.67+.33*seam.y)*(.85+.15*seam.x);
	ROUGHNESS = .92;
}


