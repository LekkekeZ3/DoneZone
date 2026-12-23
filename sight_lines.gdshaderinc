uniform vec3 eye;
uniform vec2 facing;
uniform vec3 feet;
uniform float peripheral;
uniform float range_limit;
uniform int count;
uniform vec4 aperture;
uniform vec2 outward;
uniform vec4 other_window;
uniform vec2 other_normal;
uniform vec3 room;

bool in_room(vec3 point) {
	vec3 d = point-room;
	return aperture.w>0.0 && abs(d.x)<3.54 && abs(d.z)<2.95 && d.y>=-.02 && d.y<3.03;
}

float opening_margin(vec3 point,vec4 opening,vec2 axis) {
	vec3 line = point-eye;
	float depth = -dot(line.xz,axis);
	if (depth<=0.0) return -1.0;
	float t = dot(eye.xz-opening.xz,axis)/depth;
	if (t<0.0 || t>1.0) return -1.0;
	vec3 hit = eye+line*t-opening.xyz;
	float side = abs(dot(hit.xz,vec2(-axis.y,axis.x)));
	return min(opening.w-side,min(hit.y-1.0,2.17-hit.y));
}
float window_margin(vec3 point) {
	float m = opening_margin(point,aperture,outward);
	if (other_window.w>0.0) m=max(m,opening_margin(point,other_window,other_normal));
	return m;
}
uniform vec3 low[160];
uniform vec3 high[160];

const float MAP_SIZE = 180.0;

float obstruction(vec3 point) {
	vec2 offset = point.xz-feet.xz;
	float distance_xz = length(offset);
	float angle = dot(facing,offset/max(distance_xz,.001));
	float cone = smoothstep(peripheral-.38,peripheral+.25,angle);
	float near_view = 1.0-smoothstep(1.65,3.15,distance_xz);
	float sight = max(near_view,cone)*(1.0-smoothstep(range_limit*.78,range_limit,distance_xz));
	// Intersect the actual eye-to-surface segment, including height.
	// An occluder beyond the target cannot hide it.
	vec3 line = point-eye;
	vec3 inv = mix(vec3(-1.0),vec3(1.0),greaterThanEqual(line,vec3(0.0)))/max(abs(line),vec3(.00001));
	float shadow = 0.0;
	for(int i=0;i<count;i++) {
		// Its own face is visible. Only an intervening solid casts a blind zone.
		if (all(greaterThanEqual(point,low[i]-0.012)) && all(lessThanEqual(point,high[i]+0.012))) {
			continue;
		}
		vec3 a = (low[i]-eye)*inv;
		vec3 b = (high[i]-eye)*inv;
		vec3 entry = min(a,b);
		vec3 exit_t = max(a,b);
		float t0 = max(max(entry.x,entry.y),entry.z);
		float t1 = min(min(exit_t.x,exit_t.y),exit_t.z);
		float inside = (min(t1,1.0)-max(t0,0.0))*length(line);
		shadow = max(shadow,smoothstep(.008,.045,inside));
	}
	if (in_room(point)) sight *= smoothstep(0.0,.045,window_margin(point))*cone;
	return max(shadow,1.0-sight);
}



