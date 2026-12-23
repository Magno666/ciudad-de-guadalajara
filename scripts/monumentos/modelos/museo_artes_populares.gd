extends RefCounted
## Museo de las Artes Populares de Jalisco (San Felipe 211; planta baja del
## siglo XVIII y alta del XIX; fue casa, escuela y escuela de música; el Estado
## la restauró en 1997–1999 y abrió como museo el 31 de mayo de 2000; más de
## 1,600 piezas; Wikipedia). Dos niveles, fachada ecléctica/neoclásica con
## balcones, puertas de madera y azulejos. Fachada al norte (-z local), a San
## Felipe. Sin huella OSM: exclusión manual ~26 × 29 m sobre las huellas ML.
## Con patio. Vanos y medidas aproximados.

const C := Color(0.9, 0.82, 0.62)
const CANTERA := Color(0.78, 0.7, 0.6)
const ALTO := 10.5
const X := 13.0
const Z := 14.5


func construir(k: KitMonumento) -> void:
	EdificioHistorico.casona(k, -X, -Z, X, Z, ALTO, 7.0, "liso", C, 2)
	var pol := KitMonumento.rect(-X, -Z, X, Z)
	var frente := EdificioHistorico.borde_hacia(pol, Vector3.FORWARD)
	var largo: float = frente["largo"]
	var m := largo * 0.5
	EdificioHistorico.fachada(k, frente, {"paso": 4.2, "margen": 1.6, "col": CANTERA, "zocalo": 1.0, "impostas": [5.2],
		"pilastras": [0.0, ALTO - 0.3], "saltar": [[m - 2.4, m + 2.4]],
		"niveles": [{"y": 2.6, "h": 3.2, "w": 1.6, "cas": "puerta"},
			{"y": 7.6, "h": 3.0, "w": 1.4, "cas": "vidrio", "balcon": true, "fronton": true}]})
	# costado a Pino Suárez (la casona hace esquina)
	var oriente := EdificioHistorico.borde_hacia(pol, Vector3.RIGHT)
	EdificioHistorico.fachada(k, oriente, {"paso": 4.2, "margen": 1.6, "col": CANTERA, "zocalo": 1.0, "impostas": [5.2],
		"pilastras": [0.0, ALTO - 0.3],
		"niveles": [{"y": 2.6, "h": 2.8, "w": 1.4, "cas": "vidrio"},
			{"y": 7.6, "h": 3.0, "w": 1.4, "cas": "vidrio", "balcon": true}]})
	var lo: float = oriente["largo"]
	k.con(oriente["xf"], func() -> void:
		k.caja(Vector3(lo * 0.5, ALTO - 0.2, 0.25), Vector3(lo + 0.5, 0.45, 0.6), "liso", CANTERA, 2.0)
	)
	k.con(frente["xf"], func() -> void:
		k.caja(Vector3(m, ALTO - 0.2, 0.25), Vector3(largo + 0.5, 0.45, 0.6), "liso", CANTERA, 2.0)
		k.caja(Vector3(m, ALTO + 0.45, 0.0), Vector3(largo, 0.9, 0.4), "liso", C, 2.0)
		# portón de madera con marco de cantera y balcón central más grande
		k.caja(Vector3(m, 2.5, 0.2), Vector3(4.2, 5.0, 0.4), "cantera_rosa", CANTERA, 2.0)
		k.vano(Vector3(m, 2.2, 0.42), Vector3.BACK, 2.6, 4.2, "madera", CANTERA)
		EdificioHistorico.vano(k, Vector3(m, 7.6, 0.0), 2.0, 3.2, "vidrio", CANTERA, true, true, true)
		# franja de azulejo bajo la cornisa y en el rodapié
		if not k.lejos:
			k.caja(Vector3(m, ALTO - 0.75, 0.05), Vector3(largo - 0.6, 0.6, 0.1), "azulejo_azul", Color(1, 1, 1), 1.2)
			k.texto(Vector3(m, 5.75, 0.3), Vector3.BACK, "MUSEO DE LAS ARTES POPULARES", 0.32, Color(0.3, 0.24, 0.18))
	)
