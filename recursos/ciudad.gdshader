shader_type spatial;
// Material único de la ciudad (1 draw call por cuadro): atlas de casillas que se repiten.
// UV = coordenada que se repite (fract), UV2 = casilla del atlas (columna, fila).
// Alfa del atlas = máscara de tinte: 1 = se pinta con COLOR (muros), 0 = color propio.
// En calles el alfa marca la pintura (rayas): ahí no se pone el asfalto fotográfico.
//
// Texturas (mapa/generar_texturas.py, fotos CC0 de recursos/fotos_cc0/):
//  - atlas / atlas_normal: casillas de 256 px; atlas_normal guarda R = rugosidad,
//    G = normal Y, A = normal X (convención OpenGL; la Z se reconstruye).
//  - suelos / suelos_normal: 4x4 casillas de 512 px con pisos, terreno, ladrillo y teja
//    (índices S_* abajo, en el orden de SUELOS del generador).
// Sin tangentes: el espacio tangente sale de las derivadas en pantalla (barato y no
// hace falta regenerar los cuadros).
// Terreno (casillas pasto y patio): mezcla por pendiente, altura y ruido de pasto
// verde/seco, tierra roja, roca y terracería, con variación grande para que no se vea
// el patrón repetido de lejos. Ladrillo y teja: muros/azoteas cuyo tinte (COLOR) es el
// de ladrillo/teja de mapa/config_mapa.json (colores_fachada / colores_azotea).

// Casas realistas (docs/casas.md): tono apagado de la pintura, manchas,
// escurrimientos, salpicado de lodo abajo, plantas bajas variadas (puerta, portón,
// cortina pintada) y guarniciones pintadas. Apagado = como antes (para comparar).
#include "res://recursos/casas/tono_casas.gdshaderinc"
uniform bool casas_realistas = true;
uniform float metros_piso = 3.3;          // altura_por_piso de mapa/config_mapa.json
uniform vec3 color_guarnicion = vec3(0.72, 0.71, 0.68);  // relleno.color_guarnicion
uniform float prob_puerta = 0.4;          // de las cortinas genéricas: puerta con ventana
uniform float prob_porton = 0.3;          // portón de herrería (el resto: cortina pintada)
uniform float salpicado = 0.3;            // oscurecimiento del lodo al pie del muro
uniform float guarnicion_amarilla = 0.22; // tramos de guarnición pintados
uniform float guarnicion_blanca = 0.1;
uniform float guarnicion_roja = 0.05;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_normal : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D suelos : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D suelos_normal : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 casillas = vec2(16.0, 8.0); // columnas, filas del atlas
uniform float relleno = 0.0625;   // fracción de la casilla que es relleno por lado (16/256)
uniform float casillas_suelos = 4.0;    // el atlas de suelos es de 4x4
uniform float relleno_suelos = 0.0625;  // 32/512

// Tintes reconocidos (deben coincidir con mapa/config_mapa.json).
uniform vec3 tinte_ladrillo = vec3(0.72, 0.42, 0.32);
uniform vec3 tinte_teja = vec3(0.7, 0.36, 0.28);
// Metros por unidad de UV (sección "texturas" de mapa/config_mapa.json).
uniform float metros_pasto = 4.0;   // parques
uniform float metros_monte = 12.0;  // terreno natural (barranca, cerros)
uniform float metros_patio = 5.0;
uniform float metros_calle = 8.0;   // largo_raya_calle_m
uniform float metros_concreto = 2.5; // guarniciones/zócalos (proyección por posición)
// Terreno: pendiente = 1 - normal.y (0 = plano; 0.04 ≈ 30 %, 0.3 ≈ 45°).
uniform vec2 pendiente_tierra = vec2(0.05, 0.14);
uniform vec2 pendiente_roca = vec2(0.16, 0.27);
// Altura (m, relativa a la Catedral): abajo de altura_verde.x más verde (fondo de barranca).
uniform vec2 altura_verde = vec2(-320.0, -80.0);
uniform float verdor_parques = 0.75;  // 0 = secos, 1 = verdes
uniform float verdor_monte = 0.3;
uniform float macro_fuerza = 0.16;    // variación grande de brillo en pisos
uniform float fuerza_normal = 1.0;
uniform float rugosidad_min = 0.55;   // la rugosidad de la foto se lleva a [min, 1]
// Suelos: mipmap máximo antes de fundirse con el color medio de la casilla, relativo
// al mip en que el relleno queda de 1 texel (0 = 1 texel; -1 = 2 texeles; +1 = medio
// texel: algo de color de la vecina, se ven rayas en las orillas de cada repetición).
uniform float holgura_lod_suelos = -0.5;
// Árboles horneados en la malla del cuadro (generar_cuadros.gd, `_arbol`: tronco de 4
// caras + copa en rombo, casilla «liso», colores de "arboles" en mapa/config_mapa.json).
// Si ocultar_arboles, sus vértices se juntan en un punto (triángulos de área 0, no se
// dibujan ni dan sombra) y el nodo ArbolesOsm (scripts/props/arboles_osm.gd) pone en su
// lugar el árbol realista. Así no hay que regenerar los cuadros. La colisión del tronco
// se queda (está en el StaticBody del cuadro).
uniform bool ocultar_arboles = true;
uniform vec3 tinte_copa = vec3(0.22, 0.42, 0.18);
uniform vec3 tinte_tronco = vec3(0.36, 0.26, 0.18);
uniform float tolerancia_arbol = 0.02;

