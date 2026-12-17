// Full-screen pass: crunchy pixel filter plus even dark outlines.
// Outlines come from depth and normal edges, measured on the same pixel grid,
// so they are always exactly one (big) pixel wide.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;
uniform float pixel_size = 3.0;      // 1 = filter off
uniform float outline_px = 2.0;      // outline width when the filter is off
uniform float color_steps = 24.0;    // crunch when filter is on: levels per channel (0 = off)
uniform vec4 ink : source_color = vec4(0.078, 0.063, 0.122, 1.0);
uniform float depth_edge = 0.08;
uniform float normal_edge = 0.4;
uniform float dither = 0.4;           // 0 = no dither, 1 = full ordered dither

const float BAYER[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 view = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -view.z / view.w;
}

void fragment() {
	vec2 cell = vec2(pixel_size) / VIEWPORT_SIZE;
	vec2 uv = pixel_size > 1.0 ? (floor(SCREEN_UV / cell) + 0.5) * cell : SCREEN_UV;
	vec2 step_uv = vec2(max(pixel_size, outline_px)) / VIEWPORT_SIZE;
	float d = linear_depth(uv, INV_PROJECTION_MATRIX);
	vec3 n = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	float edge = 0.0;
	vec2 dirs[4] = vec2[](vec2(1, 0), vec2(-1, 0), vec2(0, 1), vec2(0, -1));
	for (int i = 0; i < 4; i++) {
		vec2 nuv = uv + dirs[i] * step_uv;
		float nd = linear_depth(nuv, INV_PROJECTION_MATRIX);
		// Silhouette: draw on the far side of the edge only, so width stays even.
		if ((d - nd) / nd > depth_edge) {
			edge = 1.0;
		}
		vec3 nn = texture(normal_tex, nuv).xyz * 2.0 - 1.0;
		if (d < 900.0 && nd < 900.0 && dot(n, nn) < normal_edge && d >= nd) {
			edge = 1.0;
		}
	}
	vec3 col = texture(screen_tex, uv).rgb;
	if (color_steps > 0.0 && pixel_size > 1.0) {
		// Ordered dither on the big-pixel grid, then fewer colour levels.
		ivec2 cellpos = ivec2(floor(SCREEN_UV / cell));
		float threshold = (BAYER[(cellpos.y % 4) * 4 + (cellpos.x % 4)] / 16.0 - 0.5) * dither;
		col = floor(col * color_steps + 0.5 + threshold) / color_steps;
	}
	ALBEDO = mix(col, ink.rgb, edge);
}
