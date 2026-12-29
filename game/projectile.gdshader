shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, blend_mix, depth_draw_never;

// The plane lies along the projectile's 3D tangent. The soft aura is drawn
// in the same pass as the bright core, without full-screen HDR/bloom.
// X selects player / original / orange / magma / spiral at quarter intervals.
// Y controls projected trail length, Z flame phase, W pre-detonation pulse.
varying vec4 settings;
varying vec2 q;

void vertex() {
	settings = INSTANCE_CUSTOM;
	q = (UV-.5)*6.;
	if (settings.x > .625 && settings.x < .875) {
		// Extend only the rear edge so the circular hit area stays centered.
		float extra = 4. * settings.y * UV.y;
		VERTEX.y -= extra / 6.;
		q.y += extra;
	}
}

void fragment() {
	bool enemy = settings.x > .125;
	bool orange = settings.x > .375 && settings.x < .875;
	bool magma = orange && settings.x > .625;
	float r = length(q);
	float tail = clamp(q.y/3.,0.,1.);
	float d = enemy ? r : length(vec2(q.x*(1.+tail*2.),min(q.y,0.))) + tail*.94;
	float body = 1.-smoothstep(.67,1.02,d);
	float edge = (1.-smoothstep(.9,1.25,d))*(1.-tail);
	float aura = max(0.,1.-r/3.);
	float core = 1.-smoothstep(.16,.81,d);
	vec3 neon = enemy ? vec3(1.,.07,.79) : vec3(.66,1.,.055);
	vec3 center = enemy ? vec3(1.,.83,1.) : vec3(1.,1.,.80);
	vec3 glow = mix(neon,center,core);
	vec3 rim = enemy ? vec3(.28,.015,.48) : vec3(.08,.19,.09);
	if (orange) {
		neon = vec3(1.,.47,.025);
		rim = vec3(.46,.086,.008);
		glow = mix(neon,vec3(1.,1.,.85),smoothstep(.05,.8,core));
	} else if (settings.x > .875) {
		neon = vec3(1.,.12,.64);
		glow = mix(neon,vec3(1.,.96,1.),core);
	}
	ALBEDO = mix(mix(neon,rim,edge),glow,body);
	float alpha = max(max(body*(1.-tail),edge),aura*aura*.91);
	if (enemy) {
		float glint = smoothstep(.41,.65,q.x*-1.-q.y)*(1.-smoothstep(.3,.78,r));
		ALBEDO += glint*.9;
	}
	if (settings.x > .375) {
		float reach = (magma ? 6.8 : 2.94) * settings.y;
		float t = clamp(q.y / max(reach,.01),0.,1.);
		float x = abs(q.x);
		float width = .46;
		if (magma) {
			float a = 6.283185 * settings.z;
			x = abs(q.x - sin(q.y*2.4-a)*.27*t);
			width = .95 + .16*sin(q.y*3.-a) + .08*cos(q.y*5.-a*2.);
			float lava = sin(q.x*5.+a) * cos(q.y*5.-a);
			float shell = 1.-smoothstep(.49,.82,r+.13*lava);
			ALBEDO = mix(ALBEDO,vec3(1.,.21,.025),body*.59);
			ALBEDO = mix(ALBEDO,vec3(1.,1.,.75),shell);
			float warning = 1.-smoothstep(.04,.19,abs(r-1.52));
			ALBEDO = mix(ALBEDO,vec3(1.,.98,.87),settings.w);
			alpha = max(alpha,settings.w*max(warning,.63*aura));
		}
		// Blend a hot, tapering streak behind the bead in the same quad.
		float plume = (1.-smoothstep(.0,width*(1.-t)+.18,x))*(1.-t)*step(0.,q.y);
		vec3 flame = mix(neon,orange ? vec3(1.,.14,.025) : rim,t);
		if (magma) {
			plume = min(1.,1.65*plume);
			flame = mix(vec3(1.,.14,.025),vec3(1.,.88,.21),plume*plume);
		}
		ALBEDO = mix(ALBEDO,flame,plume*(1.-body));
		alpha = max(alpha,plume);
	}
	ALPHA = alpha;
}
