shader_type spatial;
// CRÍTICOS (propuesta, docs/criticos.md): mismo esquema que
// recursos/personajes/personaje.gdshader (atlas por clase en COLOR.r, UV de
// la textura original, reposo en UV2 y COLOR.b), sin número ni acné, y con:
//  - piel enfermiza: tinte pálido verdoso/grisáceo conservando el detalle;
//  - ojeras y cuencas hundidas alrededor de `ojos` (centro en reposo);
//  - luz del celular desde abajo en la cara (emisión barata, sin luces);
//  - clase 6 (EXTRA, prendas hechas por código; COLOR.g = número / 8),
//    pintadas por procedimiento: 0 capullo, 1 toga, 2 gorguera, 3 birrete,
//    4 celular, 5 pantalla (emite), 6 aro de luz (emite).
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D ruido : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 piel_color : source_color = vec4(0.78, 0.8, 0.72, 1.0);
uniform float tenir_piel = 0.8;
uniform float lum_piel = 0.6;
uniform float piel_mancha = 0.25;        // manchas/venas por ruido
uniform vec4 pelo_color : source_color = vec4(0.1, 0.09, 0.08, 1.0);
uniform float tenir_pelo = 0.0;
uniform float lum_pelo = 0.2;
uniform vec4 ropa_color : source_color = vec4(0.32, 0.27, 0.2, 1.0);
uniform float tenir_ropa = 0.0;
uniform float lum_arriba = 0.6;
uniform float suciedad = 0.5;            // manchas de mugre en ropa y prendas
uniform vec4 tenis : source_color = vec4(0.2, 0.19, 0.17, 1.0);
uniform float tenir_zapatos = 0.8;
// ojeras
uniform vec3 ojos = vec3(0.0, 1.62, 0.07);
uniform float ojo_sep = 0.032;          // medio ancho entre los ojos (m)
uniform float ojeras = 0.6;
uniform vec4 ojeras_color : source_color = vec4(0.28, 0.2, 0.26, 1.0);
uniform float ojos_brillo = 1.0;         // >1: ojos que "brillan" (muy abiertos)
// luz del celular (desde abajo y al frente de la cara)
uniform vec4 luz_celular : source_color = vec4(0.55, 0.72, 1.0, 1.0);
uniform float luz_celular_fuerza = 0.0;
uniform vec3 luz_celular_rel = vec3(0.0, -0.2, 0.28);  // respecto a `ojos`
uniform float luz_celular_alcance = 0.32;
// prendas propias
uniform vec4 capullo_color : source_color = vec4(0.36, 0.38, 0.3, 1.0);
uniform vec4 capullo_surco : source_color = vec4(0.16, 0.17, 0.13, 1.0);
uniform float capullo_anillo = 0.1;
uniform vec4 pantalon_color : source_color = vec4(0.12, 0.12, 0.13, 1.0);
uniform float cadera_y = 0.8;            // abajo de aquí el capullo es pants (reposo, m)
uniform vec4 caparazon_color : source_color = vec4(0.05, 0.045, 0.04, 1.0);
uniform vec4 toga_color : source_color = vec4(0.17, 0.07, 0.2, 1.0);
uniform vec4 gorguera_color : source_color = vec4(0.86, 0.84, 0.76, 1.0);
uniform vec4 birrete_color : source_color = vec4(0.08, 0.04, 0.09, 1.0);
uniform vec4 pantalla_color : source_color = vec4(0.65, 0.82, 1.0, 1.0);
uniform float pantalla_fuerza = 2.5;
uniform vec4 aro_color : source_color = vec4(1.0, 0.95, 0.88, 1.0);
uniform float aro_fuerza = 3.0;
uniform float noche = 0.0;               // 0..1: sube la emisión de noche
uniform float piel_noche = 0.05;         // de noche la piel pálida se ve apenas (fantasmal)

varying flat int clase;
varying flat int extra;
varying vec2 reposo;
varying float z_reposo;

void vertex() {
	clase = int(COLOR.r * 16.0 + 0.5);
	extra = int(COLOR.g * 8.0 + 0.5);
	reposo = UV2;
	z_reposo = COLOR.b - 0.5;
}

vec4 cuadro(int c) {
	if (c == 0) return vec4(0.0, 0.0, 0.5, 0.5);
	if (c == 1) return vec4(0.5, 0.0, 0.5, 0.5);
	if (c == 2) return vec4(0.0, 0.5, 0.25, 0.25);
	if (c == 3) return vec4(0.25, 0.5, 0.25, 0.25);
	if (c == 4) return vec4(0.5, 0.5, 0.125, 0.125);
	return vec4(0.625, 0.5, 0.125, 0.125);
}

// ruido en el espacio de reposo (proyección por la normal dominante)
float ruido3(vec3 p, float escala) {
	float a = texture(ruido, p.xy * escala).r;
	float b = texture(ruido, p.zy * escala + vec2(0.37, 0.11)).r;
	return mix(a, b, 0.5);
}

