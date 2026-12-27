shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never;
uniform float speed_time;
uniform vec3 chart_shift;
uniform float strength;
varying float fade;
void vertex() {
	// Camera-centred volume with world-anchored drops. A 600 s cycle
	// translates every drop by an integer number of volume lengths.
	vec3 centre = CAMERA_POSITION_WORLD;
	vec3 offset = MODEL_MATRIX[3].xyz-centre;
	vec3 p = mod(offset + speed_time*vec3(2.,-16.,.8)-centre-chart_shift+20.,40.)-20.;
	vec3 side = INV_VIEW_MATRIX[0].xyz;
	vec3 drop = vec3(-.13,1.,-.05);
	VERTEX = (VIEW_MATRIX*vec4(centre+p+VERTEX.x*side+VERTEX.y*drop,1.)).xyz;
	fade = smoothstep(1.,4.,length(p))*(1.-smoothstep(14.,20.,length(p)));
}
void fragment() {
	ALBEDO = vec3(.65,.77,.93);
	ALPHA = strength*fade*.32*(1.-abs(UV.y*2.-1.));
}
