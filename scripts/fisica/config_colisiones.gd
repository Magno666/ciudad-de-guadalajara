class_name ConfigColisiones
extends Resource
## Colisión del mobiliario cercano (scripts/fisica/colisiones_cercanas.gd).
## Recurso del proyecto: recursos/fisica/config_colisiones.tres. Capas: docs/colisiones.md.

## Forma de cada mobiliario (nombre de las MultiMesh Mob_<tipo> de los cuadros),
## en coordenadas del mueble: {"banca": BoxShape3D, "bote": CylinderShape3D, …}.
## Los tipos que no estén aquí no reciben colisión (p. ej. el poste, el semáforo
## y el puesto ya la traen horneada en el cuadro, capa 1; el tinaco va en azoteas).
@export var formas: Dictionary = {}
## Centro de la forma (m) en coordenadas del mueble: {"banca": Vector3(0, 0.45, 0), …}.
@export var centros: Dictionary = {}
## Solo los muebles a menos de esto (m, en planta) del jugador llevan cuerpo.
@export var radio: float = 60.0
## Se vuelve a revisar qué muebles entran o salen al moverse el jugador esto (m).
@export var paso: float = 8.0
## Lado (m) de las celdas en que se reparte el mobiliario de cada cuadro (para
## no recorrer todo el cuadro en cada revisión).
@export var celda: float = 25.0
## Capa de colisión del mobiliario (1..32). El jugador y los carros la llevan en
## su máscara; la cámara (SpringArm, capa 1) y los rayos de paredes de los
## peatones no, para no brincar ni tomar una banca por muro.
@export_range(1, 32) var capa: int = 4

@export_group("Derribables")
## Muebles que un carro TUMBA en vez de chocar (si no, un bote bajito avienta el
## carro al aire). Su cuerpo estático va en `capa_ligera`: el jugador a pie sí
## choca con él, los carros no; al tocarlo un carro, se esconde la instancia y
## sale un cuerpo suelto (RigidBody3D) con la malla de `mallas_derribables`.
@export var derribables: PackedStringArray = ["bote"]
@export_range(1, 32) var capa_ligera: int = 5
## Malla del mueble suelto: {"bote": ArrayMesh}.
@export var mallas_derribables: Dictionary = {}
@export var masa_derribable: float = 8.0          ## kg
## Velocidad con que sale: esta fracción de la del carro, más un brinco (m/s).
@export var empuje_derribable: float = 0.7
@export var brinco_derribable: float = 1.5
## Muebles sueltos al mismo tiempo (el más viejo se quita).
@export var max_sueltos: int = 12
## Un carro más lento que esto (m/s) no tumba nada.
@export var velocidad_tumbar: float = 1.0
