shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, blend_mix, depth_draw_never;

// Angular range on the combat sphere, animation progress, then heat.
// A value of 1 in the last channel selects a short-lived burst.
varying vec4 state;
varying float arc;

void vertex() {
	state = INSTANCE_CUSTOM;
	float theta = UV.x * TAU;
	arc = mix(max(0., state.x - .055), state.y + .055, UV.y);
	vec3 n = vec3(vec2(cos(theta), sin(theta)) * sin(arc), cos(arc));
	VERTEX = n;
	NORMAL = n;
}

float stroke(float d, float r, float aa) {
	return 1. - smoothstep(max(0., r-aa), r+aa, abs(d));
}

// A short radial trail with a bright four-pointed crest.
float spray(vec2 uv, float t, float count) {
	float lane = uv.x * count;
	float id = mod(floor(lane), count);
	float seed = fract((id*.29 + .47) * id);
	float age = clamp(t * (1. + .28 * seed) - .12 * seed, 0., 1.);
	float y = mix(.13, .97 + .33 * seed, 1. - (1.-age)*(1.-age));
	vec2 d = abs(vec2(fract(lane)-.5, uv.y-y));
	float star = max(d.x,d.y) + 4. * min(d.x,d.y);
	return (1.-smoothstep(.025,.21,star)) * (1.-smoothstep(.34,1.,age));
}

void fragment() {
	bool disk = state.x < .01;
	bool fired = state.w > .9;
	float t = state.z;
	float heat = clamp((state.w - .16) / .64, 0., 1.);
	float armed = step(.10, state.w);
	float span = state.y - state.x;
	float y = (arc-state.x) / span;
	float edge = disk ? 1. - y : min(y, 1.-y);
	float aa = clamp(.65*fwidth(y), .006, .12);
	float mask = smoothstep(-aa,aa,edge);
	float rim = stroke(edge,.019,aa);
	float halo = exp(-abs(edge)*10.);
	float a = UV.x*TAU;
	float count = disk ? 6. : 4. * floor(state.y*6.+1.);
	float spin = a + t*(disk ? 1.68 : .42);
	float crest = .5+.5*cos(5.*spin + 7.*y);
	float flow = .5+.5*cos(3.*a - 8.*t + 9.*y + crest);
	vec3 blue = vec3(.15,.81,1.);
	vec3 pink = vec3(1.,.065,.53);
	vec3 white = vec3(1.,.95,1.);
	vec3 ink = vec3(.105,.044,.37);
	vec3 light = mix(blue,pink,armed);
	vec3 c;
	float opacity;

	if (fired) {
		// Release the marked band, then let the wave break into two rims.
		float u = 1. - (1.-t)*(1.-t);
		float wave = abs(y-.5) - .63*u;
		if (disk) { wave = y - 1.12*u; }
		float foam = stroke(wave + .04*crest,.035,aa);
		float bloom = exp(-5.*abs(wave));
		float sparks = spray(vec2(UV.x,y),t,count*2.);
		float flash = (1.-smoothstep(0.,.42,t)) * mask;
		c = mix(pink,blue,u);
		c = mix(c,white,clamp(.92*foam + .65*flash + sparks,0.,1.));
		opacity = max(sparks, min(1.,.68*bloom + foam + .48*rim + .66*flash)
				* (1.-smoothstep(.08,1.,t)));
	} else {
		float wake = .5+.5*cos(3.*spin+15.*y+1.8*flow);
		float hot = heat * (.66+.34*cos(19.*heat));
		// The next band fills inward. The sharp border never moves.
		float head = 1. - heat;
		float foam = stroke(y-head,.018,aa) * armed;
		float gleam = smoothstep(.62,1.,wake)*smoothstep(.42,1.,flow);
		float fill = smoothstep(head-.12, head+.12, y) * armed;
		c = mix(ink,vec3(.49,.06,.77),.22*flow + .23*crest + .26*heat);
		c = mix(c,light,.19*gleam+.43*halo+.31*fill+.19*armed);
		c += vec3(.14,.07,.24)*gleam*armed;
		opacity = mask*(.21+.08*flow+.11*gleam+.18*fill+.19*armed) + halo*.34;
		// The beaded edge flows around each band. Diamonds point inward.
		float travel = fract((a/TAU+t*.065)*count)-.5;
		vec2 cell = vec2(abs(travel), y);
		float gem = cell.x + abs(cell.y-.79)*.78;
		float jewel = stroke(gem,.074+.033*armed,.021);
		float tail = (1.-smoothstep(.02,.42,travel)) * step(.0,travel)
				* stroke(cell.y-.79+.09*travel,.012,aa);
		float glow = exp(-gem*10.);
		c = mix(c,light,.62*glow+.54*tail);
		opacity = max(opacity, .76*glow+.54*tail);
		float arrow = stroke(cell.y-.49-cell.x*1.18,.034,aa)
				* (1.-smoothstep(.10,.19,cell.x)) * armed;
		float streak = smoothstep(.32,.92,cos(6.*spin)) * stroke(y-.91,.009,aa);
		float glint = .5+.5*cos(spin*4.);
		float shine = max(max(rim,streak), max(max(jewel,foam*.75),arrow));
		vec3 line = mix(light,white,clamp(.04+.38*glint+hot*.46+jewel*.20+foam*.58+arrow*.69,0.,1.));
		c = mix(c,line,shine);
		opacity = max(opacity,shine*(.74+.26*armed));
		if (disk) {
			// One pearl marks the dash-clearable core.
			vec2 q = y * vec2(cos(a),sin(a));
			float dist = length(q);
			float r = .137 + .044*heat + .015*sin(t*15.);
			float pearl = stroke(dist,r,aa);
			float gloss = stroke(length(q-vec2(-.048,.062)),.052,aa);
			float star = stroke(max(abs(q.x),abs(q.y))+3.*min(abs(q.x),abs(q.y)),.24,.07);
			c = mix(c,pink,exp(-5.*dist));
			c = mix(c,mix(pink,white,.08+gloss),pearl);
			c = mix(c,white,star);
			opacity = max(opacity, max(max(pearl,star),.84*exp(-3.*dist)));
		}
		opacity *= .62+.38*smoothstep(.0,.08,t);
	}
	ALBEDO = c;
	ALPHA = min(1.,opacity) * smoothstep(.0,.16,dot(NORMAL,VIEW));
}
