shader_type canvas_item;
render_mode blend_add, unshaded;

// A sheet of translucent fabric that is seen almost from the side. It is wider than
// it looks, because it is folded many times. Every layer adds light. The sheet is
// brightest where it is seen edge-on, which is the case along all folds.

#include "xmb_ribbon.gdshaderinc"

// Size of the visible area on the reference canvas
uniform vec2 canvas_size = vec2(1920.0, 1080.0);
// Vertical size of the folds
uniform float thickness = 1.0;
// Light of a layer that is seen from the front and from the side
uniform float layer_light = 0.06;
uniform float edge_light = 0.23;
uniform float edge_sharpness = 1.8;

// How far the sheet extends vertically and in depth per unit of its width
varying vec2 slope;
varying float across;
varying float shade;

const float TURN = 6.28318531;

void vertex() {
	float x = (VERTEX.x - 0.5) * canvas_size.x;
	float q = x / 1920.0;
	float v = VERTEX.y;
	float a = TURN * v;

	// Places where the folds are close together travel along the ribbon
	float size = 1.0 + 0.3 * sin(phases[8] - 4.4 * q) + 0.16 * sin(phases[3] + 8.1 * q + 1.0) + 0.22 * q;
	size *= thickness;

	// Folds of different widths that slide over each other
	const vec4 FOLDS = vec4(1.0, 2.15, 3.7, 5.6);
	vec4 waves = FOLDS * a + vec4(
		phases[4] + 2.3 * q + 0.9 * sin(phases[9] + 3.0 * q),
		phases[5] - 3.4 * q + 0.8 * sin(phases[4] - 4.0 * q),
		phases[6] + 5.2 * q + 0.7 * sin(phases[8] + 5.0 * q),
		phases[7] - 6.3 * q + 0.9 * sin(phases[11] - 2.0 * q));
	vec4 heights = vec4(25.0, 20.0, 13.0, 7.0) * size;
	float y = dot(heights, sin(waves));
	float dy = dot(heights * FOLDS, cos(waves)) * TURN;

	// One side of the sheet spreads out from time to time and gets very faint
	float spread = smoothstep(0.1, 1.0, 0.5 + 0.5 * sin(phases[10] - 2.7 * q + 0.8));
	float reach = (25.0 + 120.0 * spread) * (0.75 + 0.8 * smoothstep(-0.5, 0.5, q));
	y -= reach * v * v * v;
	dy -= reach * 3.0 * v * v;

	float dz = 190.0 + 120.0 * sin(1.4 * a + phases[7] - 3.0 * q) + 60.0 * sin(3.1 * a - phases[9] + 6.0 * q);

	slope = vec2(dy, dz);
	across = v;
	shade = 1.0 + 0.28 * sin(phases[11] + 3.9 * q + 2.2 * a) - 0.55 * spread * v * v;
	VERTEX.y = 0.5 + (get_ribbon_height(x) + y) / canvas_size.y;
}

void fragment() {
	float facing = abs(slope.x) / max(length(slope), 0.001);
	float light = layer_light + edge_light * pow(1.0 - facing, edge_sharpness);
	light *= smoothstep(0.0, 0.1, across) * smoothstep(1.0, 0.72, across) * shade;
	COLOR = vec4(vec3(max(light, 0.0)), 1.0);
}
