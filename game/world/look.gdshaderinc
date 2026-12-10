// L'allure du jeu, partagée par le sol, les arbres et l'eau : palette (en sRGB, comme on la choisit
// à l'écran) et lumière (soleil de l'après-midi, ciel). Un seul réglage pour que tout s'accorde.
// Le soleil vient de derrière le départ, à gauche, 30° au-dessus de l'horizon : c'est la direction
// avec laquelle la carte « ombre » du parcours a été calculée (tools/longchamp/build_longchamp.py, SUN).

const vec3 SUN_DIR = vec3(-0.6659, 0.4994, -0.5549); // vers le soleil
const vec3 SUN_COL = vec3(1.10, 1.02, 0.88);
const float SHADOW_FLOOR = 0.12; // part du soleil qui passe encore sous les arbres

const vec3 FAIRWAY_LIGHT = vec3(0.463, 0.667, 0.259);
const vec3 FAIRWAY_DARK = vec3(0.400, 0.596, 0.216);
const vec3 FIRST_CUT = vec3(0.361, 0.549, 0.204);
const vec3 ROUGH = vec3(0.306, 0.478, 0.176);
const vec3 DEEP_ROUGH = vec3(0.259, 0.408, 0.157);
const vec3 GREEN_LIGHT = vec3(0.502, 0.722, 0.290);
const vec3 GREEN_DARK = vec3(0.459, 0.671, 0.255);
const vec3 COLLAR = vec3(0.416, 0.627, 0.235);
const vec3 SAND = vec3(0.890, 0.839, 0.690);
const vec3 MUD = vec3(0.180, 0.200, 0.130);

vec3 srgb(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

// Lumière du ciel selon l'orientation : bleutée d'en haut, verdâtre (herbe) d'en bas.
vec3 sky_light(vec3 n) {
	return mix(vec3(0.26, 0.29, 0.22), vec3(0.50, 0.56, 0.66), n.y * 0.5 + 0.5);
}
