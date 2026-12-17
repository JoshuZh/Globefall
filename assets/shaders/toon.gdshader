// Soft 3-band cel shading. Colour comes from the shared palette texture via
// UV (row 0 lit, row 1 glowing). Meshes without the palette use `tint`.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D palette : source_color, filter_nearest;
uniform bool use_palette = true;
uniform vec4 tint : source_color = vec4(1.0);
uniform float band_soft = 0.04;
// 0.37 / 0.69 / 1.0 match the reference's three-step ramp.
uniform vec3 bands = vec3(0.37, 0.69, 1.0);

void fragment() {
	vec3 c = use_palette ? texture(palette, vec2(UV.x, 0.25)).rgb : tint.rgb;
	bool glow = use_palette && UV.y > 0.5;
	ALBEDO = glow ? vec3(0.0) : c;
	EMISSION = glow ? c * 1.4 : vec3(0.0);
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}

void light() {
	float v = dot(NORMAL, LIGHT) * ATTENUATION;
	float b = mix(bands.x, bands.y, smoothstep(0.0, band_soft, v));
	b = mix(b, bands.z, smoothstep(0.45, 0.45 + band_soft, v));
	DIFFUSE_LIGHT += LIGHT_COLOR * b / PI;
}
