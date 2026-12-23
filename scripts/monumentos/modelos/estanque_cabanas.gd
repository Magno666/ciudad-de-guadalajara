extends RefCounted
## Estanque redondo del jardín al sur del Hospicio Cabañas (OSM way 740129736
## natural=water, ~30 m de diámetro, y la fuente node 11627219296 al centro;
## el jardín es OSM way 1153506472). Sin ficha pública: brocal bajo de cantera
## y un chorro al centro (aproximado). Sin placa (no hay datos verificables).

const C := KitMonumento.CANTERA


func construir(k: KitMonumento) -> void:
	Fuente.vaso_redondo(k, Vector3.ZERO, 14.8, 0.45, 0.5, C, k.lados(32))
	k.cilindro(Vector3.ZERO, 1.2, 1.0, 0.0, 0.6, 10, "liso", C, 1.0)
	if not k.lejos:
		k.barra(Vector3(0, 0.6, 0), Vector3(0, 3.0, 0), 0.08, 4, "agua", Color.WHITE)
