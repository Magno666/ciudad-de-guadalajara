shader_type spatial;
// Material de los monumentos de cerca (recursos/mat_monumentos.tres, atlas 4x7 de
// scripts/monumentos/atlas_monumentos.gd). UV = coordenada que se repite (fract),
// UV2 = casilla (columna, fila). Alfa del atlas = máscara de tinte con COLOR.
//
// OJO: NO usar recursos/ciudad.gdshader aquí. Ese shader interpreta el número de
// casilla según el atlas de la ciudad (4 = azotea, 5–6 = calle, 7 = banqueta, 8 =
// pasto, …, 12 = asfalto) y para esas casillas lee el atlas de suelos; en el atlas
// de monumentos esos números son bronce, vidrio, teja, ventana_arco, puerta,
// concreto, agua, piso y pasto, y como el material de monumentos no trae suelos
// salían blancos (las «ventanas blancas» junto a la Catedral).
// La versión lejana de los hitos usa recursos/monumento_lejos.gdshader (mismo muestreo).

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 casillas = vec2(4.0, 7.0);
uniform float relleno = 0.0625;
uniform float rugosidad = 0.92;
uniform float especular = 0.2;
// De noche los monumentos van iluminados (reflectores): luz propia cálida.
global uniform float karavun_noche;
uniform vec3 luz_noche : source_color = vec3(1.0, 0.85, 0.62);
uniform float luz_noche_fuerza = 0.45;

// Desnivel (scripts/fisica/desnivel_monumento.gd): lo bajo del monumento sigue al
// relieve. desnivel = terreno − ancla (m) en una rejilla sobre la caja de la malla
// (x0, z0, ancho, largo); desnivel_alto = (y completo, y sin mover, y de la malla
// en el monumento). Apagado (por omisión) no cambia nada.
uniform bool desnivel_activo = false;
uniform sampler2D desnivel : filter_linear, repeat_disable;
uniform vec4 desnivel_caja = vec4(0.0, 0.0, 1.0, 1.0);
uniform float desnivel_n = 2.0;
uniform vec3 desnivel_alto = vec3(3.0, 14.0, 0.0);

void vertex() {
	if (desnivel_activo) {
		vec2 f = clamp((VERTEX.xz - desnivel_caja.xy) / desnivel_caja.zw, 0.0, 1.0);
		float t = textureLod(desnivel, (f * (desnivel_n - 1.0) + 0.5) / desnivel_n, 0.0).r;
		VERTEX.y += t * (1.0 - smoothstep(desnivel_alto.x, desnivel_alto.y, VERTEX.y + desnivel_alto.z));
	}
}


void fragment() {
	float util = 1.0 - 2.0 * relleno;
	vec2 uv = (floor(UV2 + 0.5) + relleno + fract(UV) * util) / casillas;
	vec4 t = textureGrad(atlas, uv, dFdx(UV) * util / casillas, dFdy(UV) * util / casillas);
	ALBEDO = t.rgb * mix(vec3(1.0), COLOR.rgb, t.a);
	EMISSION = ALBEDO * luz_noche * (luz_noche_fuerza * karavun_noche);
	ROUGHNESS = rugosidad;
	SPECULAR = especular;
}
