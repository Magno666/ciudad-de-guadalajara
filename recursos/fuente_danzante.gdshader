shader_type spatial;
// Chorros «danzantes» (Las Danzarinas, frente al Cabañas): cada chorro es una
// barra vertical con base en y = 0 (espacio de la malla); el shader la estira y
// encoge en secuencia (ola que corre a lo largo de la fuente y alterna filas).
// Barato: solo vértices, sin partículas (GL Compatibility / cel).
render_mode cull_disabled, specular_disabled;

uniform float velocidad = 1.6;
uniform float onda = 0.22;      // desfase por metro a lo largo de la fuente (x)
uniform float alto_min = 0.15;  // fracción mínima del alto del chorro
uniform vec4 color_agua : source_color = vec4(0.78, 0.9, 1.0, 1.0);

void vertex() {
	float fase = TIME * velocidad - VERTEX.x * onda + step(0.0, VERTEX.z) * 1.7;
	float h = alto_min + (1.0 - alto_min) * (0.5 + 0.5 * sin(fase)) * (0.75 + 0.25 * sin(fase * 0.37 + 1.3));
	VERTEX.y *= h;
}

void fragment() {
	ALBEDO = color_agua.rgb;
	EMISSION = color_agua.rgb * 0.25;
	ROUGHNESS = 0.2;
}
