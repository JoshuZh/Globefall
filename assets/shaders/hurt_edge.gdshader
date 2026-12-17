shader_type canvas_item;
// Red edge when you get hurt (feel pass). strength 0..1 fades it out.

uniform float strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float d = distance(UV, vec2(0.5));
	float edge = smoothstep(0.32, 0.75, d);
	COLOR = vec4(0.85, 0.05, 0.05, edge * strength * 0.75);
}
