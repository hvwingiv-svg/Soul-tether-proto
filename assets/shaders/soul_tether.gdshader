shader_type canvas_item;
render_mode blend_add, unshaded;

// Soul Tether — Animated Ethereal Energy-Ribbon Shader
// Designed for Line2D / ribbon meshes connecting Muscle and Healer.
// Renders scrolling soul-wisp noise, harmonic sine pulses, an incandescent
// inner core, and a soft cyan-to-violet outer bloom falloff.

uniform vec4 core_color : source_color = vec4(0.94, 0.90, 1.0, 1.0);
uniform vec4 mid_color : source_color = vec4(0.42, 0.86, 1.0, 1.0);
uniform vec4 outer_color : source_color = vec4(0.56, 0.36, 0.96, 1.0);
uniform float scroll_speed : hint_range(-8.0, 8.0) = 1.75;
uniform float pulse_speed : hint_range(0.0, 12.0) = 3.4;
uniform float noise_scale : hint_range(1.0, 24.0) = 6.5;
uniform float core_width : hint_range(0.05, 0.5) = 0.16;
uniform float glow_intensity : hint_range(0.2, 4.0) = 1.6;
uniform float stretch_factor : hint_range(0.0, 1.0) = 0.0;
uniform float edge_fade : hint_range(0.0, 0.3) = 0.06;

const float TWO_PI = 6.2831853;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);

	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));

	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm_soul(vec2 p) {
	float v = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 3; i++) {
		v += amp * value_noise(p);
		p = p * 2.04 + vec2(13.7, 7.3);
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float vertex_alpha = COLOR.a;

	// Distance from ribbon centerline (UV.y = 0.5 is center, 0.0 and 1.0 are outer edges)
	float dy = abs(UV.y - 0.5) * 2.0;

	// Harmonic transverse sine wave that tightens slightly as the tether stretches
	float wave_amp = mix(0.11, 0.035, stretch_factor);
	float wave_a = sin(UV.x * TWO_PI * 3.0 - TIME * pulse_speed) * wave_amp;
	float wave_b = sin(UV.x * TWO_PI * 5.0 + TIME * (pulse_speed * 0.72)) * (wave_amp * 0.45);
	float shifted_dy = abs((UV.y - 0.5) + wave_a + wave_b) * 2.0;

	// Counter-scrolling ethereal soul-noise wisps along the ribbon
	vec2 n_uv_a = vec2(UV.x * noise_scale - TIME * scroll_speed, UV.y * 2.4);
	vec2 n_uv_b = vec2(UV.x * (noise_scale * 0.65) + TIME * (scroll_speed * 0.55), UV.y * 3.2 + 4.1);
	float wisp_a = fbm_soul(n_uv_a);
	float wisp_b = fbm_soul(n_uv_b);
	float wisp = clamp(wisp_a * 0.65 + wisp_b * 0.55, 0.0, 1.0);

	// Traveling energy pulse packets flowing between Muscle and Healer
	float packet_a = pow(0.5 + 0.5 * sin(UV.x * TWO_PI * 2.0 - TIME * pulse_speed * 1.15), 4.0);
	float packet_b = pow(0.5 + 0.5 * sin(UV.x * TWO_PI * 1.5 + TIME * pulse_speed * 0.85), 5.0);
	float pulse = 0.78 + 0.35 * packet_a + 0.25 * packet_b;

	// Soft outer bloom falloff + luminous crisp core
	float outer_falloff = pow(clamp(1.0 - dy, 0.0, 1.0), 2.15);
	float mid_ribbon = smoothstep(0.92, 0.14, shifted_dy + (wisp - 0.5) * 0.32);
	float core_ribbon = smoothstep(core_width * 2.4, core_width * 0.2, shifted_dy + (wisp_a - 0.5) * 0.14);

	// Secondary braided energy filament weaving around the core
	float strand_y = 0.5 + sin(UV.x * TWO_PI * 4.0 - TIME * pulse_speed * 1.4) * mix(0.24, 0.10, stretch_factor);
	float strand_mask = smoothstep(0.16, 0.02, abs(UV.y - strand_y)) * (0.45 + 0.55 * wisp_b);

	// Gentle fade at ribbon anchor tips
	float tip_fade = 1.0;
	if (edge_fade > 0.001) {
		tip_fade = smoothstep(0.0, edge_fade, UV.x) * smoothstep(1.0, 1.0 - edge_fade, UV.x);
	}

	// Blend outer violet aura -> luminous cyan body -> incandescent pale core
	vec3 rgb = mix(outer_color.rgb, mid_color.rgb, clamp(mid_ribbon * 0.85 + wisp * 0.25, 0.0, 1.0));
	rgb = mix(rgb, core_color.rgb, clamp(core_ribbon * 0.92 + strand_mask * 0.45, 0.0, 1.0));
	rgb *= COLOR.rgb * tex.rgb * pulse * glow_intensity;

	float ribbon_alpha = clamp(
		outer_falloff * (0.38 + 0.52 * wisp) + mid_ribbon * 0.48 + core_ribbon * 0.65 + strand_mask * 0.32,
		0.0,
		1.0
	);

	float final_alpha = ribbon_alpha * tip_fade * tex.a * vertex_alpha;
	COLOR = vec4(rgb, final_alpha);
}
