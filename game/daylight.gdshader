shader_type sky;
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform vec3 solar;
uniform float day;
uniform float cover;
void sky() {
	vec3 ray = EYEDIR;
	float sunset = (1.-smoothstep(.0,.36,abs(solar.y)));
	float towards = max(0.,dot(ray,solar));
	vec3 photo = texture(clouds,SKY_COORDS).rgb*.54;
	vec3 night = mix(vec3(.002,.005,.018),vec3(.032,.054,.09),pow(1.-max(ray.y,0.),4.));
	vec3 tint = mix(vec3(1.),vec3(1.1,.49,.27),sunset);
	vec3 twilight = sunset*pow(1.-abs(ray.y),5.)*vec3(.85,.19,.035)*(.17+towards);
	vec3 disc = (smoothstep(.99993,.99998,towards)*6.+pow(towards,180.)*.65)*tint;
	float luminance = dot(photo,vec3(.3,.58,.12));
	photo = mix(photo,vec3(.34,.39,.46)*(.43+min(luminance,.8)),cover);
	disc *= 1.-cover;
	twilight *= 1.-cover;
	COLOR = mix(night,photo*tint,day)+twilight+disc*smoothstep(-.02,.04,solar.y);
}
