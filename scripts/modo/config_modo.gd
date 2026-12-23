class_name ConfigModo
extends Resource
## Un modo de juego (recursos/modos/*.tres). Cada mecánica pregunta
## `Modo.tiene("economia")` (o su módulo) y solo se prende si el modo actual lo
## trae en `modulos`. Así un modo nuevo (pandillas, zombies…) no se mezcla con
## el mundo de siempre: prende solo lo suyo.

@export var id: String = ""
@export var nombre: String = ""
## Si es false sale en Opciones deshabilitado, con `leyenda` ("Próximamente").
@export var disponible: bool = false
@export var leyenda: String = "Próximamente"
@export_multiline var descripcion: String = ""
## Módulos que prende este modo: "economia", "busqueda", "carreras",
## "misiones", "streaming", "transito", "peatones"…
@export var modulos: PackedStringArray = PackedStringArray()

@export_group("Menú para comenzar (DLC)")
## ¿Sale como tarjeta en el menú para comenzar? (los "Próximamente" no).
@export var en_menu: bool = false
## Renglón chico arriba del nombre en la tarjeta ("DLC · Capítulo").
@export var etiqueta_menu: String = ""
@export var color_menu: Color = Color(0.95, 0.75, 0.4)
## Alias corto para la URL de la web (?dlc=historias) y para `--dlc=` en pruebas.
@export var alias: String = ""
## Trae personas reales (contenido privado): con la feature de exportación
## "publico" sale bloqueado (candado) y sus recursos no van en el .pck.
@export var privado: bool = false

@export_group("Contenido del modo")
## Lo propio del modo (ContenidoModo: ropa del jugador, NPC, escenas extra,
## peatones, misiones, radio, marcador…) va en OTRO .tres y por RUTA: la versión
## pública (feature "publico") no trae en el .pck el contenido de los modos
## privados y este .tres (y modos.tres) cargan igual.
@export_file("*.tres") var contenido: String = ""

var _contenido: ContenidoModo


## El contenido del modo (null si no hay o no viene en el .pck).
func cargar_contenido() -> ContenidoModo:
	if _contenido == null and contenido != "" and ResourceLoader.exists(contenido):
		_contenido = load(contenido) as ContenidoModo
	return _contenido