// Hora y clima (scripts/cielo/cielo.gd, globales de project.godot [shader_globals]):
// fracción de ventanas encendidas (0 de día) y piso mojado (0..1).
global uniform float karavun_ventanas;
global uniform float karavun_mojado;
uniform vec3 ventana_color : source_color = vec3(1.0, 0.72, 0.38);
uniform vec3 ventana_color_tele : source_color = vec3(0.45, 0.55, 0.78);
uniform float ventana_fuerza = 1.0;
// Vidrio en el atlas: alfa < 0.5 (color propio), oscuro y azulado.
uniform vec2 vidrio_luminancia = vec2(0.22, 0.42);
uniform float mojado_oscurece = 0.35;   // el piso mojado se ve más oscuro
uniform float mojado_rugosidad = 0.12; // y brilla (rugosidad baja)
// Reflejo falso del cielo en lo mojado (los reflejos de verdad están apagados):
// color de la neblina por Fresnel, más fuerte en los charcos.
global uniform vec3 karavun_color_niebla;
uniform float mojado_reflejo = 0.55;

const int S_ASFALTO = 0;
const int S_PARCHADO = 1;
const int S_BANQUETA = 2;
const int S_CANTERA = 3;
const int S_PATIO = 4;
const int S_PASTO_VERDE = 5;
const int S_PASTO_SECO = 6;
const int S_TIERRA = 7;
const int S_ROCA = 8;
const int S_TERRACERIA = 9;
const int S_CONCRETO = 10;
const int S_AZOTEA = 11;
const int S_TEJA = 13;
const int S_LADRILLO = 14;

// casillas del atlas de la ciudad (NOMBRES_BASE de generar_cuadros.gd)
const int C_AZOTEA = 4;
const int C_CALLE = 5;
const int C_AVENIDA = 6;
const int C_BANQUETA = 7;
const int C_PASTO = 8;
const int C_PLAZA = 9;
const int C_PATIO = 10;
const int C_LISO = 11;
const int C_ASFALTO = 12;

varying vec3 v_pos;  // posición local (del cuadro): y = altura real sobre la Catedral
varying vec3 v_nrm;  // normal local (sin girar: los cuadros no rotan)

