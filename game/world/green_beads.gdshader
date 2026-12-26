shader_type spatial;
// Perles de lecture du green (game/world/green_hints.gd) : chaque point glisse vers le bas de la pente, sur 70 cm au
// plus, puis recommence. INSTANCE_CUSTOM : pente en x, pente en z, départ. Tout est calculé par sommet.
render_mode unshaded, shadows_disabled, cull_disabled, blend_mix;

varying float fade;

void vertex() {
	vec2 g = INSTANCE_CUSTOM.xy;
	float s = length(g);
	float t = fract(TIME * 0.45 + INSTANCE_CUSTOM.z);
	// Distance parcourue : proportionnelle à la pente, plafonnée ; sur du plat, la perle ne bouge pas
	vec2 d = s > 0.0005 ? -g / s * min(s * 22.0, 0.7) * t : vec2(0.0);
	VERTEX.xz += d;
	VERTEX.y += dot(g, d);
	fade = s > 0.004 ? smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.7, 1.0, t)) : 0.45;
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = mix(vec3(1.0), vec3(0.02, 0.10, 0.05), smoothstep(0.62, 0.72, r));
	ALPHA = fade * (1.0 - smoothstep(0.86, 1.0, r));
}
