shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 primary_color : source_color = vec4(0.86, 0.08, 0.12, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.10, 0.10, 0.13, 1.0);
uniform vec4 accent_color : source_color = vec4(1.0, 0.84, 0.14, 1.0);
uniform float metallic_val : hint_range(0.0, 1.0) = 0.58;
uniform float roughness_val : hint_range(0.02, 1.0) = 0.12;
uniform float clearcoat_val : hint_range(0.0, 1.0) = 0.94;
uniform float clearcoat_rough : hint_range(0.01, 1.0) = 0.04;
uniform float damage_val : hint_range(0.0, 1.0) = 0.0;
uniform float wetness_val : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = primary_color.rgb;
	float diag = UV.x * 0.72 + UV.y * 0.68;
	if (diag > 0.72 && diag < 0.87) {
		col = secondary_color.rgb;
	} else if (diag >= 0.87 && diag < 0.92) {
		col = accent_color.rgb;
	}
	if (abs(UV.x - 0.5) < 0.026) {
		col = mix(col, accent_color.rgb, 0.88);
	}
	// Subtle metallic flake & damage scuff
	float flake = step(0.84, hash21(floor(world_pos.xz * 220.0 + world_pos.y * 160.0))) * 0.08;
	float scuff = clamp(damage_val * 1.35 - hash21(floor(UV * 44.0)) * 0.65, 0.0, 1.0);
	col = mix(col + vec3(flake * (1.0 - scuff)), vec3(0.08, 0.085, 0.10), scuff * 0.72);

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.5);
	ALBEDO = col;
	METALLIC = metallic_val * (1.0 - scuff * 0.5);
	ROUGHNESS = clamp(mix(roughness_val, 0.05, wetness_val) + scuff * 0.45, 0.03, 0.95);
	CLEARCOAT = clearcoat_val * (1.0 - scuff * 0.75);
	CLEARCOAT_ROUGHNESS = mix(clearcoat_rough, 0.02, wetness_val);
	SPECULAR = 0.72;
	EMISSION = mix(vec3(1.0), accent_color.rgb, 0.35) * fresnel * (0.08 + wetness_val * 0.12);
}
