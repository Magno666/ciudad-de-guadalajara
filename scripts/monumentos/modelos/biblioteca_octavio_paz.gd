extends RefCounted
## Biblioteca Iberoamericana Octavio Paz (UdeG, desde 1991): antiguo templo
## del Colegio de Santo Tomás de Aquino de los jesuitas (1591), luego sede del
## Congreso del Estado (después de 1827, cuando se le puso fachada neoclásica y
## se le QUITARON las torres) y de Telégrafos (Wikipedia). Colón y Pedro
## Moreno, frente a la Plaza Universidad. Huella OSM way 480916488 (~50 × 26 m).
## Convención de TemploColonial: nave a lo largo de z, fachada en -z; rot =
## -88.2 pone la fachada al ORIENTE, hacia la plaza y la calle Colón.
## Nave de cantera con contrafuertes y bóveda, fachada neoclásica sin torres
## (frontón, pilastras pareadas, puerta y ventana del coro) y la cúpula de la
## capilla de Loreto (restaurada en 2020) al costado. Anexos bajos en el resto de
## la huella. Posición de la cúpula y medidas: aproximadas.

const C := Color(0.8, 0.72, 0.6)
const ANCHO := 15.0
const LARGO := 47.0
const ALTO := 15.0


func construir(k: KitMonumento) -> void:
	# anexos (resto de la huella, más bajos)
	EdificioHistorico.masa(k, k.huella(), 8.5, "cantera_rosa", C.darkened(0.05), 0.35)
	k.con(Transform3D(Basis.IDENTITY, Vector3(0, 0, -1.6)), func() -> void:
		TemploColonial.nave(k, ANCHO, LARGO, ALTO, C, 6.5)
	)
	var zf := -24.6   # plano de la fachada (su cara sale 1 m, al paño de la huella)
	# fachada neoclásica: muro alto con frontón, sin torres
	k.caja(Vector3(0, ALTO * 0.5 + 0.5, zf - 0.5), Vector3(ANCHO + 2.0, ALTO + 1.0, 1.0), "cantera_rosa", C, 3.0)
	k.col_caja(Vector3(0, ALTO * 0.5, zf - 0.5), Vector3(ANCHO + 2.0, ALTO, 1.0))
	k.caja(Vector3(0, ALTO + 1.2, zf - 0.6), Vector3(ANCHO + 2.6, 0.8, 1.6), "liso", C.lightened(0.07), 2.0)
	k.fronton(Vector3(0, ALTO + 1.6, zf - 0.6), 180.0, ANCHO + 2.4, 4.2, 1.2, "cantera_rosa", C.lightened(0.04))
	TemploColonial.cruz(k, Vector3(0, ALTO + 5.8, zf - 0.6), 1.6)
	# cúpula de la capilla de Loreto (costado norte = -x local, hacia el fondo)
	TemploColonial.cupula(k, Vector3(-10.5, 8.5, 12.0), 2.7, 2.4, "azulejo_aa", C)
	if k.lejos:
		k.vano(Vector3(0, 3.0, zf - 1.05), Vector3.FORWARD, 3.2, 6.0, "puerta", C)
		return
	# pilastras pareadas en dos cuerpos, entablamento y puerta
	for s: float in [-1.0, 1.0]:
		for dx: float in [ANCHO * 0.5 - 0.2, ANCHO * 0.5 - 1.4, 3.2, 2.0]:
			k.caja(Vector3(dx * s, ALTO * 0.5 + 0.4, zf - 1.15), Vector3(0.7, ALTO - 0.4, 0.3), "liso", C.lightened(0.08), 1.0)
	k.caja(Vector3(0, 8.0, zf - 1.2), Vector3(ANCHO + 2.0, 0.5, 0.5), "liso", C.lightened(0.08), 1.5)
	k.vano(Vector3(0, 3.4, zf - 1.06), Vector3.FORWARD, 3.4, 6.4, "puerta", C)
	k.caja(Vector3(0, 7.0, zf - 1.2), Vector3(4.6, 0.3, 0.5), "liso", C.lightened(0.08), 1.0)
	k.vano(Vector3(0, 11.0, zf - 1.06), Vector3.FORWARD, 2.6, 3.6, "ventana_arco", C)
	for s: float in [-1.0, 1.0]:
		k.vano(Vector3(5.2 * s, 4.0, zf - 1.06), Vector3.FORWARD, 1.6, 3.0, "vidrio", C)
		k.vano(Vector3(5.2 * s, 11.0, zf - 1.06), Vector3.FORWARD, 1.4, 2.6, "ventana_arco", C)
	k.texto(Vector3(0, 7.55, zf - 1.48), Vector3.FORWARD, "BIBLIOTECA IBEROAMERICANA OCTAVIO PAZ", 0.42, Color(0.3, 0.24, 0.18))
	# atrio de cantera al pie de la fachada (se camina)
	k.caja(Vector3(0, 0.05, zf - 4.0), Vector3(ANCHO + 2.0, 0.2, 6.0), "cantera_gris_piso", C, 3.0)
