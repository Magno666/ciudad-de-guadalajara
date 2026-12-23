shader_type spatial;
// Igual que StandardMaterial3D (en 4.7 el shader propio por omisión es lambert).
render_mode diffuse_burley, specular_schlick_ggx;
// Material único de los carros horneados (scripts/herramientas/hornear_carros.gd).
// Una sola superficie por malla: el color de cada pieza va en el vértice.
//   COLOR.rgb = color base de la pieza (sRGB), COLOR.a = 1 si la pieza es pintura
//   (usa `pintura`, que el juego cambia por carro), 0 si tiene color fijo.
//   UV < 0 = sin calca; si no, la textura `detalles` se mezcla encima con su alfa
//   (como el material "Detalles" con mezcla alfa de antes, pero opaco).
// Se ve igual que los StandardMaterial3D originales (rugosidad 0.7, sin metal).

uniform vec4 pintura : source_color = vec4(1.0);
uniform sampler2D detalles : source_color, filter_linear, repeat_enable;
uniform float rugosidad = 0.7;

varying vec3 base;

void vertex() {
	vec3 c = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		c = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
	}
	base = mix(c, pintura.rgb, COLOR.a);
}

void fragment() {
	vec4 t = texture(detalles, UV);
	t.a *= step(0.0, UV.x);
	ALBEDO = mix(base, t.rgb, t.a);
	ROUGHNESS = rugosidad;
}
