shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 road_tint : source_color = vec4(0.20, 0.21, 0.23, 1.0);
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float rain_amount : hint_range(0.0, 1.0) = 0.0;
uniform float track_length = 1200.0;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float grain = vnoise(world_pos.xz * 3.8) * 0.06 + hash21(floor(world_pos.xz * 26.0)) * 0.04;
	vec3 albedo = road_tint.rgb + vec3(grain - 0.04);

	// Rubbered-in racing groove
	float u_c = abs(UV.x - 0.5) * 2.0;
	float groove = exp(-pow((u_c - 0.22) * 4.8, 2.0)) + exp(-pow(u_c * 5.5, 2.0)) * 0.45;
	albedo *= (1.0 - clamp(groove, 0.0, 1.0) * 0.24);

	// Crisp white track edge lines
	float edge_line = smoothstep(0.91, 0.935, u_c) * (1.0 - smoothstep(0.96, 0.985, u_c));
	albedo = mix(albedo, vec3(0.92, 0.93, 0.95), edge_line * 0.88);

	// Puddle mask & raindrop ripples
	float p_noise = vnoise(world_pos.xz * 0.055) * 0.65 + vnoise(world_pos.xz * 0.15) * 0.35;
	float puddle = smoothstep(0.46, 0.68, p_noise) * wetness;
	float damp = clamp(wetness * 0.72 + puddle * 0.5, 0.0, 1.0);
	albedo *= mix(1.0, 0.44, damp);

	if (rain_amount > 0.05 && puddle > 0.05) {
		vec2 cell = floor(world_pos.xz * 2.1);
		vec2 loc = fract(world_pos.xz * 2.1) - 0.5;
		float rnd = hash21(cell);
		float t = fract(TIME * 1.2 + rnd);
		float dist = length(loc);
		float ring = sin((dist - t * 0.46) * 38.0) * exp(-dist * 7.0) * (1.0 - t);
		albedo += vec3(0.08, 0.10, 0.13) * max(0.0, ring) * puddle * rain_amount;
	}

	ALBEDO = albedo;
	METALLIC = mix(0.04, 0.22, puddle);
	ROUGHNESS = mix(0.76 - groove * 0.12, 0.07, clamp(puddle * 1.15 + wetness * 0.35, 0.0, 1.0));
	SPECULAR = mix(0.42, 0.92, damp);
}
