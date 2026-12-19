shader_type spatial;
// Intérieur du trou : liner blanc en haut, puis paroi de terre sombre, de plus en plus sombre vers le fond.
render_mode cull_disabled;

uniform float depth = 0.1;

varying float yl;

void vertex() {
	yl = VERTEX.y; // de +depth/2 (haut) à -depth/2 (fond)
}

void fragment() {
	float from_top = depth * 0.5 - yl;
	vec3 liner = vec3(0.74, 0.75, 0.70); // blanc cassé : un blanc pur faisait un « pot » en relief
	vec3 dirt = mix(vec3(0.16, 0.12, 0.08), vec3(0.03, 0.03, 0.02), smoothstep(0.0, depth, from_top));
	ALBEDO = from_top < 0.012 ? liner : dirt;
	ROUGHNESS = 0.9;
}
