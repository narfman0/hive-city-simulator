shader_type spatial;
render_mode cull_disabled;
// Everything that stands on a deck: Synty models (albedo from the pack's atlas) and the plain
// fallback boxes. Grime is not painted on: it is read from the deck's state texture at the
// fragment's place in the hive, so a building in a filthy quarter rots and one two streets
// away does not. It climbs from the floor, streaks down walls and settles as soot on top.

#include "res://view/shaders/noise.gdshaderinc"

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D state_tex : filter_linear, repeat_disable;
uniform sampler2D overlay_tex : filter_nearest, repeat_disable;
uniform vec2 hive_min;
uniform vec2 hive_size = vec2(1.0);
uniform float deck_y = 0.0;
uniform float deck_h = 10.0;
uniform float overlay_on = 0.0;
uniform float grime_gain = 1.0;

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 base = texture(albedo_tex, UV) * tint;
	if (base.a < 0.5) {
		discard;
	}
	vec2 uv = (wpos.xz - hive_min) / hive_size;
	vec4 st = texture(state_tex, uv);
	float g = clamp(st.r * grime_gain, 0.0, 1.0);
	float height = clamp((wpos.y - deck_y) / deck_h, 0.0, 1.0);

	float streak = fbm(vec2((wpos.x + wpos.z) * 0.9, wpos.y * 0.12));
	float patchy = fbm(wpos.xz * 0.6 + wpos.y * 0.37);
	// The tide line of filth creeping up from the floor.
	float tide = 1.0 - smoothstep(g * 0.9 - 0.25, g * 0.9 + 0.1, height + (patchy - 0.5) * 0.25);
	float runs = smoothstep(0.55 - g * 0.35, 0.8 - g * 0.2, streak);
	float soot = max(wnormal.y, 0.0) * 0.6;
	float mask = clamp(g * (0.25 + 0.75 * max(max(tide, runs), soot)) * 1.3, 0.0, 1.0);

	vec3 dirt = mix(vec3(0.055, 0.045, 0.035), vec3(0.27, 0.13, 0.05), patchy);
	vec3 col = mix(base.rgb, dirt, mask * 0.88);
	float grey = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(col, vec3(grey), g * 0.4);
	// Wet at the foot where effluent stands.
	float wet = (1.0 - exp(-st.g / 25.0)) * (1.0 - smoothstep(0.0, 0.12, height));
	col *= 1.0 - 0.45 * wet;

	vec4 ov = texture(overlay_tex, uv);
	col = mix(col, ov.rgb, ov.a * overlay_on * 0.6);
	ALBEDO = col;
	ROUGHNESS = mix(0.7, 0.95, mask);
	METALLIC = 0.0;
	EMISSION = ov.rgb * ov.a * overlay_on * 0.25;
}
