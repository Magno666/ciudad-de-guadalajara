shader_type spatial;
// Personajes realistas (MakeHuman CC0 + animaciones UAL de Quaternius, ver
// docs/animaciones.md). Una sola superficie por personaje (1 draw call): la
// malla (la arma scripts/herramientas/preparar_personajes.gd) trae en COLOR.r
// la clase de cada vértice (/16: 0 piel, 1 ropa, 2 zapatos, 3 pelo, 4 cejas,
// 5 ojos), la UV original de su textura, en UV2 la (x, y) de reposo y en
// COLOR.b la z de reposo (+0.5). Cada clase lee su cuadro del atlas (mismos
// rectángulos que CUADROS en la herramienta). COLOR.g dice si la pieza de tela
// es de la camiseta o del pantalón. La ropa se tiñe por uniformes
// (vestir()), y en la espalda va el número.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 piel : source_color = vec4(1.0);           // multiplica la piel
uniform vec4 camiseta : source_color = vec4(0.93, 0.91, 0.85, 1.0);
uniform vec4 short_color : source_color = vec4(0.87, 0.86, 0.81, 1.0); // pantalón
uniform vec4 tenis : source_color = vec4(0.84, 0.83, 0.78, 1.0);
uniform vec4 marino : source_color = vec4(0.17, 0.2, 0.25, 1.0);  // número
uniform vec4 pelo : source_color = vec4(1.0);           // multiplica el pelo
// Tono de piel y de pelo de destino (peatones variados, Protagonista moreno): se
// tiñe con color × (luminancia / luminancia media), como la ropa, y así se
// conserva el detalle de la textura. tenir_* = 0 deja la textura tal cual.
uniform vec4 piel_color : source_color = vec4(0.66, 0.45, 0.32, 1.0);
uniform float tenir_piel = 0.0;
uniform float lum_piel = 0.6;
uniform vec4 pelo_color : source_color = vec4(0.12, 0.09, 0.07, 1.0);
uniform float tenir_pelo = 0.0;
uniform float lum_pelo = 0.2;
uniform float tenir_arriba = 1.0;   // 0 = la textura tal cual, 1 = del color de `camiseta`
uniform float tenir_abajo = 1.0;
uniform float tenir_zapatos = 0.0;
uniform float lum_arriba = 0.6;     // luminancia media de la tela de arriba y de abajo
uniform float lum_abajo = 0.4;      // (las calcula la herramienta)
uniform int numero = 18;            // en la espalda y chico en el pecho (-1 = sin número)
uniform vec2 numero_espalda = vec2(0.0, 1.3);
uniform float numero_alto = 0.22;
uniform vec2 numero_pecho = vec2(0.09, 1.36);
uniform float numero_pecho_alto = 0.075;
// Acné (RasgosPersonaje, solo los Protagonistas): máscara en la UV de la piel,
// en el rectángulo `acne_rect` (R granos activos, G cicatrices, B pozos).
// acne = 0 (por omisión: peatones genéricos, policías…) = capa apagada.
uniform float acne = 0.0;
uniform sampler2D acne_mascara : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec4 acne_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 acne_activo : source_color = vec4(0.54, 0.18, 0.15, 1.0);
uniform float acne_activo_fuerza = 0.85;
uniform vec4 acne_cicatriz : source_color = vec4(0.37, 0.21, 0.15, 1.0);
uniform float acne_cicatriz_fuerza = 0.55;
uniform float acne_pozo_oscuro = 0.45;
uniform float acne_relieve = 1.2;

varying flat int clase;
varying vec2 reposo;
varying float z_reposo;
varying float tela_arriba;  // 1 = pieza de la camiseta, 0 = del pantalón (por isla de UV)

void vertex() {
	clase = int(COLOR.r * 16.0 + 0.5);
	reposo = UV2;
	z_reposo = COLOR.b - 0.5;
	tela_arriba = COLOR.g;
}

// Cuadro del atlas (x, y, lado) en UV, como CUADROS (atlas de 2048 px).
vec4 cuadro(int c) {
	if (c == 0) return vec4(0.0, 0.0, 0.5, 0.5);
	if (c == 1) return vec4(0.5, 0.0, 0.5, 0.5);
	if (c == 2) return vec4(0.0, 0.5, 0.25, 0.25);
	if (c == 3) return vec4(0.25, 0.5, 0.25, 0.25);
	if (c == 4) return vec4(0.5, 0.5, 0.125, 0.125);
	return vec4(0.625, 0.5, 0.125, 0.125);
}

float digito(int d, vec2 uv) {
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return 0.0;
	int m[10] = int[10](0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F);
	int bits = m[clamp(d, 0, 9)];
	float g = 0.2;
	float s = 0.0;
	if ((bits & 1) != 0 && uv.y > 1.0 - g) s = 1.0;
	if ((bits & 64) != 0 && abs(uv.y - 0.5) < g * 0.5) s = 1.0;
	if ((bits & 8) != 0 && uv.y < g) s = 1.0;
	bool arriba = uv.y > 0.5;
	if ((bits & 32) != 0 && arriba && uv.x < g * 1.2) s = 1.0;
	if ((bits & 2) != 0 && arriba && uv.x > 1.0 - g * 1.2) s = 1.0;
	if ((bits & 16) != 0 && !arriba && uv.x < g * 1.2) s = 1.0;
	if ((bits & 4) != 0 && !arriba && uv.x > 1.0 - g * 1.2) s = 1.0;
	return s;
}

