class_name ListaModos
extends Resource
## Todos los modos de juego (recursos/modos/modos.tres) y cuál es el de arranque.

@export var modos: Array[ConfigModo] = []
@export var por_defecto: String = "historias_tapatias"
@export var archivo: String = "user://modo.cfg"

@export_group("Versión pública")
## Feature de exportación de la versión pública (preset "Web publico"): ahí
## los modos `privado` salen bloqueados y no se pueden elegir.
@export var feature_publico: String = "publico"
## Modo de arranque cuando el de siempre está bloqueado.
@export var por_defecto_publico: String = "historias_tapatias"
## Leyenda de un modo privado bloqueado (va junto a un candado dibujado).
@export var leyenda_privado: String = "Capítulo privado"

@export_group("Web")
## Parámetro de la URL para elegir el DLC sin pasar por el menú (?dlc=historias).
@export var parametro_url: String = "dlc"
