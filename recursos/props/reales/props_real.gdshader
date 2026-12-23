shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Mobiliario realista (scripts/herramientas/hornear_props_reales.gd), en MultiMesh
// cerca de la cámara (scripts/props/props_cercanos.gd).
//   UV = atlas; COLOR.rgb = tinte (sRGB) que multiplica al atlas; UV2.x = rugosidad.
// Cada instancia a más de `radio` de `centro` (la cámara, lo pone PropsCercanos)
// se aplasta: de ahí en adelante se ve la versión lejana. La versión lejana
// (`invertir`, en las MultiMesh de los cuadros) se aplasta al revés.

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 centro = vec3(0.0);
uniform float radio = 60.0;
uniform bool invertir = false;

varying vec3 tinte;
varying float rug;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	if ((distance(o.xz, centro.xz) > radio) != invertir) {
		VERTEX = vec3(0.0);
	}
	vec3 c = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		c = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
	}
	tinte = c;
	rug = UV2.x;
}

void fragment() {
	ALBEDO = texture(atlas, UV).rgb * tinte;
	ROUGHNESS = rug;
}
