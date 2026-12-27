shader_type spatial;
#include "res://overlook.gdshaderinc"
global uniform float night;
render_mode cull_disabled;
uniform sampler2D sky_photo : filter_linear_mipmap, repeat_enable;
uniform sampler2D bay : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D aerial : source_color, repeat_disable, filter_linear_mipmap;
varying vec3 world;
void vertex(){ world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
float hash(vec2 p){
	vec3 q=fract(p.xyx*vec3(.107,.103,.097));
	q+=dot(q,q.yzx+31.16);
	return fract((q.x+q.y)*q.z);
}
void fragment(){
	if (overlook.w>.5 && fade_roof((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,CAMERA_POSITION_WORLD,FRAGCOORD.xy)) discard;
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
		bool shop=kind==5.;
		bool upper=(kind==4. || shop) && xy.y>3.95;
		if(shop){
			// Keep display glass below the sign band even on six-metre blocks.
			float floors=max(1.,floor((height-4.)/2.8));
			cell.y=upper ? 1.+(xy.y-4.)*floors/(height-4.) : xy.y/3.95;
			local=fract(cell);
			wall*=.74+.26*smoothstep(.0,.55,upper ? height-xy.y : 3.-xy.y);
		}
		float glass_width=upper ? .205 : (kind==1.? .225 : .409);
		if(upper && abs(local.x-.5)<.28 && (abs(local.y-.79)<.038 || abs(local.y-.16)<.026)) wall=vec3(.53,.43,.30);
		vec2 bounds=abs(local-vec2(.5,.46))-vec2(glass_width,.27);
		bool curtain=kind==8.;
		bool retail=(curtain || kind==9.) && xy.y<3.72;
		if(kind==9.) bounds=abs(local-vec2(.5,.48))-vec2(.312,.32);
		if(retail) bounds=abs(local-vec2(.5,.5))-vec2(.479,.46);
		else if(curtain) bounds=abs(local-vec2(.5,.48))-vec2(.478,.414);
		if(kind==6.) bounds=abs(local-vec2(.5,.48))-vec2(.486,.402);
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
				if(shop || kind==6.){
					// Apparent skyline shifts with the viewer across neighboring panes.
					vec3 ray=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
					float block=floor(atan(ray.x,ray.z)*9.);
					float sky=smoothstep(-.01,.01,ray.y-.08-.16*hash(vec2(block,1.)));
					vec3 reflected=mix(vec3(.075,.092,.105),vec3(.42,.57,.67),sky);
					float edge_light=pow(1.-abs(dot(NORMAL,VIEW)),3.);
					pane=mix(vec3(.018,.033,.039),reflected,.24+.6*edge_light);
					if(upper && local.y>.37+.31*seed)
						pane+=vec3(.18,.14,.09)*(.8+.2*cos(xy.y*93.)*fine);
					if(!upper && local.y>.55 && local.y<.58 && abs(local.x-.5)<.24)
						pane+=vec3(.32,.23,.12)*seed;
					if(abs(local.y-.64)<.014 || abs(local.x-.5)<.012) pane=vec3(.023);
				}
				if(curtain || kind==9.){
					// Reflect the driving sky. Small variations in panel angle
					// break up the continuous image like a real curtain wall.
					vec3 r=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
					float az=atan(r.z,r.x)/TAU+.5;
					vec2 uv=vec2(az,acos(clamp(r.y,-1.,1.))/PI)+.004*(seed-.5);
					vec3 clouds=textureLod(sky_photo,uv,2.).rgb;
					float block=floor(az*42.);
					float roof=.06+.32*hash(vec2(block,floor(world.x/100.)));
					float visible=smoothstep(roof-.006,roof+.006,r.y);
					float glint=pow(1.-abs(dot(NORMAL,VIEW)),3.);
					vec3 shade=mix(vec3(.026,.047,.06),wall*.62,.52);
					vec3 reflection=mix(shade,clouds*vec3(.33,.44,.53),visible);
					float blinds=smoothstep(.82-.72*seed,.83-.72*seed,local.y);
					float slats=.85+.15*cos(144.*local.y)*fine;
					vec3 inside=mix(vec3(.009,.018,.023),vec3(.14,.135,.11)*slats,blinds*step(.55,seed));
					if(local.y>.69 && local.y<.722 && seed>.61 && abs(local.x-.5)<.28)
						inside=vec3(.82,.65,.42);
					pane=mix(inside,reflection,.45+.31*glint);
					if(local.y<.18 && !retail) pane=mix(pane,wall,.53);
					if(abs(local.x-.5)<.009 && fine>.3) pane=vec3(.014,.022,.024);
				}
				wall=pane;
				if(seed>.61 && abs(local.x-.5)>.015)
					EMISSION=vec3(.91,.56,.25)*night*(.1+.5*seed)*smoothstep(.12,.3,local.y);
				ROUGHNESS=.22;
			}
		}
		if(xy.y<.41) wall*=.58;
		if(xy.y>height-.24) wall*=.34;
	} else {
		if(kind==7.){
			vec2 uv=(world.xz+vec2(1500.,1700.))/3000.;
			float roof_edge=max(abs(uv.x-.5),abs(uv.y-.5));
			vec2 bay_uv=(world.xz+vec2(1500.,-200.))/3000.;
			float bay_edge=max(abs(bay_uv.x-.5),abs(bay_uv.y-.5));
			vec3 roof=mix(texture(aerial,uv).rgb,texture(bay,bay_uv).rgb,smoothstep(600.,1000.,world.z));
			roof_edge=min(roof_edge,bay_edge);
			wall=mix(wall,roof,.78*(1.-smoothstep(.445,.5,roof_edge)));
		}
		wall*=.90+.13*hash(floor(world.xz*6.));
	}
	ALBEDO=wall;
}