void vertex() {
	v_pos = VERTEX;
	v_nrm = NORMAL;
	if (ocultar_arboles && floor(UV2.x + 0.5) == float(C_LISO) && floor(UV2.y + 0.5) == 0.0) {
		// la cara de abajo de la copa lleva el tinte oscurecido 25 % (Color.darkened(0.25))
		if (distance(COLOR.rgb, tinte_copa) < tolerancia_arbol
				|| distance(COLOR.rgb, tinte_copa * 0.75) < tolerancia_arbol
				|| distance(COLOR.rgb, tinte_tronco) < tolerancia_arbol) {
			VERTEX = vec3(0.0);
			v_pos = vec3(0.0);
		}
	}
}

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// ruido de valor 0..1, suave
float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Casilla k del atlas de suelos en la coordenada c (se repite cada 1.0); gx/gy =
// derivadas de c. Devuelve color y (normal x, normal y, rugosidad).
// - Mipmap a mano (textureLod): con textureGrad + filtrado anisotrópico salían rayas en
//   cada orilla de la repetición (probado con llvmpipe). El mip va entre el del eje
//   corto y el del largo menos 1 (como un anisotrópico 2x).
// - El mip se limita a lod_max (relleno de ≥ 1.4 texeles) para que no tome color de las
//   casillas vecinas; más lejos se pasa a la misma foto 4 veces más grande (rompe
//   también la repetición) y, aún más lejos, a su color medio.
void suelo(int k, vec2 c, vec2 gx, vec2 gy, out vec3 col, out vec3 nr) {
	vec2 cel = vec2(float(k % 4), float(k / 4));
	float util = 1.0 - 2.0 * relleno_suelos;
	float g = util / casillas_suelos;
	vec2 tam = vec2(textureSize(suelos, 0));
	float lod_max = log2(tam.x * relleno_suelos / casillas_suelos) + holgura_lod_suelos;
	vec2 tx = gx * g * tam;
	vec2 ty = gy * g * tam;
	float lx = dot(tx, tx);
	float ly = dot(ty, ty);
	float lod = max(0.5 * log2(max(max(lx, ly), 1e-8)) - 1.0, 0.5 * log2(max(min(lx, ly), 1e-8)));
	float f1 = smoothstep(lod_max, lod_max + 1.0, lod);
	float f2 = smoothstep(lod_max + 2.0, lod_max + 3.5, lod);
	vec4 plana = vec4(0.9, 0.5, 0.0, 0.5);  // rugosidad 0.9, normal (0, 0)
	vec4 a = vec4(0.0);
	vec4 n = plana;
	// cada nivel solo se muestrea si se ve (de lejos no se pagan las fotos de cerca)
	if (f1 < 1.0) {
		vec2 st = (cel + relleno_suelos + fract(c) * util) / casillas_suelos;
		a = textureLod(suelos, st, min(lod, lod_max));
		n = textureLod(suelos_normal, st, min(lod, lod_max));
	}
	if (f1 > 0.0) {
		vec4 a1 = vec4(0.0);
		vec4 n1 = plana;
		if (f2 < 1.0) {
			// la misma foto a escala x4 (2 mips menos)
			vec2 st1 = (cel + relleno_suelos + fract(c * 0.25 + 0.31) * util) / casillas_suelos;
			a1 = textureLod(suelos, st1, min(lod - 2.0, lod_max));
			// de lejos el relieve fino ya casi no se nota: normal de la foto solo de cerca
			if (f1 < 0.999) {
				n1 = mix(textureLod(suelos_normal, st1, min(lod - 2.0, lod_max)), plana, f1);
			}
		}
		if (f2 > 0.0) {
			// mip en que la casilla mide 4x4 texeles = un solo bloque DXT (su color medio
			// sale bien; en mips más chicos el bloque mezcla casillas y sale mal);
			// tan lejos la normal ya no se nota: plana
			vec2 centro = (cel + 0.5) / casillas_suelos;
			float lod_prom = log2(tam.x / casillas_suelos) - 2.0;
			a1 = mix(a1, textureLod(suelos, centro, lod_prom), f2);
			n1 = mix(n1, plana, f2);
		}
		a = mix(a, a1, f1);
		n = mix(n, n1, f1);
	}
	col = a.rgb;
	nr = vec3(n.a * 2.0 - 1.0, n.g * 2.0 - 1.0, n.r);
}

// Casilla `cas` del atlas de la ciudad (color con alfa, y normal+rugosidad).
void ciudad(vec2 cas, vec2 c, vec2 gx, vec2 gy, out vec4 t, out vec3 nr) {
	float util = 1.0 - 2.0 * relleno;
	vec2 st = (cas + relleno + fract(c) * util) / casillas;
	vec2 ga = gx * util / casillas;
	vec2 gb = gy * util / casillas;
	// fachadas: mipmap normal (como antes); de lejos se mezcla un poco con la vecina,
	// pero así se siguen viendo las ventanas
	t = textureGrad(atlas, st, ga, gb);
	vec4 n = textureGrad(atlas_normal, st, ga, gb);
	nr = vec3(n.a * 2.0 - 1.0, n.g * 2.0 - 1.0, n.r);
}

