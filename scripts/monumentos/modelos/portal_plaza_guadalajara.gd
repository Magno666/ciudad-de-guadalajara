extends RefCounted
## Portales del lado poniente de la Plaza Guadalajara (frente a la fachada de la
## Catedral). Fotos públicas (Wikimedia Commons, Category:Plaza_Guadalajara):
## «Cathedral of Guadalajara, Mexico - Gente En Movimiento» está tomada DESDE
## el portal: arcos de medio punto sobre columnas de cantera; en las tomas con
## dron (2023) se ve la arcada iluminada a todo lo largo del lado poniente.
## En el mapa eran casas genéricas de huellas ML sin portal.
## Aproximado: huella (franja de ~24 m de fondo), número de arcos, altos (dos
## pisos sobre el portal), color.

const C := Color(0.74, 0.67, 0.58)
const AP := 5.2
const ALTO := 13.6

## Ancla (-144, -10) real, rot 0. Borde 0 = fachada oriente, a la plaza.
const HUELLA := [Vector2(10.6, -37.0), Vector2(12.8, 36.0), Vector2(-12.0, 36.0), Vector2(-13.5, -37.0)]


func construir(k: KitMonumento) -> void:
	var niveles := [{"y": AP + 2.2, "h": 2.5, "w": 1.3, "cas": "puerta", "balcon": true},
		{"y": AP + 6.3, "h": 2.3, "w": 1.2, "cas": "ventana_arco"}]
	Portal.edificio(k, PackedVector2Array(HUELLA), [0], {"alto": ALTO, "alto_portal": AP, "prof": 4.0, "paso": 4.0,
		"pilar": 0.75, "columnas": true, "col": C, "col_arcada": C.darkened(0.25), "cas": "sillar", "niveles": niveles,
		"paso_vanos": 4.0, "impostas": [AP + 4.2]})
