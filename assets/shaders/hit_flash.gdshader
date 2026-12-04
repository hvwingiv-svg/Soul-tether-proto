shader_type canvas_item;

// Impact Hit-Flash & Forge-Amber Rim-Highlight Shader
// Crisp white/amber hit feedback for characters, bosses, and breakable props.
// At flash_amount = 0.0, renders the sprite completely unmodified.

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.97, 0.88, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.64, 0.20, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.9;
uniform float rim_thickness : hint_range(0.5, 4.0) = 1.6;
uniform float glow_boost : hint_range(1.0, 2.5) = 1.35;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec4 base = tex * COLOR;

	if (flash_amount <= 0.001 || base.a <= 0.001) {
		COLOR = base;
	} else {
		// Detect silhouette rim by sampling 4 cardinal alpha neighbors
		vec2 px = TEXTURE_PIXEL_SIZE * rim_thickness;
		float a_up = texture(TEXTURE, UV + vec2(0.0, -px.y)).a;
		float a_down = texture(TEXTURE, UV + vec2(0.0, px.y)).a;
		float a_left = texture(TEXTURE, UV + vec2(-px.x, 0.0)).a;
		float a_right = texture(TEXTURE, UV + vec2(px.x, 0.0)).a;
		float min_neighbor = min(min(a_up, a_down), min(a_left, a_right));

		// Rim is 1.0 along silhouette edges and 0.0 deep inside the solid interior
		float rim_mask = clamp((tex.a - min_neighbor) * 1.6, 0.0, 1.0);

		// Crisp white incandescent interior + warm forge-amber edge highlight
		vec3 core_hit = flash_color.rgb * glow_boost;
		vec3 rim_hit = rim_color.rgb * (glow_boost * 1.15);
		vec3 target_rgb = mix(core_hit, rim_hit, clamp(rim_mask * rim_strength, 0.0, 1.0));

		// Smoothly blend from original sprite color to hit-flash silhouette
		vec3 final_rgb = mix(base.rgb, target_rgb, clamp(flash_amount, 0.0, 1.0));
		COLOR = vec4(final_rgb, base.a);
	}
}
