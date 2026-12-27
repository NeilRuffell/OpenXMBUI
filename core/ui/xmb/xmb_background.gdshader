shader_type canvas_item;

uniform sampler2D gradient : filter_linear, repeat_disable;

float random(vec2 position) {
	return fract(52.9829189 * fract(dot(position, vec2(0.06711056, 0.00583715))));
}

void fragment() {
	vec3 color = texture(gradient, vec2(UV.y, 0.5)).rgb;
	// The dither is one step of an 8 bit channel, which hides the banding
	COLOR = vec4(color + (random(FRAGCOORD.xy) - 0.5) / 255.0, 1.0);
}
