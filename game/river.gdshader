shader_type spatial;
global uniform float road_wetness;
render_mode cull_disabled;

uniform sampler2D ripples : filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
	vec2 p = UV;
	float wave = texture(ripples, p * vec2(0.034,0.078) + vec2(-TIME*0.055,0.0)).r;
	float crest = texture(ripples, p * vec2(0.085,0.037) + vec2(-TIME*0.046,TIME*0.012)).r;
	float bank = smoothstep(0.22,0.52,abs(UV2.x-0.5)+0.063*wave);
	vec3 deep = vec3(0.020,0.115,0.134);
	vec3 shallow = vec3(0.112,0.194,0.166);
	float sky = pow(1.0-clamp(dot(VIEW,NORMAL),0.0,1.0),3.0);
	ALBEDO = mix(deep,shallow,bank) * (0.7+0.65*wave);
	ALBEDO += vec3(0.18,0.30,0.37)*sky*(0.26+crest);
	NORMAL = normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(wave-.5,0.,crest-.5)*(.06+.15*road_wetness));
	ROUGHNESS = 0.26 + 0.35*crest;
}
