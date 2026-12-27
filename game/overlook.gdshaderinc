// Dither only geometry above the vehicle that blocks the overhead view.
// Retain the roof perimeter and the underlying road on stacked decks.
global uniform vec4 overlook;
bool fade_roof(vec3 point,vec3 eye,vec2 pixel) {
	float rise = point.y-overlook.y;
	if (rise<1.35 || eye.y-overlook.y<12.) return false;
	float t = rise/(eye.y-overlook.y);
	vec2 sight = mix(overlook.xz,eye.xz,t);
	float radius = length(point.xz-sight);
	float noise = fract(52.982*fract(dot(pixel,vec2(.06711,.00584))));
	return radius<3.9+noise*2.0;
}
