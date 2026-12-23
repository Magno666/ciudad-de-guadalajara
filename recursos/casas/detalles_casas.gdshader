shader_type spatial;
// Detalles de las casas (scripts/casas/detalles_casas.gd, mallas de kit_casas.gd).
// Material por vértice en UV2.x: 0 pintura (tinte de la instancia = color del muro),
// 1 cantera (tinte de la instancia), 2 herrería, 3 block sin enjarre, 4 concreto,
// 5 color liso (ropa, vidrio), 6 teja. INSTANCE_CUSTOM: rgb = tinte, a = desgaste 0..1.
// Texturas: el atlas de suelos de la ciudad (mismas fotos CC0, nada de VRAM extra),
// proyectadas por posición (las mallas no traen UV).

#include "res://recursos/casas/tono_casas.gdshaderinc"

uniform sampler2D suelos : source_color, filter_linear_mipmap, repeat_disable;
uniform float casillas_suelos = 4.0;
uniform float relleno_suelos = 0.0625;
uniform float metros_textura = 2.5;
uniform float fuerza_desgaste = 1.0;

const int S_CANTERA = 3;
const int S_CONCRETO = 10;
const int S_TEJA = 13;

varying vec3 v_tinte;
varying float v_desgaste;
varying vec3 v_mundo;
varying vec3 v_nm;

void vertex() {
	v_tinte = INSTANCE_CUSTOM.rgb;
	v_desgaste = INSTANCE_CUSTOM.a;
	v_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 foto(int k, vec2 c) {
	vec2 cel = vec2(float(k % 4), float(k / 4));
	float util = 1.0 - 2.0 * relleno_suelos;
	vec2 tam = vec2(textureSize(suelos, 0));
	vec2 dx = dFdx(c) * util / casillas_suelos * tam;
	vec2 dy = dFdy(c) * util / casillas_suelos * tam;
	float lod = 0.5 * log2(max(max(dot(dx, dx), dot(dy, dy)), 1e-8));
	float lod_max = log2(tam.x * relleno_suelos / casillas_suelos) - 0.5;
	vec2 st = (cel + relleno_suelos + fract(c) * util) / casillas_suelos;
	return textureLod(suelos, st, min(lod, lod_max)).rgb;
}

void fragment() {
	int mat = int(UV2.x + 0.5);
	vec3 an = abs(v_nm);
	// coordenada del plano de la cara (metros): horizontal a lo largo de la cara, y vertical
	vec2 pl = an.y > 0.7 ? v_mundo.xz : vec2(an.x > an.z ? v_mundo.z : v_mundo.x, v_mundo.y);
	vec3 col = COLOR.rgb;
	float rug = 0.9;
	float metal = 0.0;
	if (mat == 0) {
		// aplanado pintado: concreto aclarado y teñido con el color del muro
		vec3 c = foto(S_CONCRETO, pl / metros_textura);
		float l = dot(c, vec3(0.3, 0.59, 0.11));
		col *= tono_muro(v_tinte) * mix(vec3(1.0), c / max(l, 0.05), 0.35) * (0.82 + 0.3 * l);
	} else if (mat == 1) {
		col *= v_tinte * foto(S_CANTERA, pl / 1.6) * 1.1;
	} else if (mat == 2) {
		col *= 1.0 + 0.4 * (ruido_casas(pl * 6.0) - 0.5);
		rug = 0.55;
		metal = 0.35;
	} else if (mat == 3) {
		// block de concreto sin enjarre: piezas de 40 x 20 cm a hueso
		vec2 b = pl / vec2(0.4, 0.2);
		b.x += 0.5 * mod(floor(b.y), 2.0);
		vec2 f = fract(b);
		float junta = max(1.0 - smoothstep(0.0, 0.04, min(f.x, 1.0 - f.x)), 1.0 - smoothstep(0.0, 0.08, min(f.y, 1.0 - f.y)));
		vec3 c = foto(S_CONCRETO, pl / 1.2);
		float pieza = hash_casas(floor(b));
		col = mix(c * vec3(0.66, 0.65, 0.62) * (0.88 + 0.2 * pieza), vec3(0.55, 0.53, 0.5), junta * 0.7);
	} else if (mat == 4) {
		col *= foto(S_CONCRETO, pl / metros_textura) * 1.15;
	} else if (mat == 6) {
		col *= foto(S_TEJA, pl / 2.0);
	}
	// desgaste: manchas grandes y escurrimientos verticales en lo pintado y la cantera
	if (mat <= 1 || mat == 3) {
		col *= desgaste_casas(pl, v_mundo.y, v_desgaste * fuerza_desgaste, an.y > 0.7);
	}
	ALBEDO = col;
	ROUGHNESS = rug;
	METALLIC = metal;
}
