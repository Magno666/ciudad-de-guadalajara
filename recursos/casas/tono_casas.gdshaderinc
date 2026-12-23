// Color realista y desgaste de los muros (docs/casas.md). Lo comparten
// recursos/ciudad.gdshader (muros horneados en los cuadros) y
// recursos/casas/detalles_casas.gdshader (pretiles, cornisas…), para que el
// pretil salga del mismo tono que su muro.

// La paleta de mapa/config_mapa.json (colores_fachada) es de tonos pastel
// parejos; en la calle la pintura se ve más apagada y terrosa.
uniform float saturacion_muros = 0.8;   // 1 = paleta tal cual
uniform vec3 calidez_muros = vec3(1.0, 0.975, 0.93);
uniform float brillo_muros = 0.98;
uniform float manchas_muros = 0.14;     // oscurecimiento máximo por manchas
uniform float escurrimientos_muros = 0.16; // por chorreados verticales

float hash_casas(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float ruido_casas(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_casas(i), hash_casas(i + vec2(1.0, 0.0)), f.x),
		mix(hash_casas(i + vec2(0.0, 1.0)), hash_casas(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 tono_muro(vec3 c) {
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	return mix(vec3(l), c, saturacion_muros) * calidez_muros * brillo_muros;
}

// Factor (multiplica el color) de manchas y escurrimientos. pl = metros en el
// plano de la cara (x a lo largo, y vertical en muros); cantidad 0..1.
vec3 desgaste_casas(vec2 pl, float y, float cantidad, bool horizontal) {
	float m = 0.6 * ruido_casas(pl / 5.0 + 3.1) + 0.4 * ruido_casas(pl / 1.3 + 11.0);
	float f = 1.0 - manchas_muros * cantidad * smoothstep(0.45, 0.85, m);
	if (!horizontal) {
		float s = ruido_casas(vec2(pl.x * 2.3, y * 0.11 + 7.0));
		float s2 = ruido_casas(vec2(pl.x * 0.45, 3.0));
		f *= 1.0 - escurrimientos_muros * cantidad * smoothstep(0.5, 0.88, s) * (0.4 + 0.6 * s2);
	}
	// la pintura vieja se amarillenta
	return vec3(f) * mix(vec3(1.0), vec3(1.0, 0.965, 0.9), cantidad * 0.6);
}
