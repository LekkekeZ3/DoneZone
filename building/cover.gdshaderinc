instance uniform vec4 focus_actor = vec4(0.0);
instance uniform vec4 focus_room = vec4(0.0);
instance uniform vec4 building_top = vec4(0.0);
instance uniform vec4 bay_center = vec4(0.0);
instance uniform vec3 bay_half = vec3(0.0);

// Signed length of the camera ray inside a section expanded by the subject.
float intercept(vec3 offset, vec3 extent, vec3 axis) {
	vec3 a = (offset-extent)/axis;
	vec3 b = (offset+extent)/axis;
	vec3 lo = min(a,b);
	vec3 hi = max(a,b);
	return min(hi.x,min(hi.y,hi.z))-max(0.0,max(lo.x,max(lo.y,lo.z)));
}

float cover_alpha(vec3 point, vec3 axis) {
	if (focus_actor.w <= .001) return 1.0;
	vec3 center = bay_center.xyz;
	vec3 half_size = bay_half;
	// Partition continuous surfaces without adding geometry or texture seams.
	if (bay_center.w > .5) {
		vec3 local = point-building_top.xyz;
		float x = clamp(floor(local.x),-4.0,3.0)+.5;
		float z = clamp(floor(local.z/1.75),-2.0,1.0)*1.75+.875;
		if (bay_center.w < 1.5) {
			center = building_top.xyz+vec3(x,1.56-.46*abs(z),z);
			half_size = vec3(.5,.46,.875);
		} else {
			center.xz = building_top.xz+vec2(x,z);
			half_size.xz = vec2(.5,.875);
		}
	}
	vec3 offset = center-focus_actor.xyz;
	float hit = intercept(offset,half_size+vec3(.39,1.0,.39),axis);
	if (bay_center.w>.5 && bay_center.w<1.5) {
		// Reject empty corners of the sloped section's bounding box.
		float pitch = sign(center.z-building_top.z)*.46;
		float plane = abs(axis.y+pitch*axis.z);
		float t = max(0.0,dot(offset,axis));
		float gap = abs(offset.y+pitch*offset.z-t*plane);
		hit = min(hit,(1.28+plane*1.35-gap)/max(plane,.1));
	}
	float fade = smoothstep(-.82,.0,hit);
	if (focus_room.w>.001) {
		float room_hit = intercept(center-focus_room.xyz,half_size+vec3(3.55,1.38,3.0),axis);
		fade = max(fade,focus_room.w*smoothstep(-.55,.18,room_hit));
	}
	return 1.0-.964*fade*focus_actor.w;
}
