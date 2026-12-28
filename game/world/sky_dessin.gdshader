shader_type sky;
// Ciel du style dessin : dégradé peint ici (aucune bande, aucune image à compresser) et cumulus modelés dans Blender
// (tools/blender/ciel_dessin.py : R lumière, V opacité), éclairés par le même soleil que le parcours. Ils dérivent lentement.

uniform sampler2D nuages : filter_linear, repeat_enable;
uniform vec3 sun_dir = vec3(-0.7018, 0.4067, -0.5848);
uniform vec3 zenith : source_color = vec3(0.08, 0.34, 0.80);
uniform vec3 milieu : source_color = vec3(0.24, 0.57, 0.93);
uniform vec3 horizon : source_color = vec3(0.74, 0.87, 0.97);
uniform vec3 ombre : source_color = vec3(0.53, 0.67, 0.87);
uniform vec3 clair : source_color = vec3(0.98, 0.965, 0.92);

void sky() {
	vec3 d = EYEDIR;
	float y = max(d.y, 0.0);
	// (28 déc.) Le bleu monte plus vite au-dessus de l'horizon : en portrait, on ne voit guère que le bas du ciel
	vec3 c = mix(horizon, milieu, smoothstep(-0.02, 0.17, y));
	c = mix(c, zenith, smoothstep(0.22, 0.90, y));
	// Halo chaud autour du soleil
	float s = max(dot(d, normalize(sun_dir)), 0.0);
	c += vec3(1.0, 0.80, 0.50) * (0.14 * pow(s, 6.0) + 0.5 * pow(s, 90.0));
	float e = asin(clamp(d.y, 0.0, 1.0)) / (TAU / 6.0);
	if (e < 1.0) {
		vec2 uv = vec2(atan(d.x, -d.z) / TAU + 0.5 + TIME * 0.00025, 1.0 - e);
		vec2 n = textureLod(nuages, vec2(uv.x, clamp(uv.y, 0.001, 0.999)), 0.0).rg;
		vec3 nc = mix(ombre, clair, pow(n.r, 0.85));
		// Les nuages lointains se fondent dans la brume
		float loin = 1.0 - smoothstep(0.02, 0.28, y);
		nc = mix(nc, horizon, loin * 0.55);
		c = mix(c, nc, n.g * mix(0.97, 0.75, loin) * (1.0 - smoothstep(0.88, 1.0, e)));
	}
	COLOR = d.y < 0.0 ? horizon : c;
}