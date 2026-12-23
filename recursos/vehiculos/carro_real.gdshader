shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Material único de los carros realistas (scripts/herramientas/hornear_carros_reales.gd).
// Una superficie por malla y un atlas por modelo:
//   COLOR.rgb = color base (sRGB), COLOR.a = 1 si es pintura (usa `pintura`,
//   que Carro._pintar cambia por carro).
//   UV = coordenadas en el atlas (las piezas sin textura apuntan a un cuadro blanco).
//   UV2.x = rugosidad; UV2.y = 1 → la textura multiplica al color base,
//   0 → la textura se pinta encima con su alfa (calcas sobre la pintura).
// Franja (patrulla): la pintura entre franja_y.x y franja_y.y (m, altura en el
// modelo) es franja_color. Sin franja: franja_y.y <= franja_y.x.

uniform vec4 pintura : source_color = vec4(1.0);
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 franja_color : source_color = vec4(0.1, 0.2, 0.6, 1.0);
uniform vec2 franja_y = vec2(0.0, 0.0);

varying vec3 fijo;
varying float es_pintura;
varying float alto;
varying vec2 extra;

void vertex() {
	vec3 c = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		c = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
	}
	fijo = c;
	es_pintura = COLOR.a;
	alto = VERTEX.y;
	extra = UV2;
}

void fragment() {
	float en_franja = step(franja_y.x, alto) * step(alto, franja_y.y);
	vec3 p = mix(pintura.rgb, franja_color.rgb, en_franja);
	vec3 base = mix(fijo, p, es_pintura);
	vec4 t = texture(atlas, UV);
	vec3 encima = mix(base, t.rgb, t.a);
	ALBEDO = mix(encima, base * t.rgb, extra.y);
	ROUGHNESS = extra.x;
}