void fragment() {
	vec3 rp = vec3(reposo, z_reposo);
	vec4 r = cuadro(min(clase, 5));
	vec2 uv_atlas = r.xy + clamp(fract(UV), vec2(0.002), vec2(0.998)) * r.zw;
	vec4 tex = textureGrad(atlas, uv_atlas, dFdx(UV) * r.zw, dFdy(UV) * r.zw);
	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 c = tex.rgb;
	float rugosidad = 0.85;
	vec3 emision = vec3(0.0);
	float n1 = ruido3(rp, 3.0);
	float n2 = ruido3(rp, 11.0);
	float mugre = smoothstep(0.45, 0.8, n1 * 0.7 + n2 * 0.3) * suciedad;
	bool cara = false;
	if (clase == 0) {
		c = mix(tex.rgb, piel_color.rgb * clamp(lum / lum_piel, 0.0, 1.4), tenir_piel);
		c *= 1.0 - piel_mancha * smoothstep(0.5, 0.85, n2) * 0.5;
		// ojeras: anillo oscuro alrededor y abajo de cada ojo
		for (int i = 0; i < 2; i++) {
			vec3 o = vec3(ojos.x + (i == 0 ? ojo_sep : -ojo_sep), ojos.y, ojos.z);
			vec3 d = (rp - o - vec3(0.0, -0.008, 0.0)) / vec3(0.026, 0.02, 0.04);
			float k = exp(-dot(d, d) * 1.3);
			c = mix(c, ojeras_color.rgb * clamp(lum / lum_piel, 0.4, 1.0), clamp(k * ojeras, 0.0, 0.85));
		}
		rugosidad = 0.55;
		cara = rp.y > ojos.y - 0.16;
		emision += c * piel_noche * noche;
	} else if (clase == 1) {
		c = mix(tex.rgb, ropa_color.rgb * clamp(lum / lum_arriba, 0.0, 1.6), tenir_ropa);
		c *= 1.0 - mugre * 0.55;
		// más raída abajo y en las orillas: deslavado
		c = mix(c, c * vec3(0.9, 0.86, 0.78) + 0.04, smoothstep(0.6, 0.9, n2) * suciedad);
	} else if (clase == 2) {
		c = mix(tex.rgb, tenis.rgb * clamp(lum / 0.5, 0.0, 1.6), tenir_zapatos);
	} else if (clase == 3 || clase == 4) {
		c = mix(tex.rgb, pelo_color.rgb * clamp(lum / lum_pelo, 0.0, 1.8), tenir_pelo);
		rugosidad = 0.5;  // grasoso
	} else if (clase == 5) {
		c = tex.rgb * ojos_brillo;
		rugosidad = 0.15;
		cara = true;
		emision += c * piel_noche * noche * 2.0;
	} else {
		if (extra == 0) {
			// capullo: anillos con surcos oscuros, mugre y pelusa
			float f = fract(rp.y / capullo_anillo + n1 * 0.15);
			float surco = smoothstep(0.42, 0.5, abs(f - 0.5));
			c = mix(capullo_color.rgb, capullo_surco.rgb, surco * 0.8);
			float pierna = 1.0 - smoothstep(cadera_y - 0.12, cadera_y - 0.06, rp.y);
			c = mix(c, pantalon_color.rgb, pierna);
			c *= 0.85 + 0.3 * n2;
			c = mix(c, c * vec3(0.7, 0.66, 0.55), mugre);
			rugosidad = 0.95;
			cara = rp.y > ojos.y - 0.2 && z_reposo > ojos.z - 0.12;
		} else if (extra == 1) {
			// toga: terciopelo morado con brillo en los bordes y pliegues
			float pl = 0.5 + 0.5 * sin(rp.x * 90.0 + n1 * 3.0);
			c = toga_color.rgb * (0.75 + 0.35 * pl) * (0.9 + 0.2 * n2);
			float borde = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
			c += toga_color.rgb * borde * 0.8;
			rugosidad = 0.7;
		} else if (extra == 2) {
			c = gorguera_color.rgb * (0.85 + 0.15 * n2);
			c = mix(c, c * vec3(0.92, 0.86, 0.7), smoothstep(0.5, 0.8, n1) * 0.6);
			rugosidad = 0.8;
			cara = true;
		} else if (extra == 3) {
			c = birrete_color.rgb * (0.9 + 0.2 * n2);
			rugosidad = 0.6;
		} else if (extra == 4) {
			c = vec3(0.03);
			rugosidad = 0.3;
		} else if (extra == 5) {
			c = vec3(0.02);
			float vineta = 1.0 - 0.35 * n2;
			emision = pantalla_color.rgb * pantalla_fuerza * vineta;
			rugosidad = 0.1;
		} else if (extra == 6) {
			c = vec3(0.6);
			emision = aro_color.rgb * aro_fuerza;
			rugosidad = 0.2;
		} else {
			// caparazón: quitina oscura y brillosa con vetas
			c = caparazon_color.rgb * (0.7 + 0.6 * n2) + vec3(0.03, 0.02, 0.0) * smoothstep(0.55, 0.7, n1);
			rugosidad = 0.22;
		}
	}
	// luz del celular desde abajo: cara, ojos, borde de la capucha
	if (luz_celular_fuerza > 0.0 && cara) {
		vec3 fuente = ojos + luz_celular_rel;
		vec3 hacia = fuente - rp;
		float dist = length(hacia);
		float caida = 1.0 / (1.0 + pow(dist / luz_celular_alcance, 2.0) * 5.0);
		// las caras que ven hacia abajo y al frente reciben más
		vec3 arriba = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		vec3 frente = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
		float ve = clamp(dot(NORMAL, normalize(-arriba * 0.7 + frente * 0.7)) * 0.7 + 0.3, 0.0, 1.0);
		emision += c * luz_celular.rgb * luz_celular_fuerza * caida * ve * (1.0 + 1.2 * noche);
	}
	ALBEDO = c;
	ROUGHNESS = rugosidad;
	EMISSION = emision * (1.0 + noche * 0.5);
	ALPHA = (clase == 3 || clase == 4) ? tex.a : 1.0;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
