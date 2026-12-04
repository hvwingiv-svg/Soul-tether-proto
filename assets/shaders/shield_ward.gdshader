shader_type canvas_item;
render_mode unshaded;

// Spirit Shield / Ward Bubble Shader (Luminous Fantasy — Healer)
// Pure UV-based hexagonal honeycomb lattice + rotating runic rings + crystalline
// Fresnel rim glow. Works cleanly on any Sprite2D, ColorRect, or procedural quad.

uniform vec4 rim_color : source_color = vec4(0.36, 0.94, 1.0, 1.0);
uniform vec4 core_glow_color : source_color = vec4(0.86, 0.99, 1.0, 1.0);
uniform vec4 fill_color : source_color = vec4(0.16, 0.52, 0.86, 0.26);
uniform float hex_scale : hint_range(3.0, 18.0) = 7.5;
uniform float shield_strength : hint_range(0.0, 1.0) = 1.0;
uniform float hit_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float rotation_speed : hint_range(-4.0, 4.0) = 0.85;
uniform float shimmer_speed : hint_range(0.0, 8.0) = 2.2;
uniform float line_thickness : hint_range(0.02, 0.2) = 0.075;

const float TWO_PI = 6.2831853;

// Signed distance to nearest hexagonal cell border (0.0 at center, 0.5 at edge)
vec4 hex_coords(vec2 uv) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(uv, r) - h;
	vec2 b = mod(uv - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	vec2 id = uv - gv;

	vec2 p = abs(gv);
	float edge_dist = max(dot(p, normalize(r)), p.x);
	return vec4(gv.x, gv.y, id.x, 0.5 - edge_dist);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float dist = length(centered);

	// Soft circular ward boundary (radius = 0.96 in normalized space)
	float sphere_mask = 1.0 - smoothstep(0.91, 0.98, dist);
	if (sphere_mask <= 0.001) {
		COLOR = vec4(0.0);
	} else {
		// Subtle spherical lens curvature so the hex lattice wraps like a 3D spirit bubble
		float bulge = 1.0 + 0.22 * dist * dist;
		vec2 curved_uv = centered * bulge;

		// Hexagonal spirit lattice
		vec4 hc = hex_coords(curved_uv * hex_scale + vec2(0.0, -TIME * 0.28));
		float hex_edge = 1.0 - smoothstep(0.0, line_thickness, hc.w);
		float cell_phase = hash12(floor(curved_uv * hex_scale + vec2(0.5))) * TWO_PI;
		float cell_twinkle = 0.55 + 0.45 * sin(TIME * shimmer_speed + cell_phase);

		// Diagonal crystalline energy sheen sweeping across the barrier
		float sweep_pos = fract(TIME * 0.38) * 3.4 - 1.7;
		float sheen = exp(-pow((centered.x + centered.y * 0.65 - sweep_pos) * 3.8, 2.0));

		// Rotating runic ring notches near the inner perimeter
		float angle = atan(centered.y, centered.x);
		float rot_angle = angle + TIME * rotation_speed;
		float rune_band = smoothstep(0.045, 0.0, abs(dist - 0.80));
		float rune_segments = smoothstep(0.15, 0.45, sin(rot_angle * 12.0));
		float rune_ticks = smoothstep(0.62, 0.88, cos(rot_angle * 6.0));
		float rune_ring = rune_band * (0.35 + 0.65 * rune_segments);

		// Counter-rotating sacred diamond nodes at radius 0.68
		float inner_angle = angle - TIME * rotation_speed * 1.35;
		float inner_band = smoothstep(0.03, 0.0, abs(dist - 0.68));
		float inner_nodes = inner_band * smoothstep(0.76, 0.96, cos(inner_angle * 8.0));

		// Fresnel-style luminous crystalline rim
		float fresnel = pow(clamp(dist / 0.96, 0.0, 1.0), 2.75);
		float outer_rim = smoothstep(0.84, 0.95, dist) * sphere_mask;
		float pulse = 0.90 + 0.10 * sin(TIME * 3.5);

		// Hex lattice fades stronger toward rim and brightens sharply on impact
		float hex_vis = hex_edge * (0.28 + 0.72 * fresnel) * (0.65 + 0.35 * cell_twinkle + hit_pulse * 1.25);

		// Compose luminous spirit ward color
		vec3 col = fill_color.rgb * (0.75 + 0.45 * sheen);
		col = mix(col, rim_color.rgb, clamp(fresnel * 0.85 + hex_vis * 0.85 + rune_ring * 0.75, 0.0, 1.0));
		col = mix(col, core_glow_color.rgb, clamp(outer_rim * 0.92 + inner_nodes * 0.9 + rune_ticks * rune_band * 0.75 + sheen * 0.35 + hit_pulse * 0.65, 0.0, 1.0));
		col *= (1.0 + hit_pulse * 0.65) * pulse * COLOR.rgb;

		float base_alpha = fill_color.a * (0.65 + 0.35 * fresnel);
		float feature_alpha = fresnel * 0.52 + outer_rim * 0.78 + hex_vis * 0.58 + rune_ring * 0.42 + inner_nodes * 0.55 + sheen * 0.22 + hit_pulse * 0.38;
		float final_alpha = clamp((base_alpha + feature_alpha) * sphere_mask * shield_strength * COLOR.a, 0.0, 1.0);

		COLOR = vec4(col, final_alpha);
	}
}
