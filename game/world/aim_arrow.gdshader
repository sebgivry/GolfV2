shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
// Flèche de visée au sol : chevrons qui avancent doucement de la balle vers la cible (purement visuel).
// UV.x : en travers (0 à 1), UV.y : mètres depuis la balle. COLOR.a : fondu aux deux bouts.

uniform vec3 tint : source_color = vec3(1.0, 0.92, 0.35);

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0; // 0 au centre, 1 au bord
	float v = UV.y * 0.55 - TIME * 0.8;
	float chev = fract(v + x * 0.35); // chevrons en V tournés vers l'avant
	float band = smoothstep(0.0, 0.08, chev) * (1.0 - smoothstep(0.42, 0.5, chev));
	float edge = 1.0 - smoothstep(0.8, 1.0, x);
	ALBEDO = tint;
	ALPHA = band * edge * COLOR.a * 0.85;
}
