shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Active only during a roll. Ship and center are kept clear, UI is drawn later.
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform vec2 direction = vec2(0.,-1.);
uniform vec2 origin = vec2(.5);
uniform float power = 0.;

void fragment() {
	vec2 p = SCREEN_UV - origin;
	vec2 axis = max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y) / SCREEN_PIXEL_SIZE;
	float r = length(p * axis);
	float s = power*smoothstep(.045,.35,r);
	vec2 shift = s * (.034*p + direction*.016/axis);
	vec3 c0 = texture(scene,SCREEN_UV).rgb;
	vec3 c1 = texture(scene,SCREEN_UV-shift*.34).rgb;
	vec3 c2 = texture(scene,SCREEN_UV-shift*.7).rgb;
	vec3 c3 = texture(scene,SCREEN_UV-shift).rgb;
	vec3 c4 = texture(scene,SCREEN_UV+shift*.27).rgb;
	vec3 color = c0*.32+c1*.21+c2*.17+c3*.12+c4*.18;
	color.rb += vec2(c4.r-c3.r,c3.b-c4.b)*.19*s;
	color *= 1.-.15*s;
	color += vec3(.018,.064,.123)*s;
	COLOR = vec4(color,1.);
}
