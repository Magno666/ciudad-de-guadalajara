extends RefCounted
## Biblioteca Pública del Estado de Jalisco «Juan José Arreola» (UdeG; Centro
## Cultural Universitario, Periférico Norte 1695, Los Belenes, Zapopan; arq.
## Mauricio de Font-Réaulx; abrió en 2012; ~1.2 millones de volúmenes;
## Wikipedia). Huella OSM way 184018437 (~127 × 48 m, rot = -7.5); la entrada
## (OSM node 14345117940) da al norte (-z local). Su forma exterior no está
## descrita en las fuentes: volumen moderno de cuatro niveles de concreto y
## vidrio con celosía vertical, alero sobre la entrada, explanada y el letrero.
## Todo lo exterior es aproximado.

const C := Color(0.82, 0.8, 0.76)
const ALTO := 20.0


func construir(k: KitMonumento) -> void:
	var pol := k.huella()
	EdificioHistorico.masa(k, pol, ALTO, "concreto_aparente", C, 0.8, Color(0.55, 0.56, 0.55))
	for e in EdificioHistorico.bordes(pol):
		var largo: float = e["largo"]
		if largo < 8.0:
			continue
		k.con(e["xf"], func() -> void:
			# bandas de vidrio por nivel y celosía vertical
			for y: float in [2.6, 7.4, 12.2, 17.0]:
				k.caja(Vector3(largo * 0.5, y, 0.05), Vector3(largo - 1.0, 3.4, 0.1), "vidrio", Color(1, 1, 1), 2.5)
			if not k.lejos:
				var n := int(largo / 1.6)
				for i in n + 1:
					k.caja(Vector3(0.5 + (largo - 1.0) * i / n, ALTO * 0.5 + 0.5, 0.45), Vector3(0.18, ALTO - 1.0, 0.8),
						"concreto", C.lightened(0.08), 2.0)
		)
	var frente := EdificioHistorico.borde_hacia(pol, Vector3.FORWARD, 30.0)
	if frente.is_empty():
		return
	var largo_f: float = frente["largo"]
	k.con(frente["xf"], func() -> void:
		var m := largo_f * 0.5
		k.caja(Vector3(m, 6.2, 4.0), Vector3(28.0, 0.6, 8.0), "concreto", C.lightened(0.05), 2.0)
		k.caja(Vector3(m, 3.0, 0.15), Vector3(14.0, 6.0, 0.2), "vidrio", Color(1, 1, 1), 2.0)
		k.caja(Vector3(m, ALTO + 1.6, -0.3), Vector3(largo_f * 0.8, 2.4, 0.4), "liso", Color(0.95, 0.95, 0.93), 2.0)
		k.texto(Vector3(m, ALTO + 2.0, -0.08), Vector3.BACK, "BIBLIOTECA PÚBLICA DEL ESTADO DE JALISCO", 0.9, Color(0.15, 0.2, 0.3))
		k.texto(Vector3(m, ALTO + 0.9, -0.08), Vector3.BACK, "JUAN JOSÉ ARREOLA", 0.7, Color(0.15, 0.2, 0.3))
		k.caja(Vector3(m, 0.05, 14.0), Vector3(largo_f, 0.2, 20.0), "cantera_gris_piso", Color(1, 1, 1), 4.0)
		for s: float in [-1.0, 1.0]:
			k.col_cilindro(Vector3(m + s * 13.0, 0, 7.5), 0.4, 6.2)
			k.cilindro(Vector3(m + s * 13.0, 0, 7.5), 0.4, 0.4, 0.0, 6.0, 8, "concreto", C, 2.0, false)
	)
