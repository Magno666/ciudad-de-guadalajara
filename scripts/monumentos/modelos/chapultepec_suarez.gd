extends RefCounted
## Estatua del cadete Vicente Suárez en el camellón de Av. Chapultepec, en el
## cruce con Pedro Moreno (guadalajara.cc; no está en OSM). Una de las estatuas
## de los seis Niños Héroes del Paseo Chapultepec. Postura, autor y medidas NO
## documentados: cadete de uniforme y kepí con el fusil al costado (aproximado).

func construir(k: KitMonumento) -> void:
	var r := Estatua.pedestal(k, Vector3.ZERO, 180.0, {"alto": 1.6, "ancho": 1.1})
	Estatua.figura(k, Vector3(0, r[0], 0), 180.0, {"alto": 2.1, "atuendo": "uniforme_militar", "tocado": "kepi",
		"gesto": "lanza", "pelo": "corto", "robusto": 0.0})


func placas() -> Dictionary:
	var b := Basis(Vector3.UP, PI)
	return {"chapultepec_vicente_suarez": {"pos": b * Vector3(0, 1.6 * 0.55, 1.1 * 0.5 + 0.03), "normal": b * Vector3.BACK}}
