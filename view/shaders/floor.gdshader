shader_type spatial;
// Deck slabs. What the floor looks like is read from the deck's state texture (one texel
// per cell: R grime, G effluent, B refuse, A smog), so stains and puddles are the sim's
// numbers, blended smoothly between cells.

#include "res://view/shaders/noise.gdshaderinc"

uniform sampler2D state_tex : filter_linear, repeat_disable;
uniform sampler2D overlay_tex : filter_nearest, repeat_disable;
uniform vec2 hive_min;
uniform vec2 hive_size = vec2(1.0);
uniform vec3 base_color : source_color = vec3(0.21, 0.215, 0.23);
uniform float wet_scale = 40.0;
uniform float overlay_on = 0.0;

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = (wpos.xz - hive_min) / hive_size;
	vec4 st = texture(state_tex, uv);
	float grime = st.r;
	float blotch = fbm(wpos.xz * 0.22);
	float grain = fbm(wpos.xz * 1.9 + 31.0);

	// Bare deck: metal plates, 4 m square, with seams.
	vec2 plate = fract(wpos.xz / 4.0);
	float seam = 1.0 - smoothstep(0.0, 0.035, min(min(plate.x, plate.y), min(1.0 - plate.x, 1.0 - plate.y)));
	vec3 col = base_color * (0.86 + 0.28 * grain) * (1.0 - 0.45 * seam);
	float rough = 0.75;

	if (wnormal.y > 0.5) {
		// Grime spreads in blotches and fills in as it builds up.
		float gmask = smoothstep(0.75 - grime * 0.95, 1.05 - grime * 0.95, blotch * 0.7 + grain * 0.3 + grime * 0.25);
		vec3 dirt = mix(vec3(0.060, 0.050, 0.040), vec3(0.26, 0.13, 0.055), grain);
		col = mix(col, dirt, gmask * 0.9);
		// Litter where refuse lies thin (the heaps themselves are models).
		vec2 scrap = floor(wpos.xz * 2.2);
		float much = clamp(st.b / 60.0, 0.0, 1.0);
		float litter = step(0.985 - 0.05 * much, hash21(scrap)) * step(1.0, st.b);
		col = mix(col, vec3(0.16, 0.13, 0.09) * (0.5 + 0.7 * hash21(scrap + 3.0)), litter * 0.7);
		// Standing effluent: a film first in the low spots of the noise, then everywhere.
		// Dark and glossy, so it reads as wet muck and picks up the lamps.
		float depth = 1.0 - exp(-st.g / wet_scale);
		float puddle = smoothstep(0.5, 0.62, depth * 0.95 + blotch * 0.5);
		vec3 sludge = mix(vec3(0.016, 0.014, 0.009), vec3(0.045, 0.036, 0.018), grain);
		col = mix(col, sludge, puddle * 0.96);
		rough = mix(rough + 0.15 * gmask, 0.2, puddle);
	} else {
		// Slab edges: drips run down from whatever is on top.
		float drip = fbm(vec2((wpos.x + wpos.z) * 1.3, wpos.y * 0.25));
		col = mix(col * 0.7, vec3(0.09, 0.07, 0.04), clamp(grime * 1.5 * drip + grime * 0.3, 0.0, 1.0));
	}

	vec4 ov = texture(overlay_tex, uv);
	col = mix(col, ov.rgb, ov.a * overlay_on * 0.82);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.1;
	SPECULAR = 0.35;
	EMISSION = ov.rgb * ov.a * overlay_on * 0.35;
}
