class_name ConfigPropsCercanos
extends Resource
## Mobiliario realista cerca de la cámara (scripts/props/props_cercanos.gd).
## Recurso del proyecto: recursos/props/reales/config_props_cercanos.tres.

## Modelo realista de cerca de cada mobiliario (el nombre es el de los nodos
## Mob_<nombre> de los cuadros): {"poste": ArrayMesh, …}.
@export var mallas: Dictionary = {}
## Versión lejana que reemplaza a la low-poly en las MultiMesh de los cuadros
## (mismo atlas; se aplasta dentro del radio). Sin entrada: se queda la
## low-poly del cuadro y tampoco se pone la de cerca (no se enciman).
@export var mallas_lejos: Dictionary = {}
## Hasta esta distancia (m) de la cámara se ve el modelo realista; más lejos, el
## low-poly del cuadro.
@export var radio: float = 60.0
## Se vuelve a armar la lista de cercanos al moverse la cámara esto (m). La lista
## lleva los que están a radio + 1.5 × paso.
@export var paso: float = 6.0
## Materiales a los que se les pone `centro` (la cámara) y `radio` cada cuadro.
@export var materiales: Array[ShaderMaterial] = []
## Mobiliario que proyecta sombra en su versión realista.
@export var con_sombra: PackedStringArray = ["poste", "semaforo", "arbol", "puesto", "tinaco"]
