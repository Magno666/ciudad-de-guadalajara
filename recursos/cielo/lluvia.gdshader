shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, world_vertex_coords;
// Lluvia barata (scripts/cielo/cielo.gd): una MultiMesh de N rayitas, 1 draw call,
// sin partículas ni nada en el CPU. Cada gota sale de INSTANCE_ID: su lugar en una
// caja alrededor de la cámara que se repite en el mundo (las gotas no "nadan" al
// mover la cámara) y su altura cae con `tiempo`. `cantidad` (0..1) apaga gotas.

uniform float tiempo = 0.0;
uniform float radio = 22.0;
uniform float alto = 16.0;
uniform float velocidad = 20.0;
uniform float cantidad : hint_range(0.0, 1.0) = 1.0;
uniform vec4 color : source_color = vec4(0.75, 0.8, 0.88, 0.32);
uniform float luz = 1.0;   // de noche las gotas casi no se ven
uniform vec2 inclinacion = vec2(0.06, 0.02);  // viento

float hash(float n) {
	return fract(sin(n) * 43758.5453123);
}

varying float v_fade;

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 s = vec3(hash(id * 1.731 + 0.3), hash(id * 3.117 + 5.1), hash(id * 7.31 + 1.7));
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float lado = 2.0 * radio;
	vec3 p;
	p.x = cam.x + (fract(s.x - cam.x / lado) - 0.5) * lado;
	p.z = cam.z + (fract(s.z - cam.z / lado) - 0.5) * lado;
	float caida = fract(s.y + tiempo * velocidad / alto);
	p.y = cam.y + alto * 0.55 - caida * alto;
	p.xz += inclinacion * (caida - 0.5) * alto;
	// de frente a la cámara, pero siempre vertical
	vec3 derecha = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z) + vec3(1e-5));
	vec3 eje = normalize(vec3(inclinacion.x, -1.0, inclinacion.y));
	VERTEX = p + derecha * VERTEX.x - eje * VERTEX.y;
	float dist = distance(p, cam);
	v_fade = smoothstep(0.8, 2.5, dist) * (1.0 - smoothstep(radio * 0.7, radio, dist));
	if (hash(id * 0.917 + 9.3) > cantidad) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	float borde = 1.0 - abs(UV.x * 2.0 - 1.0);
	float punta = smoothstep(0.0, 0.3, UV.y) * smoothstep(1.0, 0.6, UV.y);
	ALBEDO = color.rgb * luz;
	ALPHA = color.a * borde * punta * v_fade;
}
