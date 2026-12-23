extends RefCounted
## Palacio Legislativo de Jalisco (Congreso del Estado; Av. Hidalgo 222, frente
## a la Plaza de la Liberación, entre el Museo Regional y el Palacio de
## Justicia). Unión de dos casonas neoclásicas de dos plantas: la de la esquina
## con Pino Suárez (poniente) y la de la esquina con Belén (oriente); recinto
## legislativo desde 1982 (Wikipedia). Huella OSM relation 11670552 (~69 × 72 m,
## rot = 1.8): la fachada principal es el borde sur (+z local), hacia Hidalgo.
## Cada casona conserva su portada; arriba, balcones con reja y frontoncitos,
## abajo ventanas enrejadas; pretil con balaustrada y asta bandera al centro.
## Número de vanos y alturas: aproximados (no hay planos publicados).

const C := Color(0.84, 0.72, 0.64)
const ALTO := 12.5
const ESTILO := {
	"paso": 4.3, "margen": 1.8, "col": Color(0.86, 0.76, 0.66), "zocalo": 1.0,
	"impostas": [6.4], "pilastras": [0.0, ALTO - 0.4],
	"niveles": [{"y": 3.2, "h": 2.9, "w": 1.6, "cas": "vidrio"},
		{"y": 9.1, "h": 3.0, "w": 1.5, "cas": "vidrio", "balcon": true, "fronton": true}]}


func construir(k: KitMonumento) -> void:
	var pol := k.huella()
	EdificioHistorico.masa(k, pol, ALTO, "cantera_rosa", C)
	var frente := EdificioHistorico.borde_hacia(pol, Vector3.BACK)
	for e in EdificioHistorico.bordes(pol):
		if e == frente:
			continue
		if e["largo"] > 9.0:
			var est := ESTILO.duplicate(true)
			est["niveles"][1]["balcon"] = false
			est["pilastras"] = []
			EdificioHistorico.fachada(k, e, est)
	var largo: float = frente["largo"]
	var portadas := [largo * 0.27, largo * 0.73]
	var est := ESTILO.duplicate(true)
	est["saltar"] = [[portadas[0] - 3.6, portadas[0] + 3.6], [portadas[1] - 3.6, portadas[1] + 3.6]]
	EdificioHistorico.fachada(k, frente, est)
	k.con(frente["xf"], func() -> void:
		for u: float in portadas:
			EdificioHistorico.portada(k, u, 6.6, 6.4, C.lightened(0.04), true, 2.8, 4.8)
			EdificioHistorico.vano(k, Vector3(u, 9.1, 0.0), 1.8, 3.2, "vidrio", C, true, true, true)
		EdificioHistorico.balaustrada(k, 0.5, largo - 0.5, ALTO, C.lightened(0.06))
		# remate central con el escudo de Jalisco (azulejo como placa) y asta
		var m := largo * 0.5
		var remate := PackedVector2Array([Vector2(-4.0, 0), Vector2(4.0, 0), Vector2(4.0, 1.0), Vector2(1.6, 2.6),
			Vector2(-1.6, 2.6), Vector2(-4.0, 1.0)])
		k.extruir(remate, Transform3D(Basis.IDENTITY, Vector3(m, ALTO + 0.9, -0.6)), 0.8, "sillar", C.lightened(0.04), 2.0)
		if not k.lejos:
			k.vano(Vector3(m, ALTO + 1.9, 0.22), Vector3.BACK, 1.4, 1.4, "bronce", KitMonumento.BRONCE_OSCURO)
		EdificioHistorico.asta(k, Vector3(m, ALTO + 3.5, -0.2), 6.0)
	)
