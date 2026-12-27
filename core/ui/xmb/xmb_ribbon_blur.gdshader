shader_type canvas_item;
render_mode blend_disabled, unshaded;

uniform sampler2D ribbon : filter_linear, repeat_disable;
// Standard deviation in pixels of this pass
uniform float deviation = 1.0;

const int RADIUS = 6;

void fragment() {
	// Two and a half deviations are visible. Samples between pixels cover two of them.
	float distance = max(deviation * 2.5 / float(RADIUS), 0.01);
	vec2 pixel = 1.0 / vec2(textureSize(ribbon, 0));
	float sum = 0.0;
	float total = 0.0;
	for (int y = -RADIUS; y <= RADIUS; y++) {
		for (int x = -RADIUS; x <= RADIUS; x++) {
			vec2 offset = vec2(float(x), float(y)) * distance;
			float weight = exp(-dot(offset, offset) / (2.0 * deviation * deviation + 0.0001));
			sum += texture(ribbon, UV + offset * pixel).r * weight;
			total += weight;
		}
	}
	COLOR = vec4(vec3(sum / total), 1.0);
}
