shader_type spatial;
global uniform float road_wetness;
#include "res://overlook.gdshaderinc"
render_mode cull_disabled;
uniform sampler2D land : repeat_disable, filter_linear_mipmap;
varying vec3 world;
varying float slope;
void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	slope = 1.-NORMAL.y;
}
float hash(vec2 p){
	vec3 q=fract(p.xyx*vec3(.107,.103,.097));
	q+=dot(q,q.yzx+31.16);
	return fract((q.x+q.y)*q.z);
}
float n(vec2 p){
	vec2 a=floor(p);
	vec2 f=smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(a),hash(a+vec2(1,0)),f.x),mix(hash(a+vec2(0,1)),hash(a+vec2(1)),f.x),f.y);
}
void fragment(){
	if (overlook.w>.5 && fade_roof((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,CAMERA_POSITION_WORLD,FRAGCOORD.xy)) discard;
	vec2 p=world.xz;
	float grit=n(p*9.7);
	float clump=n(p*.82)*.5+n(p*.23)*.5;
	float wash=n(p*.009+vec2(n(p*.023)*.37));
	float sage=n(p*.036)*.42+wash*.36+clump*.22;
	vec3 sand=mix(vec3(.26,.16,.089),vec3(.51,.38,.19),clump);
	vec3 scrub=mix(vec3(.084,.089,.056),vec3(.24,.22,.103),grit);
	vec3 cover=mix(sand,scrub,smoothstep(.37,.62,sage));
	float band=n(vec2(world.y*.16+p.x*.002,p.y*.014));
	float rock=smoothstep(.013,.08,slope+.018*(wash-.5));
	cover=mix(cover,mix(vec3(.126,.091,.073),vec3(.31,.23,.18),band),rock);
	cover=mix(cover,vec3(.69,.68,.625),smoothstep(1080.,1300.,world.y+wash*135.));
	vec3 mask=texture(land,p/vec2(46080.,38400.)+.5).rgb;
	cover=mix(cover,vec3(.075,.105,.045)*(.6+clump),mask.r*.79);
	cover=mix(cover,vec3(.19,.15,.135)*(.6+band),mask.g);
	cover=mix(cover,vec3(.035,.09,.092),smoothstep(.3,.7,mask.b));
	ALBEDO=cover*1.32*(.64+grit*.41+clump*.22)*(.77+.45*n(p*.001));
	// Concrete aprons between the downtown sidewalks and building fronts.
	float urban=1.-smoothstep(155.,235.,length(p));
	if(urban>0.){
		vec2 slab=mat2(vec2(.686,.728),vec2(-.728,.686))*p/1.8;
		vec2 seam=abs(fract(slab+.5)-.5);
		float joint=1.-smoothstep(.003,.016,min(seam.x,seam.y));
		float concrete=.29+.045*hash(floor(slab))+.06*grit-.12*joint;
		ALBEDO=mix(ALBEDO,vec3(1.,.95,.86)*concrete,urban*(1.-mask.b));
	}
	float silt=road_wetness*(.54+.46*clump);
	ALBEDO*=1.-silt*vec3(.36,.32,.28);
	ROUGHNESS=mix(.97,.35,silt*(.35+.65*urban));
}
