shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, blend_mix, depth_draw_never;

// The plane lies along the projectile's 3D tangent. The soft aura is drawn
// in the same pass as the bright core, without full-screen HDR/bloom.
varying vec2 settings;

void vertex() {
	settings = INSTANCE_CUSTOM.xy;
}

void fragment() {
	vec2 q = (UV-.5)*6.;
	bool enemy = settings.x > .5;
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
	ALBEDO = mix(mix(neon,rim,edge),glow,body);
	float alpha = max(max(body*(1.-tail),edge),aura*aura*.91);
	if (enemy) {
		float glint = smoothstep(.41,.65,q.x*-1.-q.y)*(1.-smoothstep(.3,.78,r));
		ALBEDO += glint*.9;
	}
	ALPHA = alpha * settings.y;
}
