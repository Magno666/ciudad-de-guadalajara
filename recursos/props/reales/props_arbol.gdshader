shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Árbol realista de cerca: cuadros cruzados con fotos del árbol de Poly Haven
// (scripts/herramientas/hornear_arbol_impostor.gd). Recorte por alfa.
// Igual que props_real: más lejos que `radio` de `centro` se aplasta.

uniform sampler2D fotos : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 centro = vec3(0.0);
uniform float radio = 60.0;
uniform float corte : hint_range(0.0, 1.0) = 0.45;
// Cuadros vistos de canto (|normal · vista| chico) se recortan: si no, la foto
// aplastada se ve como una raya oscura atravesada.
uniform vec2 canto = vec2(0.12, 0.3);
// Cuánto se toma la normal "hacia arriba" en vez de la del cuadro (1 = todos los
// árboles con la luz del piso, sin importar hacia dónde mire la foto) y brillo
// de la foto (las fotos traen la sombra de la copa ya puesta).
uniform float normal_arriba : hint_range(0.0, 1.0) = 0.9;
uniform float brillo = 1.25;
// Copa pegada a la cámara (el brazo de la cámara no choca con las copas: no
// tienen colisión): a menos de cerca.x m no se dibuja, entre cerca.x y cerca.y
// se desvanece con tramado (docs/arboles_calle.md). (0, 0) = apagado.
uniform vec2 cerca = vec2(1.5, 3.5);

// Tinte por árbol (scripts/props/arboles_osm.gd): INSTANCE_CUSTOM.rgb * 2 si
// INSTANCE_CUSTOM.a = 1; las MultiMesh sin datos propios (Mob_arbol) quedan igual.
varying vec3 v_tinte;

void vertex() {
	v_tinte = INSTANCE_CUSTOM.a > 0.5 ? INSTANCE_CUSTOM.rgb * 2.0 : vec3(1.0);
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	if (distance(o.xz, centro.xz) > radio) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec4 t = texture(fotos, UV);
	ALBEDO = t.rgb * v_tinte * brillo;
	float de_frente = abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALPHA = t.a * smoothstep(canto.x, canto.y, de_frente);
	ALPHA_SCISSOR_THRESHOLD = corte;
	if (cerca.y > 0.0) {
		float f = clamp((length(VERTEX) - cerca.x) / max(cerca.y - cerca.x, 0.001), 0.0, 1.0);
		// ruido de gradiente intercalado: tramado estable por pixel
		float tram = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (f < 1.0 && f <= tram) {
			discard;
		}
	}
	ROUGHNESS = 0.9;
	// sin brillo especular: en un cuadro plano se veía como una sábana blanca
	SPECULAR = 0.0;
	// las dos caras con la luz de arriba (la normal del cuadro no es la de las hojas)
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, normal_arriba));
}
