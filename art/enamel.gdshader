shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;

// Blender's Pigment attribute is linear in glTF. Each UV column selects the
// finish of a painted face while keeping the miniature on a single surface.
uniform bool batched = false;
uniform bool boss_model = false;
uniform float boss_spin = 0.;
uniform float furnace : hint_range(0,1) = 0.;
varying vec2 state;
varying float electric;
uniform float flash : hint_range(0,1) = 0.;
uniform float throttle : hint_range(0,1) = 0.;
uniform float flicker = 0.;
varying vec3 paint;
varying vec3 local;

void vertex() {
	state = batched ? INSTANCE_CUSTOM.xy : vec2(flash,throttle);
	electric = batched ? INSTANCE_CUSTOM.z : 0.;
	paint = pow(max(COLOR.rgb,vec3(0.)), vec3(1./2.2));
	// The beetle monarch's exposed chest crystal pulses after his second lap.
	if (furnace > 0. && VERTEX.z > .24) {
		float heat = (1.-smoothstep(.10,.23,length(VERTEX.xy-vec2(0.,-.33)))) * furnace;
		paint += vec3(1.4,.82,.32) * heat;
	}
	// Only the outer gun ring rotates. The crown and face stay upright.
	if (boss_model && UV.y > .93) {
		float s = sin(boss_spin);
		float c = cos(boss_spin);
		mat2 spin = mat2(vec2(c,s),vec2(-s,c));
		VERTEX.xy = spin * VERTEX.xy;
		NORMAL.xy = spin * NORMAL.xy;
	}
	local = mat3(MODELVIEW_MATRIX)*VERTEX;
	if (UV.x > .4 && UV.x < .5) {
		float aft = clamp((-.657 - VERTEX.y) / .415, 0., 1.);
		VERTEX.y -= aft * (.64 * state.y + .048 * flicker);
	}
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	vec3 l = normalize(vec3(-.54,.68,.57));
	vec3 r = reflect(-v,n);
	float edge = clamp(dot(n,v),0.,1.);
	float sun = dot(n,l);
	float spec = max(0.,dot(r,l));
	float key = smoothstep(-.29,.68,sun);
	float strip = smoothstep(.37,.49,r.y)-smoothstep(.52,.66,r.y);
	float fresnel = pow(1.-edge,3.);
	float finish = floor(UV.x*10.);
	vec3 c = paint;

	if (finish == 0. || finish == 5.) {
		float facing = dot(normalize(local),v);
		if (finish == 0.) {
			c *= mix(vec3(.40,.39,.65),vec3(1.26,1.24,1.27),key);
			c += vec3(.21,.17,.14)*pow(spec,8.);
			c += .08 * smoothstep(.75,.82,sun);
		} else {
			c += vec3(.16,.14,.02)*max(sun,0.);
		}
		c *= .34 + .66*smoothstep(.06,.4,facing);
		if (electric > 0.) {
			if (finish == 5.) {
				c = mix(vec3(.66,.19,1.),vec3(1.,.95,1.),.58*electric + paint.g);
			} else {
				c = c * vec3(1.06,.60,1.48) + vec3(.18,.015,.32)*electric;
				c += vec3(.66,.29,.95)*(1.-smoothstep(.06,.54,facing))*electric;
				c += vec3(.65,.38,.96)*pow(spec,10.);
			}
		}
	} else if (finish == 3.) {
		// Curved canopy reflecting the cool sky, dark horizon and warm meadow.
		float y = r.y-r.x*.24;
		c = mix(vec3(.017,.065,.22),vec3(.04,.75,.95),smoothstep(-.54,.86,y));
		c += vec3(.20,.20,.13)*smoothstep(.055,.093,y);
		c = mix(c,vec3(.18,.93,1.),fresnel);
		c += vec3(.34,.37,.41)*strip*.35;
		c += vec3(1.,.94,.86)*smoothstep(.948,.978,spec);
		c += .7*smoothstep(.985,.998,dot(r,normalize(vec3(.25,.76,.58))));
	} else if (finish == 4.) {
		c += vec3(.04,.12,.13)*state.y + .09*edge;
	} else if (finish == 6.) {
		c *= .80+.29*key;
		c += vec3(.67,.54,.65)*smoothstep(.74,.91,sun);
		c += strip*.19+vec3(.08,.10,.11)*smoothstep(.87,.99,cos(dot(local.xy,vec2(7.,-4.))));
		c *= .55+.45*smoothstep(.04,.38,edge);
	} else if (finish == 9.) {
		c = vec3(.065,.052,.162);
	} else if (finish == 8.) {
		c *= .83+.23*key;
		c += edge*.08+state.y*.39;
	} else {
		// Twin highlights, a crisp paint terminator and blue reflected light.
		float metal = float(finish == 7.);
		float gloss = finish == 2. ? .04 : .28+.39*metal;
		float band = smoothstep(-.06,.04,sun);
		c *= mix(vec3(.43,.44,.64),vec3(1.09,1.054,1.02),key*.73+band*.27);
		c *= .84+.18*edge;
		c += vec3(.13,.22,.35)*fresnel;
		c += vec3(.81,.88,.97)*strip*(.046+.23*metal);
		c += vec3(1.,.96,.89)*gloss*(.58*pow(spec,8.)+1.36*pow(spec,46.));
		c = mix(vec3(.066,.059,.15),c,smoothstep(.07,.27,edge));
	}
	ALBEDO = mix(c,vec3(1.),state.x);
}
