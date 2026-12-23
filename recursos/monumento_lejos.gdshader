shader_type spatial;
render_mode fog_disabled;
// Versión lejana de los monumentos (nodo Monumentos): el mismo atlas que
// recursos/ciudad.gdshader, pero con su propia neblina más ligera, para que la
// silueta de la Catedral, La Minerva, etc. se lea a kilómetros (como los LOD de
// los hitos en los juegos de mundo abierto). La ciudad lejana sí se pierde en
// la neblina del ambiente; el monumento queda como silueta desvanecida.

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 casillas = vec2(4.0, 7.0);
uniform float relleno = 0.0625;
// Color de la neblina y nivel de luz del momento (scripts/cielo/cielo.gd).
global uniform vec3 karavun_color_niebla;
global uniform float karavun_luz;
global uniform float karavun_noche;
uniform vec3 luz_noche : source_color = vec3(1.0, 0.85, 0.62);
uniform float luz_noche_fuerza = 0.45;
uniform float niebla_inicio = 300.0;   // m
uniform float niebla_fin = 9000.0;     // m: aquí llega a niebla_max
uniform float niebla_max = 0.75;       // nunca se tapa del todo
uniform float brillo = 0.35;           // luz propia: que la silueta no se vea negra a contraluz
// Hitos lejanos un poco más grandes (truco común en mundo abierto: a escala real la
// Catedral o La Minerva a 1–2 km miden unos pocos pixeles). Crece desde el piso del
// ancla, de 1 a escala_max entre escala_desde y escala_hasta metros de la cámara.
uniform float escala_desde = 600.0;
uniform float escala_hasta = 2500.0;
uniform float escala_max = 1.6;

void vertex() {
	vec3 ancla = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float d = distance(ancla.xz, cam.xz);
	VERTEX *= mix(1.0, escala_max, smoothstep(escala_desde, escala_hasta, d));
}

void fragment() {
	float util = 1.0 - 2.0 * relleno;
	vec2 uv = (floor(UV2 + 0.5) + relleno + fract(UV) * util) / casillas;
	vec4 t = textureGrad(atlas, uv, dFdx(UV) * util / casillas, dFdy(UV) * util / casillas);
	vec3 col = t.rgb * mix(vec3(1.0), COLOR.rgb, t.a);
	float d = length(VERTEX);
	float f = niebla_max * sqrt(clamp((d - niebla_inicio) / (niebla_fin - niebla_inicio), 0.0, 1.0));
	ALBEDO = col * (1.0 - f);
	float propia = brillo * karavun_luz + luz_noche_fuerza * karavun_noche;
	EMISSION = karavun_color_niebla * f + col * mix(vec3(1.0), luz_noche, karavun_noche) * propia * (1.0 - f);
	ROUGHNESS = 0.92;
	SPECULAR = 0.2 * (1.0 - f);
}
