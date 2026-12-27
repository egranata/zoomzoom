shader_type spatial;
render_mode cull_disabled;
global uniform float auto_lamps;

instance uniform vec4 paint : source_color = vec4(1.);
instance uniform float spin = 0.;
instance uniform vec3 lights = vec3(0.);

void vertex() {
	// All four wheels rotate in the shared body mesh. UV carries the
	// material index and local axle Z, independent of vehicle heading.
	if (UV.x == 2.) {
		mat2 rotation = mat2(vec2(cos(spin),sin(spin)),vec2(-sin(spin),cos(spin)));
		vec2 axle = vec2(-.23,UV.y);
		VERTEX.yz = axle + rotation * (VERTEX.yz - axle);
		NORMAL.yz = rotation * NORMAL.yz;
	}
}

void fragment() {
	int part = int(round(UV.x));
	ALBEDO = part == 1 ? paint.rgb : COLOR.rgb;
	METALLIC = part == 1 ? .35 : .08;
	ROUGHNESS = part == 1 || part == 3 ? .25 : .58;
	if (part == 4) EMISSION = vec3(3.5,.035,.012) * max(lights.x,.31*auto_lamps);
	if (part == 7) EMISSION = vec3(4.,3.6,2.7)*auto_lamps;
	if (part == 5 || part == 6) EMISSION = vec3(4.,1.65,.015) * (part == 5 ? lights.y : lights.z);
}
