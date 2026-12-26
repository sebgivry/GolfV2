// Feuillage dégagé : une couronne d'arbre entre la caméra et la balle se replie (sommets seulement, rien de plus par
// pixel). Le tronc reste : on sait qu'on est sous un arbre, mais on voit sa balle (vidéo du 26 déc., 1 min 12).
global uniform vec4 degage; // xyz : balle ; w : force (0 = arbres normaux)

// 1 = couronne normale, 0 = repliée. cc : centre de la couronne ; rw : ses rayons (m).
float degage_k(vec3 cam, vec3 cc, vec3 rw) {
	vec3 ab = degage.xyz - cam;
	float t = clamp(dot(cc - cam, ab) / max(dot(ab, ab), 0.01), 0.0, 1.0);
	return mix(1.0, smoothstep(1.1, 1.4, length((cam + ab * t - cc) / rw)), degage.w);
}
