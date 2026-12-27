shader_type sky;
// The star field drifts independently from the player's rotating surface frame.
uniform vec2 drift = vec2(0.);
uniform vec2 planet_xy = vec2(0.);
uniform float planet_r = .738;
uniform vec2 screen_span = vec2(3.555556,2.);
uniform vec2 screen_uv_scale = vec2(1.);

float hash(vec2 p) {
	vec3 h = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	h += dot(h,h.yzx + 33.33);
	return fract((h.x+h.y)*h.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}

float cloud(vec2 p) {
	float n = 0.;
	float a = .52;
	for (int i=0;i<5;i++) {
		n += a*noise(p);
		p = mat2(vec2(1.68,1.27),vec2(-1.27,1.68))*p+21.4;
		a *= .51;
	}
	return n;
}

vec3 stars(vec2 p, float density, float size, float flare) {
	vec2 cell = floor(p);
	float h = hash(cell + 99.5);
	vec2 d = abs(fract(p)-.16-vec2(hash(cell),hash(cell+15.1))*.68) / size;
	float r = length(d);
	float light = exp(-r*r) + .085*exp(-r*.28);
	if (flare > 0.) {
		light += exp(-min(d.x,d.y) * 2.2 - r*.34);
		light += .8 * (1.-smoothstep(.5,1.,sqrt(d.x)+sqrt(d.y)*.7));
	}
	vec3 tint = mix(vec3(.39,.78,1.),vec3(1.,.85,.60),hash(cell+65.));
	return tint*light*smoothstep(1.-density,1.,h)*(1.+.21*sin(TIME*1.6+h*530.));
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = vec3(.06,.1,.24);
	} else {
		vec2 xy = (SCREEN_UV*screen_uv_scale-.5)*screen_span*vec2(1.,-1.);
		vec2 p = xy + drift*.36;
		float n = cloud(p*1.84 + 16.75);
		float w = cloud(p*.93-8.2);
		float band = p.y-.47*p.x-.16 + (n-.51)*.96;
		float falloff = exp(-4.*band*band);
		vec3 mist = mix(vec3(.035,.32,.66), vec3(.52,.18,.65),smoothstep(.31,.76,w));
		vec3 c = mix(vec3(.031,.045,.14), vec3(.097,.115,.32),n);
		c += mist * (.11 + 1.7*pow(n,2.45))*falloff;
		c += vec3(.0,.12,.26)*exp(-4.*abs(p.y+.76-.14*p.x+n*.44));
		c *= .84+.16*clamp(1.85-length(xy),0.,1.);
		float d = max(0.,length(xy-planet_xy)-planet_r);
		c += vec3(.05,.41,.48)*exp(-9.0*d);
		c += vec3(.21,.51,.43)*exp(-39.0*d);
		c += stars((xy+drift*.45)*22.4, .48,.056,0.)*.84;
		c += stars((xy+drift*.7)*8.2, .34,.042,0.)*1.08;
		c += stars((xy+drift)*3.25,.25,.025,1.)*1.5;
		COLOR = c;
	}
}
