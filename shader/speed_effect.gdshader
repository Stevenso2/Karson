
shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec3 vignette_color : source_color = vec3(0.005, 0.008, 0.02);
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.85;
uniform float vignette_size : hint_range(0.1, 1.0) = 0.48;
uniform float vignette_softness : hint_range(0.01, 1.0) = 0.55;

void fragment() {
	// Calculate distance from the centre of the screen.
	vec2 centered_uv = UV - vec2(0.5);

	// Correct for the screen aspect ratio.
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	centered_uv.x *= aspect;

	float distance_from_center = length(centered_uv);

	// Create a smooth vignette around the screen edges.
	float inner_edge = vignette_size * 0.5;
	float outer_edge = inner_edge + vignette_softness;

	float vignette = smoothstep(
		inner_edge,
		outer_edge,
		distance_from_center
	);

	// Fade the vignette in with the speed effect.
	float alpha = vignette * vignette_strength * intensity;

	COLOR = vec4(vignette_color, alpha);
}
