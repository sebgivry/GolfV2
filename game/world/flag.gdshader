shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;
// Fanion qui flotte : vagues qui partent du mât, plis plus sombres, bord au vent plus libre.

#include "res://game/world/look.gdshaderinc"

uniform vec4 color : source_color = vec4(0.86, 0.12, 0.10, 1.0);
uniform vec4 band : source_color = vec4(0.98, 0.96, 0.92, 1.0);

varying float fold;

void vertex() {
	float x = VERTEX.x / 0.55; // 0 au mât, 1 au bout
	float ph = x * 7.5 - TIME * 4.2;
	VERTEX.z += sin(ph) * 0.05 * x + sin(TIME * 1.3 + x * 2.0) * 0.025 * x;
	VERTEX.y -= x * x * 0.03;
	fold = cos(ph) * x;
}

void fragment() {
	// Bande claire horizontale au milieu (fanion bicolore, comme sur les vrais parcours)
	float mid = step(abs(UV.y - 0.5), 0.12);
	vec3 alb = mix(color.rgb, band.rgb, mid);
	float l = 0.82 + 0.28 * fold;
	ALBEDO = alb * l * (FRONT_FACING ? 1.0 : 0.85);
}
