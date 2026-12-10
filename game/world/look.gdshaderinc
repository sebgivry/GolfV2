// L'allure du jeu, partagée par le sol, les arbres et l'eau : palette (en sRGB, comme on la choisit
// à l'écran) et lumière (soleil de l'après-midi, ciel). Un seul réglage pour que tout s'accorde.
// Le soleil vient de derrière le départ, à gauche, 30° au-dessus de l'horizon : c'est la direction
// avec laquelle la carte « ombre » du parcours a été calculée (tools/longchamp/build_longchamp.py, SUN).

const vec3 SUN_DIR = vec3(-0.6659, 0.4994, -0.5549); // vers le soleil
const vec3 SUN_COL = vec3(1.10, 1.02, 0.88);
const float SHADOW_FLOOR = 0.12; // part du soleil qui passe encore sous les arbres

const vec3 FAIRWAY_LIGHT = vec3(0.525, 0.729, 0.282);
const vec3 FAIRWAY_DARK = vec3(0.439, 0.647, 0.220);
const vec3 FIRST_CUT = vec3(0.369, 0.565, 0.204);
const vec3 ROUGH = vec3(0.282, 0.463, 0.173);
const vec3 DEEP_ROUGH = vec3(0.196, 0.345, 0.133);
const vec3 GREEN_LIGHT = vec3(0.557, 0.776, 0.329);
const vec3 GREEN_DARK = vec3(0.494, 0.722, 0.282);
const vec3 COLLAR = vec3(0.400, 0.635, 0.235);
const vec3 SAND = vec3(0.850, 0.790, 0.630);
const vec3 MUD = vec3(0.180, 0.200, 0.130);

vec3 srgb(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

// Lumière du ciel selon l'orientation : bleutée d'en haut, verdâtre (herbe) d'en bas.
vec3 sky_light(vec3 n) {
	return mix(vec3(0.26, 0.29, 0.22), vec3(0.50, 0.56, 0.66), n.y * 0.5 + 0.5);
}
