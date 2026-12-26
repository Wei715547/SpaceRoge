shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, fog_disabled;

// Reward shield. Keep the center transparent so the pilot can still aim.
uniform float clock = 0.;

float honeycomb(vec2 p) {
	vec2 tile = vec2(1.73205, 1.);
	vec2 a = mod(p,tile)-.5*tile;
	vec2 b = mod(p+.5*tile,tile)-.5*tile;
	vec2 q = abs(dot(a,a) < dot(b,b) ? a : b);
	return 1.-smoothstep(.012,.075,.5-max(q.y, dot(q,vec2(.866025,.5))));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float rim = 1.-clamp(dot(n,VIEW),0.,1.);
	float cap = smoothstep(.80,.87,rim);
	float seam = smoothstep(.58,.76,rim) - cap;
	float facet = honeycomb(n.xy * 3.3 + vec2(.0,clock*.16));
	float sweep = smoothstep(.61,.94, dot(n.xy, vec2(cos(clock*1.7),sin(clock*1.7))));
	float shine = smoothstep(.978,.997,dot(n,normalize(vec3(-.46,.65,.50))));
	vec3 color = mix(vec3(.055,.37,1.),vec3(.28,.96,1.),rim+.2*facet);
	color = mix(color,vec3(.89,1.,1.),clamp(shine + seam*.87 + sweep*rim,0.,1.));
	ALBEDO = mix(color,vec3(.036,.16,.52),cap);
	ALPHA = min(1.,.026 + rim*rim*.93 + facet*rim*.43 + seam + shine*.83 + sweep*rim*.56);
}
