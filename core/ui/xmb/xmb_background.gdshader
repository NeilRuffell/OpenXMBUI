shader_type canvas_item;
render_mode unshaded;

uniform vec3 top_left;
uniform vec3 top_right;
uniform vec3 bottom_left;
uniform vec3 bottom_right;
// Light in the middle of the upper and the lower edge during the day
uniform float day_light = 0.16;
uniform vec3 night_left;
uniform vec3 night_right;
// Brightness from top to bottom at night
uniform sampler2D night_gradient : filter_linear, repeat_disable;
// How much darker the upper half is between day and night
uniform float dusk_depth = 1.0;
uniform float daylight : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D ribbon : filter_linear, repeat_disable;
uniform sampler2D blurred_ribbon : filter_linear, repeat_disable;
// How much of the blurred ribbon is visible
uniform float blur_mix : hint_range(0.0, 1.0) = 0.0;
uniform float ribbon_opacity = 1.0;
uniform float brightness = 1.0;

float random(vec2 position) {
	return fract(52.9829189 * fract(dot(position, vec2(0.06711056, 0.00583715))));
}

// Samples a texture with a cubic B-spline, which has no visible steps when it is enlarged
float sample_smooth(sampler2D image, vec2 uv) {
	vec2 size = vec2(textureSize(image, 0));
	vec2 position = uv * size - 0.5;
	vec2 f = fract(position);
	vec2 center = position - f + 0.5;
	vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
	vec2 w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
	vec2 w3 = f * f * f / 6.0;
	vec2 w2 = 1.0 - w0 - w1 - w3;
	vec2 low_weight = w0 + w1;
	vec2 low = (center - 1.0 + w1 / low_weight) / size;
	vec2 high = (center + 1.0 + w3 / (w2 + w3)) / size;
	float top = mix(texture(image, vec2(high.x, low.y)).r, texture(image, low).r, low_weight.x);
	float bottom = mix(texture(image, high).r, texture(image, vec2(low.x, high.y)).r, low_weight.x);
	return mix(bottom, top, low_weight.y);
}

vec3 get_day(vec2 uv) {
	vec3 color = mix(mix(top_left, top_right, uv.x), mix(bottom_left, bottom_right, uv.x), uv.y);
	float middle = 1.0 - pow(abs(uv.x * 2.0 - 1.0), 1.6);
	float edges = exp(-uv.y * 5.0) + exp((uv.y - 1.0) * 6.0);
	return color + day_light * middle * edges;
}

vec3 get_night(vec2 uv) {
	float side = uv.x * 2.0 - 1.05;
	vec3 color = mix(night_left, night_right, uv.x) * texture(night_gradient, uv.yy).r;
	return color * (1.0 - 0.17 * side * side);
}

// A texture that is not visible is not drawn either. After its size has changed, it contains
// arbitrary data until it is drawn again. This can be NaN, which remains even if it is
// multiplied by zero, so the texture must not be used at all.
float get_ribbon_light(vec2 uv) {
	if (blur_mix <= 0.0) {
		return sample_smooth(ribbon, uv);
	}
	if (blur_mix >= 1.0) {
		return sample_smooth(blurred_ribbon, uv);
	}
	return mix(sample_smooth(ribbon, uv), sample_smooth(blurred_ribbon, uv), blur_mix);
}

void fragment() {
	vec3 color = mix(get_night(UV), get_day(UV), daylight);
	float light = get_ribbon_light(UV);
	color -= dusk_depth * daylight * (1.0 - daylight) * max(1.0 - UV.y * 1.8, 0.0);
	color = (max(color, 0.0) + light * ribbon_opacity) * brightness;
	// The dither is one step of an 8 bit channel, which hides the banding
	COLOR = vec4(color + (random(FRAGCOORD.xy) - 0.5) / 255.0, 1.0);
}
