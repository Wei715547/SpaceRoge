shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;

// The clock belongs to the simulation, so pausing also freezes the vortex.
// At full size, the bright rim has a radius of 0.30 times the QuadMesh side.
uniform float phase : hint_range(0.,1.) = 0.;

void vertex() {
	float opening = smoothstep(.0, .35, phase) * (1. - smoothstep(.80, 1., phase));
	VERTEX.xy *= max(.015, opening);
}

// One glint per angular sector. Radial drift bends the glints inward.
// The integer sector count makes the pattern continuous across the seam.
float glints(float radius, float angle) {
	float cell = angle * (21. / TAU) + 2.1 * radius - 8. * phase;
	float id = mod(floor(cell), 21.);
	float seed = fract((id * .37 + .65) * id);
	float life = fract(phase * (3.6 + seed * 1.7) + seed * 71.);
	float line_dist = radius - mix(1.48, .34, life);
	vec2 p = abs(vec2(fract(cell)-.5, line_dist) * vec2(.31,1.));
	float peak = 1. - smoothstep(.25,.97,abs(life*2.-1.));
	float spark = max(p.x,p.y) + 3.8 * min(p.x,p.y);
	return peak * (1. - smoothstep(.016,.053 + seed*.072,spark));
}

void fragment() {
	vec2 p = (UV - .5) / .30;
	float r = length(p);
	if (r > 1.59) { discard; }
	float angle = atan(p.y, p.x + .00001);
	float t = phase * TAU;
	float wave = angle - t * 1.41;
	float bend = r + .021 * sin(wave*4. + r*6.) + .014 * sin(angle*7. + t*2.);
	float edge = abs(bend - 1.);
	float glow = 1.-smoothstep(.0,.49,edge);

	// Broad bands overlap with thinner curving streaks as they fall in.
	float spiral = angle - t + 1.86*r - .67*r*r;
	float ribbon = .5 + .5 * cos(spiral*4. + 7.4*r - t*1.2);
	float filament = .5 + .5 * cos(spiral*7. + r*17. + t*.7);
	float plume = .5 + .5*cos(spiral*3. + r*9. + .8*t);
	float wisps = ribbon*.52 + filament*.22 + plume*.26;
	float band = 1. - smoothstep(.07,.48,edge + .10*(.5-wisps));
	float streak = smoothstep(.93,1.,filament)*plume + smoothstep(.75,1.,ribbon)*.54;
	float ring = 1. - smoothstep(.004,.031+.015*plume,edge);
	float stars = glints(r,angle);
	float flares = smoothstep(.82,1.,cos(angle*4. + 1.7*t - 11.*r))*glow;

	vec3 c = mix(vec3(.015,.026,.153), vec3(.065,.22,.84), smoothstep(.12,.92,r));
	c += vec3(.050,.098,.31) * wisps * smoothstep(.06,.58,r);
	c += vec3(.042,.43,.36)*band + vec3(.02,.15,.07)*glow;
	c += vec3(.33,.32,.25)*streak * smoothstep(.31,.88,r);
	c += vec3(.30,.32,.25)*flares;
	c = mix(c, vec3(.94,1.,1.), ring);
	c = mix(c, vec3(.97,1.,1.), stars);
	float cut = smoothstep(.40,.95,plume);
	float blade = (1.-smoothstep(.0,.026,abs(r-1.16+.095*ribbon))) * cut;
	c += vec3(.5,.4,.25)*blade;
	float outer = smoothstep(.97,1.54,r - .08*(wisps-.5));
	float opacity = 1.-outer;
	float fade = smoothstep(0.,.08,phase)*(1.-smoothstep(.94,1.,phase));
	ALBEDO = c;
	ALPHA = max(max(opacity*opacity,stars),.8*blade)*fade;
}
