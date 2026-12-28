shader_type canvas_item;

// An analogue clock with a diameter of 32 units

const float SIZE = 36.0;
const float RING_RADIUS = 14.5;
const float RING_WIDTH = 3.0;
const float HAND_WIDTH = 4.0;

// Clockwise angles from the top, in radians
uniform float hour_angle;
uniform float minute_angle;

float hand(vec2 point, float angle, float hand_length) {
	vec2 direction = vec2(sin(angle), -cos(angle));
	float along = dot(point, direction);
	float across = abs(dot(point, vec2(direction.y, -direction.x)));
	return max(across - HAND_WIDTH / 2.0, max(along - hand_length, -along - HAND_WIDTH / 2.0));
}

void fragment() {
	vec2 point = (UV - 0.5) * SIZE;
	float ring = abs(length(point) - RING_RADIUS) - RING_WIDTH / 2.0;
	float hands = min(hand(point, hour_angle, 10.0), hand(point, minute_angle, RING_RADIUS));
	COLOR.a *= clamp(0.5 - min(ring, hands) / fwidth(point.x), 0.0, 1.0);
}
