shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// 0 = turf, 1 = blades, 2 = flowers and leafy plants, 3 = stones.
// The sun is stationary while the whole meadow rotates below it. Bake
// lighting into vertex colours each frame, including the cool limb.
uniform int layer = 0;
uniform bool flight_shadow = false;
uniform vec3 center = vec3(0.);
uniform vec3 sun = vec3(-.59,.74,.34);
varying vec3 tint;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz - center;
	vec3 up = normalize(p);
	float variation = COLOR.a;
	float height = UV.y;
	if (layer == 1 || layer == 2) {
		float wind = sin(dot(p, vec3(3.,1.,2.)) + TIME * 1.9)
			+ .55*sin(dot(p,vec3(7.,4.,-3.)) + TIME * 2.7);
		VERTEX.x += .015 * wind * height * height;
	}
	float sunlit = dot(up,sun);
	float edge = 1. - clamp(dot(up, normalize(CAMERA_POSITION_WORLD - center - 2.*up)), 0., 1.);
	edge = edge * edge * edge;
	float day = smoothstep(-.72, .96, sunlit);
	vec3 color;
	if (layer < 2) {
		vec3 turf = mix(vec3(.031,.236,.32),vec3(.092,.6,.343),smoothstep(-.86,.34,sunlit));
		turf = mix(turf,vec3(.727,.88,.251),smoothstep(.07,1.1,sunlit));
		if (layer == 1) {
			float hue = variation*.63 + COLOR.r*.37;
			turf += (hue-.5)*vec3(.21,.11,-.085);
			color = turf * (.82+.27*height) * (.93 + COLOR.g*.13);
			color += height * vec3(.108,.08,.034) * (.6+.4*day);
		} else {
			float patch = sin(dot(VERTEX,vec3(4.5,1.,-4.)))*sin(dot(VERTEX,vec3(5.,-7.,2.)));
			color = turf*(.88+.074*patch);
		}
	} else {
		vec3 normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
		float directional = dot(normal,sun);
		float shade = layer == 3 ? clamp(.69+.44*directional,.42,1.05)
				: .85+.20*max(-.4,directional);
		color = COLOR.rgb * mix(vec3(.59,.76,.9),vec3(1.055,1.015,.93),day) * shade;
		if (layer == 3) {
			color *= .56+.44*smoothstep(-.01,.65,height);
		} else {
			color *= mix(vec3(1.),vec3(1.02,.68,.73),variation);
			color *= .75+.25*smoothstep(.06,.67,height);
		}
	}
	color = mix(color,vec3(.23,1.,.92),.48*edge);
	tint = color + edge*mix(vec3(.04,.15,.2),vec3(.32,.25,.17),day);
	// Player stays on the camera axis. Shade the moving terrain in world space.
	if (flight_shadow && p.z > 0.) {
		vec2 offset = (p.xy - vec2(.074,-.096))*vec2(1.,1.14);
		float shadow = 1.-smoothstep(.001,.051,dot(offset,offset));
		tint *= vec3(1.) - shadow*vec3(.46,.40,.27);
	}
}

void fragment() {
	ALBEDO = tint;
}
