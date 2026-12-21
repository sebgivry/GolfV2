shader_type spatial;
// Feuillage des arbres stylisés en 2D (demande du 21 déc.) : chaque bouquet de la couronne est une image de
// centaines de petites feuilles dessinées (tools/blender/bouquets_2d.py), toujours tournée vers la caméra, posée à
// sa place dans la couronne (tools/blender/arbres.py, arbres_cartes.json). Les feuilles ont chacune leur normale :
// le même soleil et le même ciel que le reste les éclairent, comme un bouquet en relief. Le tronc reste en 3D.
// Sommets : les 4 coins d'une image au même point (son centre) ; UV = coin (-1..1) ; UV2 = (case de l'atlas,
// rayon) ; COLOR = couleur du bouquet + occlusion ; NORMAL = normale de la couronne à cet endroit.
render_mode unshaded, shadows_disabled, cull_disabled, skip_vertex_transform;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D bouquets : filter_linear_mipmap_anisotropic, repeat_disable; // multiplicateur de teinte (x2), découpe
uniform sampler2D bouquets_n : filter_linear_mipmap, repeat_disable; // normale vue de face, occlusion
uniform float lod1 = 185.0; // au-delà : l'image de l'arbre entier (tree_image.gdshader)
uniform float taille = 1.18; // demi-côté de l'image / rayon du bouquet
uniform float height = 10.0;
uniform int sortie = 0; // précalcul des images lointaines (tools/rendu/imposteurs.gd), comme tree_dessin

varying vec3 w_n;
varying vec3 tint;
varying vec2 rot; // rotation de l'image (cos, sin)
varying vec2 cas_uv;
varying vec3 w_p;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 c = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sxz = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float r = UV2.y * mix(sxz, sy, 0.5) * taille;
	// Vent : le bouquet ondule doucement avec la cime
	float ph = foot.x * 0.13 + foot.z * 0.07;
	float hk = clamp((c.y - foot.y) / max(height * sy, 1.0), 0.0, 1.0);
	c.xz += vec2(sin(TIME * 1.1 + ph), cos(TIME * 0.9 + ph * 1.3)) * 0.006 * height * sy * hk * hk;
	// Rotation propre à chaque bouquet (deux voisins ne se ressemblent pas)
	float a = fract(sin(dot(VERTEX.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.2831853;
	rot = vec2(cos(a), sin(a));
	vec2 coin = UV;
	vec2 q = vec2(coin.x * rot.x - coin.y * rot.y, coin.x * rot.y + coin.y * rot.x);
	vec3 vc = (VIEW_MATRIX * vec4(c, 1.0)).xyz;
	// Caméra tout près d'un bouquet : il s'efface en rétrécissant au lieu de boucher l'écran
	r *= smoothstep(0.6, 1.6, -vc.z / max(r, 0.01));
	vc.xy += q * r;
	float dist = distance(foot, CAMERA_POSITION_WORLD);
	VERTEX = dist >= lod1 ? vec3(0.0, 0.0, 1.0e6) : vc;
	float k = UV2.x;
	cas_uv = vec2(mod(k, 4.0), floor(k / 4.0));
	w_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	w_p = c;
	tint = INSTANCE_CUSTOM.rgb;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	// Coin de l'image (UV interpolé de -1 à 1) -> case de l'atlas (haut de l'image = y du coin)
	vec2 st = (cas_uv + vec2(UV.x * 0.5 + 0.5, 0.5 - UV.y * 0.5)) / 4.0;
	// Découpe nette, mais couleur et relief des feuilles un peu adoucis (moins de scintillement au loin)
	float flou = clamp((distance(CAMERA_POSITION_WORLD, w_p) - 30.0) / 40.0, 0.0, 1.5); // de près : net
	vec4 col = texture(bouquets, st);
	col.rgb = texture(bouquets, st, flou).rgb;
	vec4 nm = texture(bouquets_n, st, flou);
	// Normale de la feuille, vue de face, tournée avec l'image, puis dans le monde
	vec3 nv = nm.xyz * 2.0 - 1.0;
	nv.xy = vec2(nv.x * rot.x - nv.y * rot.y, nv.x * rot.y + nv.y * rot.x);
	vec3 nfw = normalize((INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz);
	vec3 n = normalize(nfw + w_n * 0.30);
	float ao = COLOR.a * mix(0.55, 1.0, nm.a);
	vec3 alb = COLOR.rgb * tint * col.rgb * 2.0;
	ALBEDO = alb * foliage_light(n, normalize(CAMERA_POSITION_WORLD - w_p), ao);
	if (sortie > 0) {
		vec3 v = sortie == 1 ? alb : (sortie == 2 ? n * 0.5 + 0.5 : vec3(ao, 1.0, 0.0));
		ALBEDO = sortie == 1 ? v : mix(v / 12.92, pow((v + 0.055) / 1.055, vec3(2.4)), step(0.04045, v));
	}
	ALPHA = col.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
