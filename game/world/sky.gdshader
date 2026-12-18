shader_type sky;
// Ciel photo (panorama Poly Haven, tools/ciel/make_sky.py) : moitié haute du panorama, zénith en haut,
// horizon en bas. Le panorama est tourné pour que son soleil soit dans la direction du soleil du jeu.
// Sous l'horizon : la couleur de la brume (cachée par le sol et la lisière).

uniform sampler2D sky_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(-0.6659, 0.4994, -0.5549);
uniform float sun_u = 0.597; // colonne du soleil dans le panorama
uniform vec3 haze = vec3(0.62, 0.70, 0.78); // brume de l'horizon (linéaire)
uniform float exposure = 1.0;


void sky() {
	vec3 d = EYEDIR;
	vec3 sd = normalize(sun_dir);
	float az = atan(d.z, d.x);
	float az_s = atan(sd.z, sd.x);
	float u = fract((az - az_s) / TAU + sun_u);
	float e = asin(clamp(d.y, 0.0, 1.0));
	float v = 1.0 - e / (TAU * 0.25);
	// Même niveau de détail partout (la couture u = 0 / 1 ferait un trait avec les dérivées)
	vec3 c = textureLod(sky_tex, vec2(u, min(v, 0.995)), 0.0).rgb * exposure;
	// Le bas du ciel se fond dans la brume de l'horizon (même couleur que celle du loin du parcours)
	c = mix(c, haze, (1.0 - smoothstep(0.0, 0.10, d.y)) * 0.6);
	if (d.y < 0.0) {
		c = haze;
	}
	COLOR = c;
}
