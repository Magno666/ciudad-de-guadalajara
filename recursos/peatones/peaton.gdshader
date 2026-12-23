shader_type spatial;
// Peatones: una sola malla por pieza para todos; cada persona se viste con su
// fila de la paleta (INSTANCE_CUSTOM.x). La zona de ropa de cada vértice va en
// UV.x (tono en UV.y), ver ModeloVecino.Zona; la columna de la paleta es
// la zona. Los accesorios marcan sus vértices con UV2.x = bit + 1 y se aplastan
// si la máscara (INSTANCE_CUSTOM.y) no los trae. Las zonas >= 16 (dorsal,
// escudo, vivos) solo se ven si la columna 31 de la fila está en rojo.
// No se usa COLOR: con MultiMesh sin colores por instancia no es confiable.
// Los colores van tal cual (sRGB), igual que el material de color de vértice
// del modelo en GL Compatibility (comparado lado a lado en el desfile).

uniform sampler2D paleta : filter_nearest;
uniform float rugosidad = 0.88;

varying vec3 color;

void vertex() {
	int fila = int(INSTANCE_CUSTOM.x + 0.5);
	int mascara = int(INSTANCE_CUSTOM.y + 0.5);
	int zona = int(UV.x + 0.5);
	int acc = int(UV2.x + 0.5);
	bool uniforme = texelFetch(paleta, ivec2(31, fila), 0).r > 0.5;
	if ((acc > 0 && ((mascara >> (acc - 1)) & 1) == 0) || (zona >= 16 && !uniforme)) {
		VERTEX = vec3(0.0);
	}
	color = min(texelFetch(paleta, ivec2(zona, fila), 0).rgb * UV.y, vec3(1.0));
}

void fragment() {
	ALBEDO = color;
	ROUGHNESS = rugosidad;
}
