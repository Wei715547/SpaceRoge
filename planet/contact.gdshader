shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, world_vertex_coords, fog_disabled;

uniform vec3 center = vec3(0.);
uniform vec3 sun = vec3(-.59,.74,.34);
varying float shade;

void vertex() {
	vec3 up = normalize(MODEL_MATRIX[3].xyz - center);
	float reach = length(MODEL_MATRIX[0].xyz);
	float light = dot(up,sun);
	vec3 toward_light = sun - light*up;
	// Wrap the projecting tile onto the curved planet. Shift and stretch it
	// away from the sun, keeping a little ambient occlusion on the dark side.
	vec3 delta = VERTEX - MODEL_MATRIX[3].xyz;
	float offset = (reach*.32 - dot(delta,toward_light)*.36)*smoothstep(-.3,.7,light);
	VERTEX = center + normalize(VERTEX - center - offset*toward_light)*2.036;
	shade = .29 + .26*smoothstep(-.45,.55,light);
}

void fragment() {
	vec2 q = UV*2. - 1.;
	ALBEDO = vec3(.012,.12,.18);
	ALPHA = (1. - smoothstep(.04,1.,dot(q,q))) * shade;
}
