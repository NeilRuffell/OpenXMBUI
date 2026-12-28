shader_type canvas_item;

// A box with a light that fades from its edges to the inside. It has no right
// edge, because it continues outside of the screen.

uniform vec2 size;
// Free space around the box, for antialiasing
uniform float margin = 2.0;
uniform float corner_radius = 5.0;
uniform float edge_width = 8.0;
uniform float edge_opacity = 0.4;
uniform float fill_opacity = 0.4;

void fragment() {
	vec2 point = UV * size - margin;
	vec2 edge = vec2(point.x, min(point.y, size.y - 2.0 * margin - point.y));
	vec2 fade = max(1.0 - max(edge, 0.0) / edge_width, 0.0);
	float light = min(dot(fade, fade), 1.0) * edge_opacity;

	float outside = length(max(corner_radius - edge, 0.0)) - corner_radius;
	float coverage = clamp(0.5 - outside / fwidth(point.x), 0.0, 1.0);

	float opacity = 1.0 - (1.0 - fill_opacity) * (1.0 - light);
	COLOR = vec4(vec3(light / max(opacity, 0.001)), opacity * coverage);
}
