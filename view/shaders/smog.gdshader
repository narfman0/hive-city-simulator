shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
// A haze sheet hung across a deck. Density is the smog channel of the deck's state texture,
// broken up with drifting noise. Two or three of these at different heights read as a layer.

#include "res://view/shaders/noise.gdshaderinc"

uniform sampler2D state_tex : filter_linear, repeat_disable;
uniform vec2 hive_min;
uniform vec2 hive_size = vec2(1.0);
uniform float smog_scale = 120.0;
uniform float seed = 0.0;
uniform float strength = 0.5;
uniform vec3 smog_color : source_color = vec3(0.13, 0.105, 0.06);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = (wpos.xz - hive_min) / hive_size;
	float s = texture(state_tex, uv).a;
	float dens = 1.0 - exp(-s / smog_scale);
	float n = fbm(wpos.xz * 0.045 + vec2(TIME * 0.035, TIME * 0.02) + seed);
	float wisps = smoothstep(0.25, 0.75, n);
	ALBEDO = smog_color * (0.8 + 0.4 * n);
	ALPHA = clamp(dens * (0.25 + 0.75 * wisps) * strength, 0.0, 0.5);
}
