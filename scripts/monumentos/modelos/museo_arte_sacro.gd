extends RefCounted
## Museo de Arte Sacro de Guadalajara (Arzobispado; Liceo 17, esquina con
## Morelos, detrás de la Catedral; abrió hacia abril de 2012; The Guadalajara
## Reporter). Edificio de 3½ niveles alrededor de un atrio central, con entrada
## enmarcada en cantera. Huella OSM way 1250064777 (~19 × 29 m, rot = 2.4):
## fachada al oriente (+x local, Liceo) y al sur (+z, Morelos). Aplanado claro
## con marcos y cornisas de cantera. Vanos y alturas aproximados.

const C := Color(0.93, 0.9, 0.82)
const CANTERA := Color(0.8, 0.72, 0.6)
const ALTO := 14.0


func construir(k: KitMonumento) -> void:
	var pol := k.huella()
	EdificioHistorico.masa(k, pol, ALTO, "liso", C, 0.45)
	var est := {"paso": 3.6, "margen": 1.4, "col": CANTERA, "zocalo": 1.0, "impostas": [4.6, 8.8],
		"niveles": [{"y": 2.4, "h": 2.6, "w": 1.4, "cas": "vidrio"},
			{"y": 6.8, "h": 2.6, "w": 1.3, "cas": "vidrio", "balcon": true},
			{"y": 11.0, "h": 2.4, "w": 1.3, "cas": "vidrio"}]}
	var oriente := EdificioHistorico.borde_hacia(pol, Vector3.RIGHT)
	var sur := EdificioHistorico.borde_hacia(pol, Vector3.BACK)
	for e in [oriente, sur]:
		var es: Dictionary = est.duplicate(true)
		var m: float = e["largo"] * 0.5
		if e == oriente:
			es["saltar"] = [[m - 2.2, m + 2.2]]
		EdificioHistorico.fachada(k, e, es)
	k.con(oriente["xf"], func() -> void:
		var m: float = oriente["largo"] * 0.5
		k.caja(Vector3(m, 2.6, 0.22), Vector3(3.8, 5.2, 0.45), "cantera_rosa", CANTERA, 2.0)
		k.vano(Vector3(m, 2.1, 0.46), Vector3.BACK, 2.2, 4.0, "madera", CANTERA)
		k.caja(Vector3(m, 5.35, 0.45), Vector3(4.4, 0.3, 0.6), "liso", CANTERA.lightened(0.06), 1.0)
		k.texto(Vector3(m, 4.75, 0.48), Vector3.BACK, "MUSEO DE ARTE SACRO", 0.28, Color(0.3, 0.24, 0.18))
		EdificioHistorico.balaustrada(k, 0.4, oriente["largo"] - 0.4, ALTO, CANTERA)
	)
