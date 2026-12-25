shader_type spatial;
// Intérieur du trou, comme un vrai : brins de gazon au bord, 2,5 cm de terre découpée, puis le gobelet
// de plastique blanc et son fond percé pour le poteau. L'ombre du soleil est calculée (un croissant de
// lumière sur la paroi opposée au soleil) : pas de carte d'ombre, donc presque gratuit sur téléphone.
render_mode cull_front, unshaded, shadows_disabled;

uniform float depth = 0.1;
uniform float radius = 0.054;
const vec3 SUN_DIR = vec3(-0.7018, 0.4067, -0.5848); // vers le soleil (golf_world.gd)
const float SOIL = 0.025; // épaisseur de terre au-dessus du gobelet

varying vec3 lp;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

float noise(float x) {
	float i = floor(x);
	return mix(hash(i), hash(i + 1.0), smoothstep(0.0, 1.0, x - i));
}

void vertex() {
	lp = VERTEX; // y de +depth/2 (haut) à -depth/2 (fond)
}

void fragment() {
	float d = depth * 0.5 - lp.y; // profondeur sous le gazon
	float r = length(lp.xz);
	vec2 rn = lp.xz / max(r, 1e-4);
	float a = atan(lp.z, lp.x);
	float px = max(fwidth(d), 1e-5);
	vec3 c;
	float lit = 0.0;
	if (d > depth - 0.0005) {
		// Le fond : plastique dans l'ombre, percé au centre pour le poteau
		c = vec3(0.60, 0.61, 0.58) * (0.62 - 0.30 * smoothstep(0.55, 1.0, r / radius));
		c = mix(vec3(0.02), c, smoothstep(0.012, 0.0145, r));
	} else {
		float soil_n = noise(a * 34.0 + floor(d * 260.0) * 7.1);
		vec3 soil = mix(vec3(0.125, 0.075, 0.040), vec3(0.235, 0.150, 0.085), soil_n);
		// Le gobelet : blanc cassé, un peu plus sombre vers le fond, bourrelet net en haut
		vec3 liner = vec3(0.80, 0.81, 0.78);
		liner *= 1.0 - 0.38 * smoothstep(SOIL, depth, d);
		liner *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, 0.006, d - SOIL)); // ombre sous la terre
		c = mix(soil, liner, smoothstep(-px, px, d - SOIL - 0.0015 * (noise(a * 11.0) - 0.5)));
		// Les brins coupés au bord
		float blade = 0.004 + 0.006 * noise(a * 26.0);
		vec3 grass = mix(vec3(0.10, 0.20, 0.035), vec3(0.16, 0.32, 0.06), noise(a * 40.0));
		c = mix(grass, c, smoothstep(-px, px + 0.001, d - blade));
		// Soleil : la lumière entre par-dessus le bord et descend sur la paroi d'en face
		vec2 lh = normalize(SUN_DIR.xz);
		float reach = max(-2.0 * radius * dot(rn, lh), 0.0) * SUN_DIR.y / length(SUN_DIR.xz);
		lit = smoothstep(-0.003 - px, 0.003 + px, reach - d);
	}
	float sky = mix(0.60, 0.17, smoothstep(0.0, depth * 0.8, d)); // lumière du ciel : le trou reste sombre, il se lit de loin
	ALBEDO = c * (vec3(0.92, 0.98, 1.08) * sky + vec3(1.0, 0.94, 0.82) * 0.50 * lit);
}
