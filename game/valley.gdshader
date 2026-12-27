shader_type spatial;
global uniform float road_wetness;
#include "res://overlook.gdshaderinc"
render_mode cull_disabled;
uniform sampler2D brooks : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D region : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D south : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D lolo : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D downtown : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
varying vec3 world;
void vertex(){ world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz; }
float hash(vec2 p){
	vec3 q=fract(p.xyx*vec3(.107,.103,.097));
	q+=dot(q,q.yzx+31.16);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p) {
	vec2 f=smoothstep(vec2(0.),vec2(1.),fract(p));
	vec2 a=floor(p);
	return mix(mix(hash(a),hash(a+vec2(1,0)),f.x),mix(hash(a+vec2(0,1)),hash(a+vec2(1)),f.x),f.y);
}
float edge(vec2 uv){
	vec2 border=min(uv,1.-uv);
	return smoothstep(0.,.025,min(border.x,border.y));
}
void fragment(){
	if (overlook.w>.5 && fade_roof((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,CAMERA_POSITION_WORLD,FRAGCOORD.xy)) discard;
	vec2 p = world.xz;
	vec3 base = pow(COLOR.rgb,vec3(2.2));
	vec3 photo=texture(region,p/35000.+.5).rgb;
	float blend=1.-smoothstep(16500.,17499.,max(abs(p.x),abs(p.y)));
	vec2 uv=(p+vec2(7000.,1000.))/vec2(8000.,7000.);
	photo=mix(photo,texture(south,uv,1.).rgb,edge(uv));
	uv.y-=1.;
	photo=mix(photo,texture(lolo,uv,1.).rgb,edge(uv));
	uv=(p-vec2(1000.,-7000.))/6000.;
	photo=mix(photo,texture(downtown,uv,1.).rgb,edge(uv));
	uv=p/2000.+.5;
	photo=mix(photo,texture(brooks,uv,1.5).rgb,edge(uv));
	float patch=noise(p*.003)+noise(p*.02)*.4;
	float moss=noise(p*.17)*.43+noise(p*1.3)*.26+noise(p*14.)*.31;
	// Outside the orthophoto mosaic, vary grass and sage across the valley
	// floor. Keep the terrain mesh's alpine rock and snow at high elevations.
	if (blend<1.) {
		float meadow=smoothstep(.36,1.03,patch+noise(p*.00087)*.28);
		vec3 grass=mix(vec3(.245,.193,.082),vec3(.067,.105,.037),meadow);
		base=mix(grass,base,smoothstep(70.,390.,world.y));
	}
	base *= .5+patch*.55;
	// Use low-frequency land color. Hide baked cars, roof shadows and pavement markings.
	vec3 neutral = vec3(.16,.153,.126);
	vec3 green = mix(vec3(.055,.09,.027),vec3(.21,.23,.075),moss);
	vec3 cover=mix(neutral,green,smoothstep(.001,.034,photo.g-photo.b));
	ALBEDO=mix(base,mix(cover,photo,.45),blend)*(.68+.56*moss);
	float soaked=road_wetness*smoothstep(.15,.95,moss);
	ALBEDO*=1.-.29*soaked;
	ROUGHNESS=.96-.31*soaked;
}
