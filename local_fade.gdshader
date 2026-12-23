shader_type spatial;
render_mode depth_prepass_alpha;
#include "res://visibility.gdshaderinc"

uniform vec4 base_color : source_color;
uniform float roughness;
uniform vec3 center;
uniform float radius;
uniform float fade;
uniform float opacity;
uniform vec2 wall_normal = vec2(0.0);
uniform vec3 wall_center;
uniform bool prop;
uniform bool stairs;
uniform vec3 prop_center;
uniform vec3 prop_half;

void fragment() {
	// In orthographic view XY is the projected distance in world units.
	vec3 origin = (VIEW_MATRIX * vec4(center, 1.0)).xyz;
	vec3 offset = VERTEX - origin;
	float mask = 1.0 - smoothstep(radius * 0.62, radius, length(offset.xy));
	// Leave surfaces beyond the player and the floor underfoot intact.
	vec3 world_offset = mat3(INV_VIEW_MATRIX) * offset;
	vec2 toward_eye = normalize(INV_VIEW_MATRIX[2].xz);
	mask *= smoothstep(-0.95, 0.22, dot(world_offset.xz, toward_eye));
	mask *= smoothstep(-0.90, -0.69, world_offset.y);
	if (stairs) {
		// A flight consists of overlapping solid steps. Clear the full silhouette.
		float ahead = dot(world_offset.xz,toward_eye);
		mask = (1.0-smoothstep(radius*.54,radius,length(offset.xy))) * smoothstep(-.18,.18,ahead);
	}
	bool wall = dot(wall_normal,wall_normal) > .5;
	float open_ground = 0.0;
	if (wall || prop) {
		vec3 camera_axis = INV_VIEW_MATRIX[2].xyz;
		vec3 ground = center + world_offset;
		ground -= camera_axis*((ground.y-feet.y)/camera_axis.y);
		open_ground = 1.0-obstruction(ground);
		open_ground *= 1.0-smoothstep(9.0,13.0,length(ground.xz-feet.xz));
		if (prop) {
			vec2 outside = abs(ground.xz-prop_center.xz)-min(prop_half.xz,vec2(.7));
			float reveal = smoothstep(.0,.48,max(outside.x,outside.y));
			mask = max(mask,open_ground*reveal*smoothstep(.15,.55,center.y+world_offset.y-feet.y));
		}
	}
	if (wall) {
		// Lower only the foreground wall. Keep its footprint as a boundary.
		vec2 tangent = vec2(-wall_normal.y,wall_normal.x);
		float across = dot(wall_center.xz-feet.xz,wall_normal);
		float along = dot(world_offset.xz,tangent);
		float ahead = smoothstep(-.25,.85,dot(tangent,facing)*sign(along));
		float reach = mix(3.2,12.0,ahead);
		float strip = 1.0-smoothstep(reach-1.6,reach,abs(along));
		strip *= 1.0-smoothstep(2.6,5.0,across);
		strip = max(strip,open_ground);
		mask = max(mask,strip)*smoothstep(-.18,.32,across);
		mask *= smoothstep(.19,.30,world_offset.y+center.y);
	}
	float fog = darkness(world_offset+center);
	ALBEDO = base_color.rgb*(1.0-fog);
	EMISSION = HAZE*fog;
	ROUGHNESS = roughness;
	ALPHA = mix(1.0, opacity, fade * mask);
}



