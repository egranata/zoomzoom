shader_type spatial;
#include "res://overlook.gdshaderinc"
global uniform float night;
global uniform float road_wetness;
render_mode cull_disabled;

// UV is continuous across the entire map. UV2.x advances once per lane,
// UV2.y carries distance down the carriageway for the concrete joints.
uniform sampler2D aggregate : repeat_enable, filter_linear_mipmap_anisotropic;
uniform int layer = 0; // asphalt, paint, concrete, dirt

void fragment() {
	if (overlook.w>.5 && fade_roof((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,CAMERA_POSITION_WORLD,FRAGCOORD.xy)) discard;
	vec2 metres = UV;
	float footprint = max(length(dFdx(metres)), length(dFdy(metres)));
	float close_range = 1.0 - smoothstep(0.045, 0.28, footprint);
	float grain = texture(aggregate, metres * 0.39).r;
	float weather = texture(aggregate, metres * 0.037).r;
	float broad = texture(aggregate, metres * 0.006).r;
	float rough = grain * 0.65 + weather * 0.35;
	if (layer == 0) {
		float wear = 1.0;
		if (UV2.x > -0.5) {
			float across = abs(fract(UV2.x + (weather - 0.5) * 0.045) - 0.5);
			float ruts = 1.0 - smoothstep(0.012, 0.123, abs(across - 0.227));
			float near_lane = 1.0 - smoothstep(0.3, 1.2, footprint);
			wear -= ruts * (0.15 + 0.14 * broad) * near_lane;
			wear += 0.085 * smoothstep(0.26, 0.48, across) * near_lane;
		}
		if (UV2.x < -1.5) {
			float edge = -UV2.x - 2.0;
			float strip = smoothstep(0.03,0.08,edge) * (1.0 - smoothstep(0.36,0.40,edge));
			float grooves = smoothstep(0.38,0.55,fract(UV2.y*3.2));
			wear = 0.89 + 0.39*smoothstep(0.6,1.0,edge) - 0.28*strip*grooves*close_range;
		}
		// Occasional narrow sealed cracks. Suppress subpixel detail in motion.
		float fracture = texture(aggregate, metres * 0.013 + 0.003 * grain).r;
		float seam = (1.0 - smoothstep(0.0,0.024,abs(fracture-0.51)))
				* smoothstep(0.52,0.72,broad) * close_range;
		float shade = (0.47 + 0.75 * rough + 0.34 * broad) * wear;
		ALBEDO = vec3(0.062, 0.065, 0.069) * shade * (1.0 - 0.49 * seam);
		ROUGHNESS = 0.76 + 0.2 * grain;
	} else if (layer == 3) {
		float track = abs(abs(UV2.x + 0.08 * (weather - 0.5)) - 0.78);
		float rut = 1.0 - smoothstep(0.09, 0.32, track);
		ALBEDO = vec3(0.25, 0.163, 0.088) * (0.5 + 0.67 * rough + 0.5 * broad - 0.24 * rut);
		ROUGHNESS = 0.97;
	} else if (layer == 1) {
		float coverage = smoothstep(0.12, 0.40, rough);
		vec3 pigment = COLOR.b > 0.5 ? vec3(0.77,0.75,0.67) : vec3(0.92,0.48,0.043);
		ALBEDO = mix(vec3(0.064),pigment,(0.60 + 0.40 * weather)*coverage);
		ROUGHNESS = 0.56;
		EMISSION = ALBEDO*night*(.045+.21*(1.-smoothstep(6.,55.,length(VERTEX))));
	} else {
		float joint = min(fract(UV2.y*0.5),1.0-fract(UV2.y*0.5));
		float groove = 1.0-smoothstep(0.001,0.016,joint);
		float curb = 1.0-smoothstep(0.10,0.14,UV2.x);
		float edge = 1.0-smoothstep(0.002,0.018,abs(UV2.x-0.12));
		ALBEDO = vec3(0.38,0.36,0.32) * (0.65+0.59*rough+0.16*curb)
				* (1.0-0.50*max(groove,edge)*close_range);
		ROUGHNESS = 0.94;
	}
	if (layer == 0 || layer == 1 || layer == 3) {
		float film = road_wetness * smoothstep(.06,.58,weather+.15);
		float sheen = film * (layer == 3 ? .32 : 1.);
		ALBEDO *= 1.-.29*film;
		ROUGHNESS = mix(ROUGHNESS,.13,sheen);
		SPECULAR = .5+.36*sheen;
		METALLIC = .17*sheen;
	}
}