void fragment() {
	vec2 cas = floor(UV2 + 0.5);
	int c = int(cas.x) + int(cas.y) * int(casillas.x);
	// derivadas en flujo uniforme (antes de cualquier rama)
	vec2 dux = dFdx(UV);
	vec2 duy = dFdy(UV);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	// proyección por posición para lo que no trae UV (guarniciones, zócalos, postes)
	vec3 an = abs(v_nrm);
	vec2 pl = an.y > 0.7 ? v_pos.xz : (an.x > an.z ? v_pos.zy : v_pos.xy);
	pl /= metros_concreto;
	vec2 dplx = dFdx(pl);
	vec2 dply = dFdy(pl);
	// metros por unidad de UV (el mapeo de pisos es isotrópico); solo para pasto/patio
	float m_est = length(dpx) / max(length(dux), 1e-7);

	vec4 t = vec4(1.0);
	vec3 col;
	vec3 nr = vec3(0.0, 0.0, 0.8);
	bool proyectado = false;
	vec3 sc;
	vec3 sn;

	if (c <= 3 || c > C_ASFALTO) {
		// muros y frentes de locales
		vec2 cas_m = cas;
		float var_pb = 0.0;  // planta baja genérica: 0 tal cual, 1 portón, 2..3 cortina pintada
		if (casas_realistas && c == 2) {
			// por bahía, estable: índice de la bahía, tinte del edificio y hacia dónde mira
			float hb = hash(vec2(floor(UV.x) + dot(COLOR.rgb, vec3(17.0, 31.0, 47.0)),
				floor(v_nrm.x * 4.0 + 0.5) + floor(v_nrm.z * 4.0 + 0.5) * 9.0 + 0.37));
			if (hb < prob_puerta) {
				cas_m = vec2(3.0, 0.0);  // puerta de madera con ventana enrejada
			} else if (hb < prob_puerta + prob_porton) {
				var_pb = 1.0 + fract(hb * 13.7) * 0.99;
			} else {
				var_pb = 2.0 + fract(hb * 7.3) * 0.99;
			}
		}
		ciudad(cas_m, UV, dux, duy, t, nr);
		vec3 tinte_m = casas_realistas ? tono_muro(COLOR.rgb) : COLOR.rgb;
		col = t.rgb * mix(vec3(1.0), tinte_m, t.a);
		if (var_pb > 0.0 && t.a < 0.5 && fract(UV.y) > 0.12) {
			float fx = fract(UV.x);
			float h2 = fract(var_pb * 31.7);
			vec3 pintura = h2 < 0.3 ? vec3(0.08, 0.08, 0.08) : (h2 < 0.5 ? vec3(0.1, 0.22, 0.13)
				: (h2 < 0.65 ? vec3(0.3, 0.12, 0.1) : (h2 < 0.8 ? vec3(0.42, 0.42, 0.4) : vec3(0.78, 0.76, 0.7))));
			if (var_pb < 2.0) {
				// portón de herrería: lámina con barrotes verticales y marco
				float barrote = smoothstep(0.35, 0.5, abs(fract(fx * 22.0) - 0.5));
				float marco = step(abs(fx - 0.5), 0.01);
				col = pintura * (0.75 + 0.35 * barrote) * (1.0 - 0.5 * marco);
			} else {
				// cortina pintada: conserva las rayas del atlas
				col = t.rgb * pintura * 2.2 + 0.03;
			}
			// óxido abajo
			float ox = smoothstep(0.75, 1.0, fract(UV.y)) * ruido(vec2(UV.x * 9.0, 1.0));
			col = mix(col, vec3(0.3, 0.16, 0.08), ox * 0.5);
		}
		// ladrillo aparente si el edificio trae el tinte de ladrillo
		if (c <= 3 && distance(COLOR.rgb, tinte_ladrillo) < 0.04 && t.a > 0.01) {
			suelo(S_LADRILLO, UV, dux, duy, sc, sn);
			// conserva el claroscuro de marcos y cornisas del atlas (aplanado ≈ 0.8 lineal)
			col = mix(col, sc * clamp(t.g / 0.8, 0.5, 1.2), t.a);
			nr = mix(nr, sn, t.a);
		}
		if (casas_realistas) {
			vec3 anw = abs(v_nrm);
			vec2 plw = vec2(anw.x > anw.z ? v_pos.z : v_pos.x, v_pos.y);
			float cuanto = 0.2 + 0.6 * ruido(v_pos.xz / 37.0 + 2.0);
			col *= desgaste_casas(plw, v_pos.y, cuanto, false);
			if (c == 2 || c == 3 || c > C_ASFALTO) {
				// salpicado de lodo al pie de la planta baja
				float h = (1.0 - UV.y) * metros_piso;
				float s = 1.0 - smoothstep(0.0, 0.35 + 0.45 * ruido(vec2(plw.x * 1.7, 0.5)), h);
				col *= 1.0 - salpicado * s;
				col = mix(col, col * vec3(1.0, 0.88, 0.74), s * 0.6);
			}
		}
	} else if (c == C_AZOTEA) {
		if (distance(COLOR.rgb, tinte_teja) < 0.04) {
			suelo(S_TEJA, UV, dux, duy, col, nr);
		} else {
			suelo(S_AZOTEA, UV, dux, duy, sc, nr);
			col = sc * COLOR.rgb;
		}
	} else if (c == C_CALLE || c == C_AVENIDA || c == C_ASFALTO) {
		vec2 pos = UV * metros_calle;  // metros a lo largo/ancho de la calle
		vec2 ca = UV * metros_calle / 4.0;
		vec2 gx = dux * metros_calle / 4.0;
		vec2 gy = duy * metros_calle / 4.0;
		suelo(S_ASFALTO, ca, gx, gy, col, nr);
		float n = 0.65 * ruido(pos / 9.0 + 13.1) + 0.35 * ruido(pos / 2.7 + 2.7);
		float parche = smoothstep(0.66, 0.69, n);
		if (parche > 0.001) {
			suelo(S_PARCHADO, ca + 0.37, gx, gy, sc, sn);
			col = mix(col, sc, parche);
			nr = mix(nr, sn, parche);
		}
		col *= 1.0 + macro_fuerza * (ruido(pos / 31.0) - 0.5);
		if (c != C_ASFALTO) {
			// pintura (rayas): alfa del atlas de la ciudad
			vec3 pn;
			ciudad(cas, UV, dux, duy, t, pn);
			col = mix(col, t.rgb, t.a);
			nr = mix(nr, pn, t.a);
		}
	} else if (c == C_BANQUETA) {
		suelo(S_BANQUETA, UV, dux, duy, col, nr);
		col *= 1.0 + macro_fuerza * (ruido(UV / 9.0 + 4.0) - 0.5);
	} else if (c == C_PLAZA) {
		suelo(S_CANTERA, UV, dux, duy, col, nr);
		col *= 1.0 + macro_fuerza * (ruido(UV / 7.0 + 9.0) - 0.5);
	} else if (c == C_PASTO || c == C_PATIO) {
		// ---- terreno ----
		bool patio = c == C_PATIO;
		// pasto en parques (4 m por UV), laderas de la ciudad (5 m) o monte (12 m)
		float mm = patio ? metros_patio : (m_est < 0.5 * (metros_pasto + metros_patio) ? metros_pasto
			: (m_est < 0.5 * (metros_patio + metros_monte) ? metros_patio : metros_monte));
		bool parque = !patio && mm == metros_pasto;
		patio = patio || mm == metros_patio;  // laderas de la ciudad: igual que el predio (sin costuras)
		vec2 pos = UV * mm;               // metros reales (origen Catedral): sin costuras entre cuadros
		vec2 gx = dux * mm;
		vec2 gy = duy * mm;
		float s = 1.0 - clamp(normalize(v_nrm).y, 0.0, 1.0);
		float na = ruido(pos / 23.0);
		float nb = ruido(pos / 97.0 + 31.0);
		float nc = ruido(pos / 6.5 + 7.0);
		float resto = 1.0;
		float pesos[6];
		// roca en lo más empinado
		pesos[3] = smoothstep(pendiente_roca.x, pendiente_roca.y, s + (na - 0.5) * 0.12);
		resto *= 1.0 - pesos[3];
		// tierra roja en las laderas (y manchones en el monte)
		float lad = smoothstep(pendiente_tierra.x, pendiente_tierra.y, s + (na - 0.5) * 0.08);
		float manchon = smoothstep(0.6, 0.78, 0.55 * nc + 0.45 * nb);
		if (!patio && !parque) {
			lad = max(lad, manchon * 0.5);
		}
		pesos[2] = resto * lad;
		resto *= 1.0 - lad;
		// predios: concreto viejo y terracería en lo plano; parques: manchones de terracería
		float plano = 1.0 - smoothstep(0.02, 0.07, s);
		float conc = patio ? smoothstep(0.55, 0.68, 0.6 * nb + 0.4 * na) * plano : 0.0;
		pesos[4] = resto * conc;
		resto *= 1.0 - conc;
		float terr = patio ? smoothstep(0.38, 0.6, 0.6 * na + 0.4 * nc) * plano : (parque ? manchon * 0.7 : 0.0);
		pesos[5] = resto * terr;
		resto *= 1.0 - terr;
		// pasto: verde en parques y en el fondo de la barranca, seco en el resto
		float verde = parque ? verdor_parques : verdor_monte;
		verde += 0.6 * (1.0 - smoothstep(altura_verde.x, altura_verde.y, v_pos.y));
		verde = clamp(verde + (nb - 0.5) * 1.1 + (na - 0.5) * 0.4, 0.0, 1.0);
		pesos[0] = resto * verde;
		pesos[1] = resto * (1.0 - verde);
		int usados[3];
		float w_usados[3];
		int idx[6] = int[](S_PASTO_VERDE, S_PASTO_SECO, S_TIERRA, S_ROCA, S_PATIO, S_TERRACERIA);
		// solo los 3 materiales que más pesan (cada uno cuesta 2–4 lecturas de textura)
		for (int r = 0; r < 3; r++) {
			int mejor = 0;
			for (int k = 1; k < 6; k++) {
				if (pesos[k] > pesos[mejor]) {
					mejor = k;
				}
			}
			usados[r] = mejor;
			w_usados[r] = pesos[mejor];
			pesos[mejor] = -1.0;
		}
		col = vec3(0.0);
		nr = vec3(0.0);
		float total = 0.0;
		// de lejos (donde ya no se ven las fotos de cerca) bastan 2 materiales
		vec2 tl = gx * 0.25 * vec2(textureSize(suelos, 0)) / casillas_suelos;
		vec2 tm = gy * 0.25 * vec2(textureSize(suelos, 0)) / casillas_suelos;
		int n_mat = 0.5 * log2(max(max(dot(tl, tl), dot(tm, tm)), 1e-8)) > 6.0 ? 2 : 3;
		for (int r = 0; r < n_mat; r++) {
			int k = usados[r];
			if (w_usados[r] > 0.06 || r == 0) {
				// la roca y el patio a otra escala para que no coincidan los patrones
				float esc = (k == 3) ? 5.0 : (k == 4 ? metros_patio : 4.0);
				suelo(idx[k], pos / esc, gx / esc, gy / esc, sc, sn);
				col += sc * w_usados[r];
				nr += sn * w_usados[r];
				total += w_usados[r];
			}
		}
		col /= max(total, 1e-4);
		nr /= max(total, 1e-4);
		// variación grande (rompe la repetición de lejos)
		col *= 0.86 + 0.28 * (0.6 * nb + 0.4 * na);
	} else if (c == C_LISO) {
		// guarniciones, zócalos, postes grises: concreto proyectado por posición
		float sat = max(max(COLOR.r, COLOR.g), COLOR.b) - min(min(COLOR.r, COLOR.g), COLOR.b);
		if (sat < 0.08) {
			suelo(S_CONCRETO, pl, dplx, dply, sc, nr);
			col = sc * COLOR.rgb * 1.25;
			proyectado = true;
			if (casas_realistas && an.y < 0.5 && distance(COLOR.rgb, color_guarnicion) < 0.03) {
				// guarnición pintada por tramos (amarillo = no estacionarse), gastada
				float s = an.x > an.z ? v_pos.z : v_pos.x;
				float hg = hash(vec2(floor(s / 6.0), an.x > an.z ? 3.1 : 7.7));
				vec3 pg = vec3(0.0);
				float hay = 0.0;
				if (hg < guarnicion_amarilla) {
					pg = vec3(0.86, 0.66, 0.08);
					hay = 1.0;
				} else if (hg < guarnicion_amarilla + guarnicion_blanca) {
					pg = vec3(0.85, 0.85, 0.82);
					hay = 1.0;
				} else if (hg < guarnicion_amarilla + guarnicion_blanca + guarnicion_roja) {
					pg = vec3(0.62, 0.1, 0.08);
					hay = 1.0;
				}
				float gasto = smoothstep(0.3, 0.55, ruido(vec2(s * 2.5, v_pos.y * 9.0)) * 0.7 + 0.3 * ruido(vec2(s * 0.3, 0.0)));
				col = mix(col, pg * (0.8 + 0.4 * sc.g), hay * gasto);
			}
		} else {
			ciudad(cas, UV, dux, duy, t, nr);
			col = t.rgb * mix(vec3(1.0), COLOR.rgb, t.a);
		}
	}

	// normal en espacio de vista con un marco tangente sacado de las derivadas
	vec2 tx = proyectado ? dplx : dux;
	vec2 ty = proyectado ? dply : duy;
	// sin coordenadas que varíen (casilla lisa sin proyección: UV fijo) no hay marco
	if (dot(tx, tx) + dot(ty, ty) > 1e-14) {
		vec3 N = normalize(NORMAL);
		vec3 p2 = cross(dpy, N);
		vec3 p1 = cross(N, dpx);
		vec3 T = p2 * tx.x + p1 * ty.x;
		vec3 B = p2 * tx.y + p1 * ty.y;
		float inv = inversesqrt(max(max(dot(T, T), dot(B, B)), 1e-20));
		vec2 nxy = nr.xy * fuerza_normal;
		float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.0));
		NORMAL = normalize(T * inv * nxy.x - B * inv * nxy.y + N * nz);
	}

	float rugosidad = mix(rugosidad_min, 1.0, nr.z);
	float especular = 0.3;

	// ventanas encendidas de noche: por ventana (celda del UV de la fachada) y por
	// edificio (su tinte), al azar estable; unas pocas con luz fría de tele
	if (karavun_ventanas > 0.001 && (c <= 3 || c > C_ASFALTO) && c != 2 && t.a < 0.5) {
		float lum = dot(t.rgb, vec3(0.3, 0.59, 0.11));
		float vidrio = (1.0 - smoothstep(vidrio_luminancia.x, vidrio_luminancia.y, lum))
			* step(t.r, t.b + 0.03) * (1.0 - 2.0 * t.a);
		if (vidrio > 0.01) {
			vec2 celda = floor(UV) + floor(COLOR.rg * 61.0) * vec2(17.0, 29.0) + floor(v_nrm.xz * 1.9) * 5.0;
			float h = hash(celda);
			float h2 = hash(celda * 1.37 + 11.7);
			float prendida = step(h, karavun_ventanas);
			vec3 cv = mix(ventana_color, ventana_color_tele, step(0.82, h2));
			EMISSION = cv * (vidrio * prendida * ventana_fuerza * (0.55 + 0.45 * h2));
			col *= 1.0 - 0.6 * prendida * vidrio;
		}
	}

	// piso mojado: más oscuro, liso y con charcos (calles, banquetas, plazas, azoteas)
	if (karavun_mojado > 0.001 && v_nrm.y > 0.6 && c >= C_AZOTEA && c <= C_ASFALTO
			&& c != C_PASTO && c != C_PATIO && c != C_LISO) {
		float charco = smoothstep(0.58, 0.72, ruido(v_pos.xz / 3.7 + 5.0));
		float m = karavun_mojado;
		col *= mix(1.0, 1.0 - mojado_oscurece, m) * (1.0 - 0.25 * charco * m);
		rugosidad = mix(rugosidad, mojado_rugosidad, m * (0.6 + 0.4 * charco));
		especular = mix(especular, 0.55, m);
		float fresnel = 0.2 + 0.8 * pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 5.0);
		EMISSION += karavun_color_niebla * (fresnel * m * mojado_reflejo * (0.5 + 0.5 * charco));
	}

	ALBEDO = col;
	ROUGHNESS = rugosidad;
	SPECULAR = especular;
}
