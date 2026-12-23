shader_type spatial;
// Cables de luz/teléfono (scripts/casas/detalles_casas.gd, malla «cable» de
// kit_casas.gd): cintas de una cara vistas por los dos lados.
render_mode cull_disabled;

uniform vec3 color_cable : source_color = vec3(0.05, 0.05, 0.05);

void fragment() {
	ALBEDO = color_cable;
	ROUGHNESS = 0.55;
	SPECULAR = 0.2;
}
