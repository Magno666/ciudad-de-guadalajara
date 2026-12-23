shader_type sky;
// Cielo del juego (scripts/cielo/cielo.gd lo alimenta cada cuadro): degradado por
// hora, sol, luna, estrellas y nubes. Sin TIME (el script pasa el desplazamiento
// de las nubes y el titileo): así el cielo no cambia solo en las pruebas con la
// hora fija. Ni el ambiente ni los reflejos salen de aquí (ambiente por color,
// reflejos apagados en Mundo.tscn): solo se dibuja el fondo, 1 draw call.

uniform vec3 color_arriba : source_color = vec3(0.3, 0.5, 0.85);
uniform vec3 color_horizonte : source_color = vec3(0.75, 0.8, 0.85);
// Color de la neblina: el horizonte se funde con él (la ciudad lejana se pierde ahí).
uniform vec3 color_niebla : source_color = vec3(0.75, 0.8, 0.85);
uniform vec3 color_sol : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 dir_sol = vec3(0.0, 1.0, 0.0);   // hacia el sol
uniform vec3 dir_luna = vec3(0.0, -1.0, 0.0);
uniform float tam_sol = 0.9994;    // coseno del radio del disco
uniform float tam_luna = 0.99955;
uniform float noche : hint_range(0.0, 1.0) = 0.0;
uniform float gris : hint_range(0.0, 1.0) = 0.0;     // nublado / lluvia
uniform float nubes : hint_range(0.0, 1.0) = 0.3;    // cobertura
uniform vec2 nubes_desp = vec2(0.0);                 // desplazamiento (viento)
uniform float nubes_escala = 0.35;
uniform vec3 nubes_color : source_color = vec3(1.0);
uniform vec3 nubes_sombra : source_color = vec3(0.55, 0.58, 0.64);
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform float estrellas_umbral = 0.994;
uniform float estrellas_brillo = 1.8;
uniform float titileo = 0.0;
uniform float relampago : hint_range(0.0, 1.0) = 0.0;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	float arriba = clamp(y, 0.0, 1.0);
	// degradado: horizonte → arriba, y la franja del horizonte con la neblina
	vec3 col = mix(color_horizonte, color_arriba, pow(arriba, 0.55));
	col = mix(col, color_niebla, 1.0 - smoothstep(0.0, 0.12, y));
	// resplandor del sol (atardecer: grande y anaranjado cerca del horizonte)
	float cs = dot(d, dir_sol);
	float bajo = 1.0 - smoothstep(0.0, 0.45, dir_sol.y);
	float resplandor = pow(max(cs, 0.0), 6.0) * (0.15 + 0.6 * bajo) * smoothstep(-0.25, 0.02, dir_sol.y);
	col += color_sol * resplandor * (1.0 - 0.7 * gris);
	// gris del nublado
	float lum = dot(col, vec3(0.3, 0.55, 0.15));
	col = mix(col, vec3(lum) * vec3(0.95, 0.97, 1.0), gris);

	// nubes en un plano: coordenadas = dirección / altura
	float densidad = 0.0;
	if (y > 0.0) {
		vec2 p = d.xz / (y + 0.08) * nubes_escala + nubes_desp;
		float n = texture(ruido, p).r * 0.62 + texture(ruido, p * 2.3 + vec2(0.37, 0.71)).r * 0.38;
		float corte = 1.0 - nubes;
		densidad = smoothstep(corte - 0.08, corte + 0.22, n) * smoothstep(0.0, 0.18, y);
		densidad = min(densidad * (0.75 + 0.35 * nubes), 1.0);
	}

	// estrellas y luna (detrás de las nubes)
	float despejado = 1.0 - densidad;
	if (noche > 0.01 && y > 0.0) {
		vec3 q = d * 260.0;
		vec3 celda = floor(q);
		float h = hash13(celda);
		if (h > estrellas_umbral) {
			vec3 centro = celda + 0.5 + (vec3(hash13(celda + 7.1), hash13(celda + 3.3), hash13(celda + 1.9)) - 0.5) * 0.5;
			float r = length(q - centro);
			float brillo = (1.0 - smoothstep(0.06, 0.3, r)) * (0.6 + 0.4 * sin(titileo + h * 900.0)) * estrellas_brillo * (h - estrellas_umbral) / (1.0 - estrellas_umbral);
			col += vec3(0.9, 0.93, 1.0) * brillo * noche * despejado * smoothstep(0.02, 0.25, y) * (1.0 - gris);
		}
	}
	float cl = dot(d, dir_luna);
	if (dir_luna.y > -0.05) {
		float disco = smoothstep(tam_luna - 0.00004, tam_luna + 0.00004, cl);
		// manchas (mares) con el ruido
		vec3 lado = normalize(cross(dir_luna, vec3(0.0, 1.0, 0.0)) + vec3(1e-4));
		vec2 uv = vec2(dot(d - dir_luna, lado), dot(d - dir_luna, cross(lado, dir_luna))) * 30.0;
		float mar = texture(ruido, uv + 0.5).r;
		vec3 luna = vec3(0.92, 0.93, 0.98) * (0.75 + 0.35 * mar);
		float halo = pow(max(cl, 0.0), 400.0) * 0.25;
		col = mix(col, luna, disco * noche * (1.0 - 0.85 * densidad));
		col += vec3(0.6, 0.65, 0.8) * halo * noche * despejado;
	}
	// disco del sol
	if (dir_sol.y > -0.05) {
		float disco = smoothstep(tam_sol - 0.0001, tam_sol + 0.0001, cs);
		col = mix(col, color_sol * 4.0, disco * (1.0 - 0.95 * densidad) * (1.0 - gris * 0.8));
	}

	// color de las nubes: lado del sol más claro, base más oscura; de noche oscuras
	vec3 nc = mix(nubes_sombra, nubes_color, 0.55 + 0.45 * pow(max(cs, 0.0), 3.0));
	nc += color_sol * pow(max(cs, 0.0), 12.0) * 0.6 * (1.0 - gris);
	nc = mix(nc, nubes_sombra * 0.7, gris * 0.6);
	col = mix(col, nc, densidad * 0.92);
	col += vec3(0.75, 0.8, 1.0) * relampago * (0.4 + 0.6 * densidad);
	COLOR = col;
}
