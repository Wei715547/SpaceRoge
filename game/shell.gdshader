shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, fog_disabled;
uniform float bomb_phase = 1.;
uniform vec3 source = vec3(0.,0.,1.);
uniform float bomb_radius = 1.23;
varying vec3 edge;
varying vec3 outward;

void vertex() {
	edge = COLOR.rgb;
	outward = normalize(VERTEX);
}

void fragment() {
	float f = clamp(dot(NORMAL,VIEW), 0., 1.);
	vec3 b = smoothstep(vec3(0.), fwidth(edge)*.85, edge);
	float net = 1. - min(b.x,min(b.y,b.z));
	float rim = pow(1. - f, 2.2);
	vec3 tint = mix(vec3(.46,.84,1.), vec3(.84,.98,1.), net*.72 + rim*.28);
	float alpha = .018 + rim*.18 + smoothstep(.85,1.,rim)*.38 + (.021+.24*pow(1.-f,1.35))*net;
	if (bomb_phase < 1.) {
		// Keep the front tied to the detonation position as the globe turns.
		float r = acos(clamp(dot(normalize(outward),source),-1.,1.))/bomb_radius;
		float progress = 1.-pow(1.-min(1.,bomb_phase*1.55),2.);
		float delta = abs(r-progress);
		float fade = 1.-smoothstep(.52,1.,bomb_phase);
		float front = (1.-smoothstep(.007,.042,delta))*fade;
		float bloom = (1.-smoothstep(.0,.26,delta))*fade;
		float surface = (1.-smoothstep(progress-.3,progress,r))*(1.-bomb_phase);
		float area = (1.-smoothstep(.99,1.025,r));
		float flash = area*clamp(front+.48*bloom+surface*(.32+net*.52),0.,1.);
		tint = mix(tint, mix(vec3(.77,.20,1.),vec3(1.,.89,1.),front),min(1.,flash*3.));
		alpha = max(alpha,flash);
	}
	ALBEDO = tint;
	ALPHA = alpha;
}
