shader_type canvas_item;

// A translucent box with round corners, lighter edges and a narrow shadow

uniform vec2 size;
// Free space around the box, which contains the shadow
uniform float margin = 3.0;
uniform float corner_radius = 4.0;
// Color of the box from top to bottom
uniform sampler2D fill : source_color, filter_linear, repeat_disable;
uniform float edge_light = 0.08;
uniform float shadow_opacity = 0.35;

void fragment() {
	vec2 point = UV * size;
	vec2 half_size = size / 2.0 - margin;
	vec2 corner = abs(point - size / 2.0) - half_size + corner_radius;
	float outside = length(max(corner, 0.0)) + min(max(corner.x, corner.y), 0.0) - corner_radius;
	float pixel = fwidth(point.x);
	float coverage = clamp(0.5 - outside / pixel, 0.0, 1.0);

	vec4 box = texture(fill, vec2((point.y - margin) / (size.y - 2.0 * margin), 0.5));
	box.rgb += edge_light * clamp(1.0 + outside, 0.0, 1.0);
	float shadow = shadow_opacity * clamp(1.0 - outside / margin, 0.0, 1.0);
	float opacity = mix(shadow, box.a, coverage);
	COLOR = vec4(box.rgb * coverage * box.a / max(opacity, 0.001), opacity);
}
