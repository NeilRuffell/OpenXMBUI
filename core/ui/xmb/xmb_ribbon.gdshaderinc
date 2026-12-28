// Shape of the ribbon in the background of the XMB. The particles follow it as well.
// Lengths are in units of the reference canvas, with positive Y pointing down.

// Angles that grow at constant rates, in the order of XmbBackground.PERIODS
uniform float phases[12];
uniform float amplitude = 1.0;

// Height of the middle of the ribbon relative to the screen centre
float get_ribbon_height(float x) {
	float q = x / 1920.0;
	// The left end moves less than the rest
	float swing = mix(56.0, 98.0, smoothstep(-0.42, 0.05, q));
	float height = swing * cos(phases[0] - 3.0 * q - 0.35 * sin(phases[3]));
	height += 19.0 * cos(phases[1] - 2.1 * q + 0.8 * sin(phases[2]));
	height += 85.0 * q * sin(phases[2] + 0.6) - 28.0 * q;
	return height * amplitude;
}
