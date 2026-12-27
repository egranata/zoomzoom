shader_type spatial;
global uniform float road_wetness;
#include "res://overlook.gdshaderinc"
render_mode cull_disabled;
uniform sampler2D cover : repeat_disable, filter_linear_mipmap;
uniform sampler2D bay : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D aerial : source_color, repeat_disable, filter_linear_mipmap;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
	if (overlook.w>.5 && fade_roof((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,CAMERA_POSITION_WORLD,FRAGCOORD.xy)) discard;
	vec2 p = world.xz;
	vec3 mask = texture(cover,(p+vec2(9600.,14400.))/vec2(24000.,32000.)).rgb;
	float grain = fract(52.982 * fract(dot(floor(p*4.),vec2(.06711,.00584))));
	vec3 land = mix(vec3(.205,.205,.183), vec3(.083,.154,.049),mask.r);
	// Low-pass the photo to suppress parked vehicles and source lane paint.
	vec2 uv = (p+vec2(1500.,1700.))/3000.;
	float edge = max(abs(uv.x-.5),abs(uv.y-.5));
	vec3 cover_color = textureLod(aerial,uv,2.35).rgb;
	land = mix(land,cover_color*1.25+vec3(.035),.84*(1.-smoothstep(.445,.5,edge)));
	vec2 bay_uv = (p+vec2(1500.,-200.))/3000.;
	float blend = 1.-smoothstep(.44,.5,max(abs(bay_uv.x-.5),abs(bay_uv.y-.5)));
	land = mix(land,textureLod(bay,bay_uv,2.35).rgb*1.25+vec3(.035),.84*blend);
	float water = smoothstep(.37,.65,mask.b);
	float wave = sin(p.y*3.+sin(p.x*.8+TIME)+TIME*1.4)*cos(p.x*.41+p.y*1.5-TIME);
	vec3 lake = mix(vec3(.018,.08,.105), vec3(.13,.25,.32),pow(1.-abs(dot(NORMAL,VIEW)),3.));
	ALBEDO = mix(land*(.93+.14*grain),lake*(1.+.14*wave),water);
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX)*vec3(.032*wave,0.,.016*sin(p.y*5.+TIME))*water);
	float swell = sin(world.x*5.7+world.z*2.6+TIME*3.);
	NORMAL = normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(.025*swell,0.,.03*wave)*road_wetness*water);
	ALBEDO *= 1.-road_wetness*(.23-.12*water);
	ROUGHNESS = mix(.91-.39*road_wetness,.23+.06*road_wetness,water);
}
