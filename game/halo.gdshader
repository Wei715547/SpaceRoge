shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;

// Shared camera-facing glow behind every reward, depth tested by the planet.
varying vec4 settings;

void vertex() {
	settings = INSTANCE_CUSTOM;
}

float twinkle(vec2 p, float size) {
	vec2 d = abs(p) / size;
	return 1. - smoothstep(.65, 1., max(d.x,d.y) + 5. * min(d.x,d.y));
}

void fragment() {
	vec2 p = (UV - .5) * 4.4;
	float radius = length(p);
	float angle = atan(p.y,p.x);
	bool electric = settings.a > .5;
	float t = fract(2. * settings.a) * 6.283185;
	float beat = .5 + .5 * sin(3.*t);
	float aura = 1.-smoothstep(.67, 1.9+.18*beat, radius);
	float light = 0.;
	if (electric) {
		// Irregular double arcing filaments, moving along the outline.
		float phi = angle + t;
		float line = 1.15 + .089*sin(6.*phi) + .037*sin(19.*phi + t) + .032*cos(31.*phi);
		float arc = smoothstep(-.55,.85,cos(3.*angle - 2.*t));
		light = (1.-smoothstep(.009,.054,abs(radius-line))) * (.25+.75*arc);
		light += .72 * (1.-smoothstep(.01,.036,abs(radius-2.32+line))) * (1.-arc);
	} else {
		float ring = 1.08 + .055*beat;
		light = (1.-smoothstep(.01,.061,abs(radius-ring))) * smoothstep(-.4,.5,sin(3.*angle + 2.*t));
	}
	vec2 orbit = vec2(cos(t),sin(t));
	light += twinkle(p-1.27*orbit, .25+.14*beat);
	light += twinkle(p+1.21*orbit, .35-.14*beat);
	light += twinkle(p-vec2(-orbit.y,orbit.x)*1.48, .15);
	ALBEDO = mix(settings.rgb,vec3(1.),clamp(light,0.,1.));
	ALPHA = clamp(light+aura*aura*.86,0.,1.);
}
