shader_type spatial;
#include "res://overlook.gdshaderinc"
global uniform float night;

varying vec3 world_pos;
varying vec3 world_normal;
uniform bool glass = false;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float grain(vec2 p) {
	vec3 a = fract(vec3(p.xyx) * vec3(.129, .121, .175));
	a += dot(a, a.zxy + 32.9);
	return fract((a.x+a.y)*a.z);
}

float cloud(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(grain(i),grain(i+vec2(1.,0.)),f.x),
	           mix(grain(i+vec2(0.,1.)),grain(i+vec2(1.)),f.x),f.y);
}

void fragment() {
	if (overlook.w>.5 && fade_roof((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,CAMERA_POSITION_WORLD,FRAGCOORD.xy)) discard;
	vec3 hue = pow(COLOR.rgb,vec3(2.2));
	if (glass) {
		vec3 reflection = reflect(normalize(world_pos - CAMERA_POSITION_WORLD),world_normal);
		float sky = smoothstep(-.15,.18,reflection.y + .08*cloud(reflection.xz*33.));
		vec3 pane = mix(vec3(.017,.031,.05),hue*1.38,sky);
		float blind = smoothstep(.3,.32, UV.y);
		pane *= .68+.32*blind;
		ROUGHNESS = .14;
		METALLIC = .32;
		ALBEDO = pane;
		EMISSION = pane*.18 + night*vec3(.42,.28,.14)*blind;
	} else {
		vec2 st = abs(world_normal.y)>.72 ? world_pos.xz : vec2(world_pos.x+world_pos.z,world_pos.y);
		float fine = 1.-smoothstep(.012,.09,max(length(dFdx(st)),length(dFdy(st))));
		float wash = cloud(st*2.)*.08 + cloud(st*11.)*.10;
		float speck = (grain(floor(st*104.))-.5)*fine;
		ALBEDO = hue*(.91+wash+speck*.23);
		ROUGHNESS = .86+.1*speck;
	}
}
