extends RefCounted
## Santuario de Nuestra Señora de Guadalupe (Paseo Alcalde, s. XVIII), el de la
## verbena de diciembre. Huella OSM way 1379363436 (~30 × 47 m, nave norte–sur)
## dentro del atrio way 147727963. En el modelo la fachada va en -z; en
## monumentos.json rot = 180 la pone al sur, hacia el Jardín del Santuario.
## Fachada de tres calles con portada de columnas, torre a un lado, cúpula de
## azulejo sobre el crucero y atrio cercado por pilastras de cantera con rejas.
## Proporciones aproximadas.

const C := Color(0.86, 0.74, 0.58)


func construir(k: KitMonumento) -> void:
	TemploColonial.nave(k, 16.0, 45.0, 15.0, C, 7.0)
	k.caja(Vector3(0, 6.5, 8.0), Vector3(28.0, 16.0, 11.0), "sillar", C, 3.0, false, "liso")
	k.col_caja(Vector3(0, 7.5, 8.0), Vector3(28.0, 15.0, 11.0))
	TemploColonial.cupula(k, Vector3(0, 16.0, 8.0), 5.6, 4.0, "cupula", C)
	k.caja(Vector3(0, 9.5, -22.3), Vector3(17.0, 19.0, 1.4), "sillar", C, 3.0)
	TemploColonial.portada(k, Vector3(0, 0, -23.0), 0.0, 10.0, 15.5, C, false)
	TemploColonial.remate_fachada(k, Vector3(0, 19.0, -22.3), 12.0, 4.0, 1.4, C)
	TemploColonial.torre(k, Vector3(11.0, 0, -19.5), 6.0, 19.0, 2, C, "cupulin", "azulejo_amarillo")
	# (rot 180: la torre queda al poniente)
	TemploColonial.cruz(k, Vector3(0, 23.0, -22.3), 1.8)
	# atrio: pretil con pilastras al frente (z = -33.5) y a los lados, rejas entre pilastras
	var x0 := -26.0
	var x1 := 36.0
	var zf := -33.5
	var tramos := [[Vector3(x0, 0, zf), Vector3(-4.0, 0, zf)], [Vector3(4.0, 0, zf), Vector3(x1, 0, zf)],
		[Vector3(x0, 0, zf), Vector3(x0, 0, -22.0)], [Vector3(x1, 0, zf), Vector3(x1, 0, -22.0)]]
	for t in tramos:
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var cen := (a + b) * 0.5
		var largo := a.distance_to(b)
		var giro := 0.0 if absf(a.z - b.z) < 0.1 else 90.0
		k.con(KitMonumento.giro_y(giro, cen), func() -> void:
			k.caja(Vector3(0, 0.3, 0), Vector3(largo, 0.9, 0.6), "sillar", C, 2.0)
			if not k.lejos:
				var n := int(largo / 3.0)
				for i in n + 1:
					var x := -largo * 0.5 + largo * i / maxf(1, n)
					k.caja(Vector3(x, 1.2, 0), Vector3(0.6, 2.4, 0.6), "sillar", C.lightened(0.05), 1.0)
				TemploColonial.reja(k, Vector3(-largo * 0.5, 0, 0), Vector3(largo * 0.5, 0, 0), 0.75, 1.6, 0.4)
		)
		k.col_caja(cen + Vector3(0, 1.2, 0), Vector3(largo, 2.4, 0.6), giro)
