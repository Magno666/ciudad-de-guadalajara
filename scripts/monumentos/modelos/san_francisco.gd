extends RefCounted
## Templo de San Francisco de Asís (Centro, s. XVII; uno de "los dos templos"
## junto al de Aránzazu). Huella OSM way 160308858 (~28 × 61 m). Fachada al
## norte, hacia el Jardín de San Francisco: portada barroca de dos cuerpos con
## columnas salomónicas, una torre campanario (esquina norponiente) y cúpula de
## azulejo sobre el crucero. Cantera rosada. Proporciones aproximadas.

const C := KitMonumento.CANTERA_ROSA


func construir(k: KitMonumento) -> void:
	TemploColonial.nave(k, 15.0, 58.0, 16.0, C, 7.5)
	# crucero
	k.caja(Vector3(0, 7.0, 13.0), Vector3(26.0, 17.0, 11.0), "sillar", C, 3.0, false, "liso")
	k.col_caja(Vector3(0, 8.0, 13.0), Vector3(26.0, 16.0, 11.0))
	TemploColonial.cupula(k, Vector3(0, 17.0, 13.0), 5.2, 4.5, "cupula", C)
	# capillas bajas al oriente
	k.caja(Vector3(10.8, 4.0, -8.0), Vector3(6.4, 8.0, 24.0), "liso", C.lightened(0.04), 3.0)
	k.col_caja(Vector3(10.8, 4.0, -8.0), Vector3(6.4, 8.0, 24.0))
	# fachada: muro un poco más alto con frontón mixtilíneo y la portada
	k.caja(Vector3(0, 9.5, -28.6), Vector3(15.8, 19.0, 1.4), "sillar", C, 3.0)
	TemploColonial.portada(k, Vector3(0, 0, -29.3), 0.0, 9.5, 15.0, C, true)
	# torre en la esquina norponiente
	TemploColonial.torre(k, Vector3(-10.5, 0, -26.5), 6.5, 21.0, 2, C, "cupulin", "azulejo_amarillo")
	TemploColonial.remate_fachada(k, Vector3(0, 19.0, -28.6), 12.0, 4.5, 1.4, C)
	TemploColonial.cruz(k, Vector3(0, 23.5, -28.6), 2.0)
	if k.lejos:
		return
	# atrio: escalones y pretil bajo
	k.escalones(Vector3(0, 0, -30.0), 180.0, 9.0, 0.35, 0.15, 2, "piso", C.lightened(0.08))
