extends RefCounted
## Palacio de Justicia de Jalisco (Supremo Tribunal; Av. Hidalgo 190, esquina
## con Belén, frente al costado norte del Teatro Degollado). Antiguo convento de
## Santa María de Gracia (1588); el edificio actual es de 1885–1890 y lo
## remodeló Ignacio Díaz Morales en 1952 (Wikipedia). Cantera gris, dos
## plantas, planta rectangular con patio cuadrado de arcadas. Huella OSM
## relation 11670551 (~52 × 66 m, rot = 1.8): fachada principal al sur (+z
## local, Hidalgo) y fachada poniente a la calle Belén. Portada central de
## columnas con frontón; balcones con frontoncitos arriba, ventanas enrejadas
## abajo. Vanos y alturas: aproximados.

const C := Color(0.74, 0.73, 0.7)
const ALTO := 13.5
const ESTILO := {
	"paso": 4.4, "margen": 2.0, "col": Color(0.78, 0.77, 0.74), "zocalo": 1.2,
	"impostas": [6.8], "pilastras": [0.0, ALTO - 0.4],
	"niveles": [{"y": 3.4, "h": 3.0, "w": 1.7, "cas": "vidrio"},
		{"y": 9.8, "h": 3.2, "w": 1.6, "cas": "vidrio", "balcon": true, "fronton": true}]}


func construir(k: KitMonumento) -> void:
	var pol := k.huella()
	EdificioHistorico.masa(k, pol, ALTO, "cantera_gris", C)
	var frente := EdificioHistorico.borde_hacia(pol, Vector3.BACK)
	var poniente := EdificioHistorico.borde_hacia(pol, Vector3.LEFT)
	for e in EdificioHistorico.bordes(pol):
		if e == frente:
			continue
		var est := ESTILO.duplicate(true)
		if e != poniente:
			est["niveles"][1]["balcon"] = false
			est["pilastras"] = []
		EdificioHistorico.fachada(k, e, est)
	var largo: float = frente["largo"]
	var m := largo * 0.5
	var est := ESTILO.duplicate(true)
	est["saltar"] = [[m - 5.5, m + 5.5]]
	EdificioHistorico.fachada(k, frente, est)
	k.con(frente["xf"], func() -> void:
		# portada de dos cuerpos: columnas abajo, balcón central y frontón arriba
		EdificioHistorico.portada(k, m, 10.0, 6.8, C.lightened(0.04), true, 3.2, 5.2, false)
		k.caja(Vector3(m, 10.2, 0.3), Vector3(9.0, 6.8, 0.6), "cantera_gris", C, 3.0)
		for s: float in [-1.0, 1.0]:
			for dx: float in [3.6, 2.4]:
				k.caja(Vector3(m + dx * s, 10.2, 0.75), Vector3(0.6, 6.4, 0.3), "liso", C.lightened(0.08), 1.0)
		EdificioHistorico.vano(k, Vector3(m, 9.9, 0.6), 2.2, 3.6, "vidrio", C, true, true, false)
		k.fronton(Vector3(m, ALTO + 0.1, 0.4), 0.0, 10.0, 2.4, 1.0, "liso", C.lightened(0.06))
		EdificioHistorico.balaustrada(k, 0.5, m - 5.2, ALTO, C.lightened(0.06))
		EdificioHistorico.balaustrada(k, m + 5.2, largo - 0.5, ALTO, C.lightened(0.06))
		EdificioHistorico.asta(k, Vector3(m, ALTO + 2.5, -0.4), 6.0)
	)
