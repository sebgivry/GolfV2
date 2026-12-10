shader_type sky;
// Ciel d'été : bleu franc en haut, pâle et laiteux à l'horizon, halo chaud autour du soleil,
// quelques nuages de beau temps (bruit fixe : le ciel n'est redessiné que si la caméra tourne).

uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(-0.6659, 0.4994, -0.5549);

vec3 srgb(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 zenith = srgb(vec3(0.30, 0.56, 0.86));
	vec3 horizon = srgb(vec3(0.78, 0.87, 0.93));
	vec3 c = mix(horizon, zenith, pow(h, 0.45));
	float s = max(dot(d, normalize(sun_dir)), 0.0);
	c += srgb(vec3(1.0, 0.92, 0.75)) * (pow(s, 12.0) * 0.25 + pow(s, 400.0) * 3.0);
	// Nuages : projetés sur un plafond, plus fins vers l'horizon
	if (d.y > 0.01) {
		vec2 uv = d.xz / (d.y + 0.08) * 0.35;
		float n = texture(clouds, uv).a * 0.65 + texture(clouds, uv * 2.7 + 0.31).a * 0.35;
		float cov = smoothstep(0.52, 0.68, n) * smoothstep(0.02, 0.25, d.y);
		vec3 cl = mix(srgb(vec3(0.86, 0.89, 0.93)), vec3(1.0), smoothstep(0.55, 0.75, n));
		c = mix(c, cl, cov * 0.85);
	}
	// Sous l'horizon : la brume
	if (d.y < 0.0) {
		c = horizon;
	}
	COLOR = c;
}
