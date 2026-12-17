// Moody gradient sky: deep indigo above, dusky violet, warm horizon.
shader_type sky;

uniform vec4 top_color : source_color = vec4(0.18, 0.165, 0.333, 1.0);
uniform vec4 mid_color : source_color = vec4(0.541, 0.361, 0.525, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.914, 0.635, 0.486, 1.0);
uniform vec4 ground_color : source_color = vec4(0.22, 0.16, 0.26, 1.0);
uniform float sun_glow = 0.35;

void sky() {
	float y = EYEDIR.y;
	vec3 c;
	if (y >= 0.0) {
		c = y < 0.3 ? mix(horizon_color.rgb, mid_color.rgb, y / 0.3)
				: mix(mid_color.rgb, top_color.rgb, clamp((y - 0.3) / 0.6, 0.0, 1.0));
	} else {
		c = mix(horizon_color.rgb * 0.6, ground_color.rgb, clamp(-y * 5.0, 0.0, 1.0));
	}
	if (LIGHT0_ENABLED) {
		float s = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		c += horizon_color.rgb * sun_glow * pow(s, 12.0);
	}
	COLOR = c;
}
