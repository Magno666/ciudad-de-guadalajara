class_name ConfigCarroReal
extends Resource
## Cómo se convierte un modelo de carro descargado (glTF/GLB, ver
## recursos/vehiculos/reales/LEEME.md) al contrato de Carro (docs/vehiculos.md).
## Lo usa scripts/herramientas/hornear_carros_reales.gd; uno por tipo en
## recursos/vehiculos/reales/<tipo>.tres.

@export var tipo: String = "sedan"
## Archivo dentro de la carpeta de fuentes (--fuentes= o ConfigHorneadoReales.dir_fuentes).
@export var archivo: String = ""
@export var masa_kg: float = 1300.0

@export_group("Crédito (va también como meta del modelo)")
@export var nombre_original: String = ""
@export var autor: String = ""
@export var url: String = ""
@export var licencia: String = "CC-BY-4.0"

@export_group("Orientación y tamaño")
## Giro (grados, eje Y) para que el frente del modelo quede hacia -Z.
@export var giro_y: float = 0.0
## Largo real (m): el modelo se escala a esto.
@export var largo_m: float = 4.5

@export_group("Piezas")
## Material del modelo → papel: "pintura" (se recolorea), "textura" (su
## textura al atlas), "color" (su color plano), "vidrio", "cromo", "oscuro",
## "placa" (se tapa con la placa genérica) u "omitir". Sin entrada: "textura"
## si trae textura, si no "color".
@export var materiales: Dictionary = {}
## Partes del nombre de malla/nodo (minúsculas) que no se usan (interior, motor…).
@export var omitir: PackedStringArray = ["interior", "seat", "dashboard", "steering", "doorcard", "engine"]
## Partes del nombre de malla/nodo que son llantas (se separan en 4 por cuadrante).
@export var ruedas: PackedStringArray = ["wheel"]
## Color de pintura del modelo (Carro lo cambia si config.pintura_aleatoria).
@export var pintura: Color = Color(0.8, 0.8, 0.8)

@export_group("Rótulos (taxi, patrulla)")
## Franja de otro color en la pintura (patrulla), por altura (m) en el modelo
## horneado: de franja_y.x a franja_y.y. Sin franja si y <= x.
@export var franja_y: Vector2 = Vector2.ZERO
@export var franja_color: Color = Color(0.08, 0.2, 0.55)
## Calcas: [{"imagen": "res://…png", "lado": "izq"|"der"|"atras"|"frente"|"techo",
## "centro": Vector2 (z, y) o (x, z) en techo, "tam": Vector2 (m)}]: un cuadro
## pegado a la carrocería con la imagen (su alfa deja ver la pintura de abajo).
@export var calcas: Array[Dictionary] = []
## Piezas extra (letrero de taxi, torreta): [{"centro": Vector3, "tam": Vector3,
## "color": Color, "imagen": "res://…png" (opcional, en los lados ±Z)}].
@export var cajas: Array[Dictionary] = []
