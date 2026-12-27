shader_type canvas_item;

// Shades the silhouette of an icon as a slightly translucent, bevelled body.
// Lengths are in units of the 128x128 artboard.

const int STYLE_DOME = 1;
const int STYLE_FADE = 2;
const float ARTBOARD = 128.0;
const int TAPS = 12;

instance uniform int style = 0;

uniform vec3 body_color;
uniform float body_opacity;
uniform float bevel_width;
uniform float bevel_shade;
uniform float bevel_light;
uniform float glint_strength;
uniform float glint_sharpness;
uniform vec2 light_direction;
uniform vec2 glint_direction;
uniform float dome_strength;

void fragment() {
	vec4 modulation = COLOR;
	float texture_size = float(textureSize(TEXTURE, 0).x);
	float screen_lod = log2(max(length(dFdx(UV)) * texture_size, 1.0));
	float alpha = textureLod(TEXTURE, UV, max(screen_lod - 0.5, 0.0)).a;

	float radius = bevel_width / ARTBOARD;
	float bevel_lod = max(screen_lod, log2(radius * texture_size * 0.35));

	// Find the direction to the nearest edge, and its nearness: 0 is further
	// away than the radius, 1 is on the edge
	vec2 normal = vec2(0.0);
	float nearness = 0.0;
	for (int i = 0; i < TAPS; i++) {
		float angle = TAU * float(i) / float(TAPS);
		vec2 tap = vec2(cos(angle), sin(angle));
		float empty = 2.0
			- textureLod(TEXTURE, UV + tap * radius, bevel_lod).a
			- textureLod(TEXTURE, UV + tap * radius * 0.5, bevel_lod).a;
		normal += tap * empty;
		nearness += empty / float(TAPS);
	}
	// Thin parts have edges on opposite sides that cancel each other out
	float slope = min(length(normal) / float(TAPS) * 2.0, 1.0);
	normal /= max(length(normal), 0.001);
	nearness = min(nearness, 1.0);

	float shade = 1.0;
	float glint = 0.0;
	if (style == STYLE_DOME) {
		shade += dome_strength * dot(UV * 2.0 - 1.0, light_direction);
	} else {
		float ridge = 4.0 * nearness * (1.0 - nearness);
		shade -= bevel_shade * smoothstep(0.1, 0.9, nearness);
		shade += bevel_light * ridge * max(dot(normal, light_direction), 0.0);
		glint = pow(max(dot(normal, glint_direction), 0.0), glint_sharpness);
		glint *= glint_strength * slope * smoothstep(0.55, 0.95, nearness);
	}
	vec3 light = body_color * shade + glint;
	float opacity = max(body_opacity, max(light.r, max(light.g, light.b)));
	light /= opacity;
	if (style == STYLE_FADE) {
		light = vec3(1.0);
		opacity = 1.0 - smoothstep(0.35, 0.8, UV.x);
	}

	COLOR = vec4(light, alpha * min(opacity, 1.0)) * modulation;
}
