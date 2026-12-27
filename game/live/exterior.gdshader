shader_type spatial;
#include "res://overlook.gdshaderinc"
global uniform float night;
global uniform float road_wetness;
render_mode cull_disabled;
uniform int layer = 0;
uniform float reach = 450.;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 pos;
varying vec3 axis;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	axis = NORMAL;
}

void fragment() {
	if (overlook.w>.5 && fade_roof((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,CAMERA_POSITION_WORLD,FRAGCOORD.xy)) discard;
	float distance_m = length(VERTEX);
	vec2 metres = pos.xz;
	float close = 1.-smoothstep(35.,140.,distance_m);
	float noise = texture(grain,metres*.2).r;
	float wear = texture(grain,metres*.024).r;
	vec3 pigment = pow(COLOR.rgb,vec3(2.2));
	ROUGHNESS = .88;
	if (layer == 1) {
		float seam = abs(fract(metres.y*.18 + wear*.1)-.5);
		float crack = (1.-smoothstep(.0,.004,seam))*close;
		pigment *= (.38+.62*noise+.38*wear-.22*crack)*.76;
	} else if (layer == 2 && abs(axis.y)<.45) {
		// Window bays use wall-local metres and the roof as a vertical datum.
		vec2 p = UV;
		vec2 cell = floor(p/vec2(3.25,3.3));
		vec2 f = fract(p/vec2(3.25,3.3));
		float light = fract(sin(dot(cell,vec2(13.4,51.8)))*731.1);
		vec2 brick = fract(p*vec2(3.5,9.)+vec2(.5*mod(floor(p.y*9.),2.),0.));
		float mortar = (1.-step(.075,min(brick.x,brick.y)))*close;
		float shade = texture(grain,p*.04).r;
		pigment *= .61+.37*shade+.16*mortar;
		vec2 inset = min(f,1.-f);
		float fade = 1.-smoothstep(reach*.6,reach,distance_m);
		if (inset.x>.125 && inset.y>.15 && p.y>.55) {
			vec3 window = mix(vec3(.035,.065,.084),vec3(.13,.21,.27),light);
			if (inset.x<.15 || inset.y<.18 || abs(f.x-.5)<.013 || abs(f.y-.32)<.012)
				window = vec3(.038);
			pigment = mix(pigment,window,fade);
			EMISSION = vec3(.52,.33,.18)*night*fade*step(.63,light);
			ROUGHNESS = .29;
		}
		if (p.y<.32) pigment *= .48;
	} else if (layer == 6) {
		vec2 drift = vec2(.036,-.024)*TIME;
		float ripples = texture(grain,metres*vec2(.18,.48)+drift).r;
		float glint = texture(grain,metres*vec2(.37,.09)-drift.yx).r;
		float horizon = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
		pigment = mix(pigment*(.56+.66*wear),vec3(.22,.37,.48),.57*horizon);
		pigment += vec3(.12,.17,.2)*smoothstep(1.15,1.6,ripples+glint);
		ROUGHNESS = .21+.18*noise;
	} else if (layer == 3) {
		pigment *= .72+.5*noise;
		EMISSION = pigment*.19*night;
	} else {
		pigment *= .38+.55*wear+.32*noise;
	}
	ALBEDO = pigment;
	if (layer == 1 || layer == 3 || layer == 0) {
		float film = road_wetness * smoothstep(.06,.58,wear+.15);
		float sheen = film * (layer == 0 ? .32 : 1.);
		ALBEDO *= 1.-.29*film;
		ROUGHNESS = mix(ROUGHNESS,.13,sheen);
		SPECULAR = .5+.36*sheen;
		METALLIC = .17*sheen;
	}
}
