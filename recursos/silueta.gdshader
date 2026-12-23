shader_type spatial;
// Silueta lejana de la ciudad (scripts/vista/silueta.gd): colores planos por
// vértice, sin texturas. UV guarda el índice (i, j) del cuadro de 250 m de donde
// sale cada triángulo; si ese cuadro real ya está cargado (máscara «cargados»,
// canal R), el triángulo se colapsa en el vertex shader para no encimarse con la
// ciudad. El nivel lejano (ocultar_detalle) también se colapsa donde ya se dibuja
// un bloque de detalle (canal G).
render_mode vertex_lighting, specular_disabled, cull_back;

uniform sampler2D cargados : filter_nearest, repeat_disable;
uniform ivec2 mascara_inicio = ivec2(0, 0);
uniform bool ocultar_detalle = false;
// Ventanas encendidas de noche (scripts/cielo/cielo.gd): rejilla por posición en
// las caras verticales; de lejos (ventana < 1 pixel) se promedia en un brillo parejo.
global uniform float karavun_ventanas;
uniform vec3 ventana_color : source_color = vec3(1.0, 0.8, 0.5);
uniform float ventana_fuerza = 1.2;
uniform vec2 ventana_m = vec2(3.6, 3.0);   // ancho de bahía y alto de piso

varying vec3 v_pos;
varying vec3 v_nrm;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	v_pos = VERTEX;
	v_nrm = NORMAL;
	ivec2 k = ivec2(round(UV)) - mascara_inicio;
	ivec2 t = textureSize(cargados, 0);
	if (k.x >= 0 && k.y >= 0 && k.x < t.x && k.y < t.y) {
		vec2 m = texelFetch(cargados, k, 0).rg;
		if (m.r > 0.5 || (ocultar_detalle && m.g > 0.5)) {
			VERTEX = vec3(0.0);
		}
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	if (karavun_ventanas > 0.001 && abs(v_nrm.y) < 0.3) {
		float hc = abs(v_nrm.x) > abs(v_nrm.z) ? v_pos.z : v_pos.x;
		vec2 q = vec2(hc, v_pos.y) / ventana_m;
		vec2 f = fract(q);
		float dentro = step(0.3, f.x) * step(f.x, 0.7) * step(0.35, f.y) * step(f.y, 0.75);
		float prendida = step(hash(floor(q) + floor(v_pos.xz / 97.0) * 3.1), karavun_ventanas * 0.8);
		float px = max(fwidth(q.x), fwidth(q.y));
		float promedio = karavun_ventanas * 0.8 * 0.16;
		float v = mix(dentro * prendida, promedio, smoothstep(0.25, 0.6, px));
		EMISSION = ventana_color * ventana_fuerza * v;
	}
}
