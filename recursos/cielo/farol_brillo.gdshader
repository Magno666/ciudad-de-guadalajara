shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, world_vertex_coords;
// Brillo de los faroles de noche (scripts/cielo/faroles_noche.gd). Una MultiMesh con
// una instancia por farol: el cuadro de malla se vuelve de frente a la cámara
// (cabeza del farol) o se acuesta en el piso (charco de luz), según `piso`.
// Aditivo, sin luz: no cuesta luces de verdad. Las instancias solo trasladan
// (sin giro ni escala): con world_vertex_coords, VERTEX - origen = vértice de la malla.

uniform vec3 color : source_color = vec3(1.0, 0.78, 0.45);
uniform float fuerza = 1.0;       // 0 de día (el script apaga el nodo), 1 de noche
uniform bool piso = false;
uniform float tam = 1.6;          // m (cabeza) o radio del charco (piso)
uniform float lejos_m = 450.0;    // se desvanece hacia aquí
uniform float neblina = 0.0;      // con lluvia, halo más grande y suave

varying float v_fade;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 v = VERTEX - o;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float d = distance(o, cam);
	v_fade = 1.0 - smoothstep(lejos_m * 0.6, lejos_m, d);
	if (piso) {
		// cuadro acostado en el piso (la malla es un QuadMesh en XY)
		VERTEX = o + vec3(v.x, 0.0, v.y) * tam * 2.0;
		v_fade *= 1.0 - smoothstep(60.0, 120.0, d);
	} else {
		// de frente a la cámara; crece un poco de lejos para que se vea el punto
		float s = tam * (1.0 + neblina) * (1.0 + clamp(d / 150.0, 0.0, 2.0));
		vec3 derecha = INV_VIEW_MATRIX[0].xyz;
		vec3 arriba = INV_VIEW_MATRIX[1].xyz;
		VERTEX = o + (derecha * v.x + arriba * v.y) * s;
	}
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float a;
	if (piso) {
		a = pow(max(1.0 - r, 0.0), 1.6) * 0.32;
	} else {
		a = pow(max(1.0 - r, 0.0), 2.2) * 0.9 + pow(max(1.0 - r, 0.0), 12.0) * 2.0;
	}
	ALBEDO = color * a * fuerza * v_fade;
}
