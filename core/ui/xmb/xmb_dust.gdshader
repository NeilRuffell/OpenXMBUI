shader_type canvas_item;
render_mode blend_add, unshaded;

// Small flakes that float around the ribbon and flash while they spin. Everything
// is a function of the index of the flake and the time.

#include "xmb_ribbon.gdshaderinc"

uniform vec2 canvas_size = vec2(1920.0, 1080.0);
// Size of a pixel of the screen on the reference canvas
uniform float pixel_size = 1.0;
// Seconds, wrapped at CYCLE
uniform float time = 0.0;
uniform float drift = 1.0;
uniform float size = 1.0;
uniform float opacity = 1.0;
uniform float color_strength = 1.0;

// All lives and spins repeat a whole number of times in this many seconds
const float CYCLE = 3600.0;
const float TURN = 6.28318531;

varying vec2 place;
varying flat float radius;
varying flat float flash;
varying flat vec3 light;

float random(uint seed) {
	uint state = seed * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return float((word >> 22u) ^ word) / 4294967295.0;
}

// Returns a normally distributed vector
vec2 random_normal(uint seed) {
	float distance = sqrt(-2.0 * log(max(random(seed), 0.00001)));
	float angle = random(seed + 1u) * TURN;
	return distance * vec2(cos(angle), sin(angle));
}

void vertex() {
	uint id = uint(INSTANCE_ID) * 64u;
	float lives = floor(mix(360.0, 900.0, random(id)));
	float life = time * lives / CYCLE + random(id + 1u);
	float age = fract(life);
	float seconds = (age - 0.5) * CYCLE / lives;
	// Every life starts somewhere else
	uint seed = id + 7919u * uint(mod(floor(life), lives));

	float x = (random(seed + 2u) - 0.5) * (canvas_size.x + 120.0);
	vec2 normal = random_normal(seed + 3u);
	// Most flakes stay close to the ribbon, and a few are anywhere on the screen
	bool is_far = random(seed + 5u) < 0.09;
	float height = is_far ? (random(seed + 6u) - 0.5) * canvas_size.y : 10.0 + normal.x * 76.0;
	vec2 velocity = random_normal(seed + 7u) * vec2(15.0, 7.0);
	velocity *= random(seed + 9u) < 0.15 ? 3.5 : 1.0;
	x += velocity.x * drift * seconds;
	float sway = 9.0 * sin(TURN * (age * 1.3 + random(seed + 10u)));
	height += velocity.y * drift * seconds + sway * drift;
	height += get_ribbon_height(x) * (is_far ? 0.25 : 0.88);

	float spins = floor(mix(700.0, 2900.0, random(id + 11u)));
	float spin = TURN * (time * spins / CYCLE + random(id + 12u));
	float shine = random(seed + 13u);
	flash = pow(abs(cos(spin)), 45.0) * shine * shine * 0.95;
	float base = exp(random_normal(seed + 14u).x * 0.62) * 0.062 * (0.45 + 0.75 * abs(sin(spin + 0.6)));
	float visible = smoothstep(0.0, 0.16, age) * smoothstep(1.0, 0.8, age) * opacity;

	// Few flakes are out of focus, which makes them larger and dimmer
	float blur = random(seed + 16u);
	radius = mix(0.85, 1.6, random(seed + 17u)) * size;
	if (blur > 0.985) {
		radius *= 2.6;
		base *= 0.8;
		flash *= 0.15;
	}
	float visible_radius = max(radius, 0.6 * pixel_size);
	base *= pow(radius / visible_radius, 2.0);
	radius = visible_radius;

	// Thin films reflect different colors at different angles
	float hue = random(seed + 18u) + 0.15 * sin(spin);
	vec3 tint = 0.5 + 0.5 * cos(TURN * (hue + vec3(0.0, 0.33, 0.67)));
	float strength = random(seed + 19u);
	light = mix(vec3(1.0), 0.45 + 0.55 * tint, strength * strength * color_strength) * visible;
	light *= base + flash;
	flash *= visible;

	float extent = flash > 0.12 ? 15.0 * size : radius + 1.5 * pixel_size;
	place = VERTEX * extent;
	VERTEX = canvas_size * 0.5 + vec2(x, height) + place;
}

void fragment() {
	float distance = length(place);
	float core = 1.0 - smoothstep(radius - 0.5 * pixel_size, radius + 0.7 * pixel_size, distance);
	float halo = 0.13 * flash * exp(-distance * distance / 34.0);
	COLOR = vec4(light * core + light * halo, 1.0);
}
