class_name ConfigArma
extends Resource
## Un arma del inventario (puños, bate, pistola…). recursos/combate/armas/*.tres.

enum Tipo { PUNOS, CUERPO, DISPARO }

@export var id := "punos"
@export var nombre := "Puños"
@export var tipo: Tipo = Tipo.PUNOS
## Tecla de número (1, 2, 3…) para sacarla.
@export var ranura: int = 1

@export_group("Cuerpo a cuerpo")
## Daño de cada golpe del combo (puños: jab, jab, patada; bate: un solo batazo).
@export var danos: PackedFloat32Array = PackedFloat32Array([8.0, 8.0, 16.0])
## Qué golpes del combo tumban (mismo largo que `danos`).
@export var tumba: Array[bool] = [false, false, true]
@export var alcance: float = 1.35           ## m desde el pecho hasta el blanco
@export var busqueda: float = 3.0           ## m para "apuntar" al más cercano al frente
@export_range(0, 180) var cono: float = 65.0 ## grados a cada lado del frente
@export var duracion: float = 0.38          ## s que dura un golpe
@export var momento_impacto: float = 0.42   ## fracción del golpe en la que pega
@export var ventana_combo: float = 0.45     ## s después de un golpe para encadenar el siguiente
@export var empuje: float = 0.35            ## m que retrocede el golpeado (sin tumbar)
@export var empuje_tumbar: float = 4.5      ## m/s con que sale tumbado
@export var embestida: float = 2.5          ## m/s hacia el blanco al soltar el golpe

@export_group("Disparo")
@export var dano_disparo: float = 34.0
@export var alcance_disparo: float = 80.0
@export var cadencia: float = 0.28          ## s mínimos entre tiros
@export var cargador: int = 12
@export var segundos_recarga: float = 1.3
@export var dispersion: float = 0.6          ## grados sin apuntar (apuntando: la mitad)
@export var retroceso: float = 0.035         ## rad que sube la cámara por tiro
@export var empuje_disparo: float = 3.0      ## m/s con que tumba a un peatón

@export_group("Búsqueda")
## Calor que suma cada golpe/tiro que le da a un peatón (Busqueda.sumar_calor).
@export var calor_por_golpe: float = 0.35
@export var calor_por_noqueo: float = 1.0
## Calor por disparar (aunque no le des a nadie): se oye.
@export var calor_por_tiro: float = 0.0
