extends RefCounted
## Casa Museo López Portillo (Liceo 177; casona de los siglos XVII–XVIII que
## fue del convento de Santo Domingo y se vendió en 1753; casa de la familia de
## José López Portillo y Rojas; la compró el Ayuntamiento en 1979 y abrió como
## museo el 10 de mayo de 1982; Wikipedia). Casona con PATIO central y
## ventanas con el monograma «J.L.P.». Fachada al oriente (+x local), a la
## calle Liceo. Sin huella OSM (solo el punto del museo): exclusión manual
## ~27 × 28 m sobre las huellas ML. Un nivel alto con ventanas enrejadas y
## portada de cantera; medidas y número de vanos aproximados.

const C := Color(0.93, 0.88, 0.76)
const CANTERA := Color(0.8, 0.7, 0.58)
const ALTO := 7.5
const X := 13.5
const Z := 14.0


func construir(k: KitMonumento) -> void:
	EdificioHistorico.casona(k, -X, -Z, X, Z, ALTO, 7.0, "liso", C)
	var pol := KitMonumento.rect(-X, -Z, X, Z)
	var frente := EdificioHistorico.borde_hacia(pol, Vector3.RIGHT)
	var largo: float = frente["largo"]
	var m := largo * 0.5
	EdificioHistorico.fachada(k, frente, {"paso": 4.0, "margen": 1.5, "col": CANTERA, "zocalo": 0.9, "saltar": [[m - 2.6, m + 2.6]],
		"niveles": [{"y": 3.6, "h": 3.6, "w": 1.6, "cas": "vidrio"}]})
	k.con(frente["xf"], func() -> void:
		# cornisa y pretil, portada de cantera con frontón y el monograma
		k.caja(Vector3(m, ALTO - 0.2, 0.2), Vector3(largo + 0.4, 0.4, 0.5), "liso", CANTERA, 2.0)
		k.caja(Vector3(m, ALTO + 0.4, 0.0), Vector3(largo, 0.8, 0.4), "liso", C, 2.0)
		k.caja(Vector3(m, 3.4, 0.2), Vector3(4.6, 6.8, 0.4), "cantera_rosa", CANTERA, 2.0)
		k.vano(Vector3(m, 2.4, 0.42), Vector3.BACK, 2.4, 4.4, "puerta", CANTERA)
		for s: float in [-1.0, 1.0]:
			k.caja(Vector3(m + 1.9 * s, 3.4, 0.5), Vector3(0.5, 6.8, 0.25), "liso", CANTERA.lightened(0.08), 1.0)
		k.fronton(Vector3(m, 6.8, 0.35), 0.0, 5.2, 1.3, 0.5, "liso", CANTERA.lightened(0.06))
		k.texto(Vector3(m, 5.6, 0.42), Vector3.BACK, "J.L.P.", 0.4, Color(0.3, 0.24, 0.18))
	)
	# las otras fachadas (si quedan a la vista): aplanado liso con cornisa
	for e in EdificioHistorico.bordes(pol):
		if e != frente:
			k.con(e["xf"], func() -> void:
				k.caja(Vector3(e["largo"] * 0.5, ALTO - 0.2, 0.2), Vector3(e["largo"] + 0.4, 0.4, 0.5), "liso", CANTERA, 2.0)
			)
