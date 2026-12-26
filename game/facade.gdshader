shader_type spatial;
render_mode cull_disabled;
varying vec3 world;
void vertex(){ world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
float hash(vec2 p){
	vec3 q=fract(p.xyx*vec3(.107,.103,.097));
	q+=dot(q,q.yzx+31.16);
	return fract((q.x+q.y)*q.z);
}
void fragment(){
	vec3 wall=pow(COLOR.rgb,vec3(2.2));
	vec2 xy=UV;
	float height=UV2.x;
	float kind=UV2.y;
	float edge=max(length(dFdx(xy)),length(dFdy(xy)));
	float fine=1.-smoothstep(.035,.18,edge);
	ROUGHNESS=.89;
	if (height>.5){
		vec2 brick=xy*vec2(3.55,9.);
		brick.x+=.5*mod(floor(brick.y),2.);
		float mortar=step(min(fract(brick.x),fract(brick.y)),.067);
		wall*=mix(1.,.86+.24*hash(floor(brick))+.17*mortar,fine);
		if(kind==1.){
			wall*=1.-.18*step(fract(xy.y*5.),.083)*fine;
		}
		float levels=max(1.,floor(height/3.13));
		vec2 cell=vec2(xy.x,xy.y*levels/height);
		vec2 local=fract(cell);
		bool upper=kind==4. && xy.y>3.95;
		float glass_width=upper ? .205 : (kind==1.? .225 : .409);
		if(upper && abs(local.x-.5)<.28 && (abs(local.y-.79)<.038 || abs(local.y-.16)<.026)) wall=vec3(.53,.43,.30);
		vec2 bounds=abs(local-vec2(.5,.46))-vec2(glass_width,.27);
		float dist=max(bounds.x,bounds.y);
		float seed=hash(floor(cell));
		if (xy.y>.0 && xy.y<height && kind!=3.){
			if(dist<.038) wall*=.48;
			if(dist<.014) wall=mix(vec3(.15),vec3(.52),step(kind,1.));
			if(dist<0.){
				float horizon=smoothstep(.35,.78,local.y);
				vec3 pane=mix(vec3(.015,.029,.037),vec3(.14,.22,.26),horizon);
				pane*=.68+.54*seed;
				if(local.y>.65 || abs(local.x-.5)<.012) pane*=.28;
				wall=pane;
				ROUGHNESS=.22;
			}
		}
		if(xy.y<.41) wall*=.58;
		if(xy.y>height-.24) wall*=.34;
	} else {
		wall*=.90+.13*hash(floor(world.xz*6.));
	}
	ALBEDO=wall;
}
