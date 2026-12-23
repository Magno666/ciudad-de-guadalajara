class_name ConfigEnemigo
extends Resource
## Parámetros de un EnemigoNPC (pandillero, zombie…). recursos/combate/*.tres.

@export var nombre := "Malandrín de prueba"
@export var vida: float = 60.0
@export var velocidad: float = 3.4           ## m/s persiguiendo
@export var giro: float = 10.0               ## qué tan rápido voltea
@export var vista: float = 35.0              ## m: más lejos no te persigue

@export_group("Cuerpo a cuerpo")
@export var alcance: float = 1.15
@export var dano: float = 9.0
@export var cadencia: float = 1.0            ## s entre golpes
@export var duracion_golpe: float = 0.42
@export var momento_impacto: float = 0.42

@export_group("Disparo")
@export var dispara := false
@export var alcance_disparo: float = 22.0
@export var distancia_preferida: float = 9.0 ## se acerca hasta aquí y dispara
@export var dano_disparo: float = 8.0
@export var cadencia_disparo: float = 0.9
@export_range(0, 1) var punteria: float = 0.45  ## probabilidad de pegar cada tiro

@export_group("Golpes recibidos")
@export var empuje: float = 3.5              ## m/s al recibir un golpe
@export var segundos_aturdido: float = 0.35
@export var segundos_tumbado: float = 1.6
@export var segundos_cadaver: float = 6.0    ## tirado antes de desaparecer

@export_group("Ropa")
## Ropa completa del cuerpo esquelético (recursos/personajes/ropa_*.tres). Si
## está, manda sobre los colores sueltos de abajo.
@export var ropa: RopaPersonaje
@export var camiseta := Color("6b2e8f")
@export var short := Color("1d1d22")
@export var tenis := Color("efefef")
@export var detalle := Color("f2c230")
@export var ocre := Color("d9b25a")
