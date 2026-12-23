class_name Mision
extends Resource
## Una misión: marcador de inicio (amarillo) en un lugar público real, pasos en
## orden y premios por Progreso. Ver docs/misiones.md y recursos/misiones/.

@export var id := ""                             ## clave en user://misiones.cfg
@export var titulo := "Misión"
@export var quien_la_da := ""                    ## se muestra junto al marcador
@export var inicio := Vector3.ZERO               ## real (lugar público)
@export var fama_minima := 0               ## Progreso.valor("fama") necesaria
@export var repetible := false                   ## si ya está hecha, ¿vuelve a salir el marcador?
@export var falla_si_te_agarran := true          ## Busqueda.atrapado → fallida
@export var pasos: Array[PasoMision] = []

@export_group("Premios")
@export var premio_fama := 0
@export var premio_seguidores := 0
@export var premio_dinero := 0
@export var frase_cumplida := ""                 ## debajo de "MISIÓN CUMPLIDA"