float numero_en(vec2 p, vec2 centro, float alto) {
	if (numero < 0) return 0.0;
	float ancho = alto * 0.55;
	float sep = alto * 0.18;
	vec2 q = (p - centro) / vec2(ancho, alto) + vec2(0.0, 0.5);
	int dec = numero / 10;
	int uni = numero - dec * 10;
	float s = 0.0;
	if (dec > 0) {
		s += digito(dec, vec2(q.x + 1.0 + sep / ancho * 0.5, q.y));
		s += digito(uni, vec2(q.x - sep / ancho * 0.5, q.y));
	} else {
		s += digito(uni, vec2(q.x + 0.5, q.y));
	}
	return clamp(s, 0.0, 1.0);
}

void fragment() {
	vec4 r = cuadro(clase);
	vec2 uv_local = UV;
	// sin salirse del cuadro (el filtro no lee el vecino)
	vec2 uv_atlas = r.xy + clamp(fract(uv_local), vec2(0.002), vec2(0.998)) * r.zw;
	vec4 tex = textureGrad(atlas, uv_atlas, dFdx(uv_local) * r.zw, dFdy(uv_local) * r.zw);
	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 c = tex.rgb;
	float rugosidad = 0.85;
	if (clase == 0) {
		c = mix(tex.rgb, piel_color.rgb * clamp(lum / lum_piel, 0.0, 1.5), tenir_piel) * piel.rgb;
		rugosidad = 0.6;
		if (acne > 0.0) {
			// sin ramas por fragmento: las derivadas (mipmap y relieve) deben
			// calcularse igual en todo el cuadrito de píxeles
			vec2 q = (fract(uv_local) - acne_rect.xy) / acne_rect.zw;
			float dentro = step(0.0, q.x) * step(q.x, 1.0) * step(0.0, q.y) * step(q.y, 1.0);
			{
				vec3 m = texture(acne_mascara, q).rgb * acne * dentro;
				float luz = clamp(lum / lum_piel, 0.6, 1.3);
				// después del tinte moreno: así el rojo no se pierde
				c = mix(c, acne_cicatriz.rgb * luz, clamp(m.g * acne_cicatriz_fuerza, 0.0, 1.0));
				c = mix(c, acne_activo.rgb * luz, clamp(m.r * acne_activo_fuerza, 0.0, 1.0));
				c *= 1.0 - clamp(m.b * acne_pozo_oscuro, 0.0, 0.9);
				rugosidad = mix(rugosidad, 0.42, clamp(m.r, 0.0, 1.0));  // el grano brilla un poco
				// relieve sin tangentes (derivadas de pantalla): grano afuera, pozo adentro
				float h = (m.r - m.b) * acne_relieve * 0.0015;
				vec3 dpx = dFdx(VERTEX);
				vec3 dpy = dFdy(VERTEX);
				vec3 r1 = cross(dpy, NORMAL);
				vec3 r2 = cross(NORMAL, dpx);
				float det = dot(dpx, r1);
				vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
				NORMAL = normalize(abs(det) * NORMAL - grad);
			}
		}
	} else if (clase == 1) {
		bool arriba = tela_arriba > 0.5;
		vec3 tinte = arriba ? camiseta.rgb : short_color.rgb;
		float k = arriba ? tenir_arriba : tenir_abajo;
		float media = arriba ? lum_arriba : lum_abajo;
		c = mix(tex.rgb, tinte * clamp(lum / media, 0.0, 1.6), k);
		if (arriba) {
			float n = z_reposo < -0.03
				? numero_en(vec2(-reposo.x, reposo.y), numero_espalda, numero_alto)
				: numero_en(reposo, numero_pecho, numero_pecho_alto);
			c = mix(c, marino.rgb * clamp(lum / lum_arriba, 0.5, 1.2), n);
		}
	} else if (clase == 2) {
		c = mix(tex.rgb, tenis.rgb * clamp(lum / 0.5, 0.0, 1.6), tenir_zapatos);
	} else if (clase == 3 || clase == 4) {
		c = mix(tex.rgb, pelo_color.rgb * clamp(lum / lum_pelo, 0.0, 1.8), tenir_pelo) * pelo.rgb;
		rugosidad = 0.7;
	} else if (clase == 5) {
		rugosidad = 0.2;
	}
	ALBEDO = c;
	ROUGHNESS = rugosidad;
	// pelo y cejas son tarjetas con transparencia: recorte (sin mezclar)
	ALPHA = (clase == 3 || clase == 4) ? tex.a : 1.0;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
