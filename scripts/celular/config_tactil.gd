class_name ConfigTactil
extends Resource
## Controles táctiles en pantalla (recursos/celular/config_tactil.tres): joystick
## a la izquierda, arrastrar a la derecha mueve la cámara, botones que cambian a
## pie / en carro. Medidas en fracciones del ALTO de la pantalla (horizontal).
## Lo usa scripts/celular/controles_tactiles.gd.

@export_group("Textos")
@export var texto_titulo := "Toca la pantalla"
@export var texto_girar := "Gira tu teléfono"
@export var texto_girar_2 := "El juego se juega en horizontal"

@export_group("Joystick (izquierda)")
## Fracción del ANCHO, desde la izquierda, donde un dedo nuevo es joystick.
@export_range(0.2, 0.6, 0.01) var zona_joystick: float = 0.42
## El joystick aparece donde cae el dedo (si no, queda fijo en `reposo`).
@export var flotante := true
## Centro del joystick en reposo (fracciones del alto, desde abajo a la izquierda;
## a la derecha del minimapa).
@export var reposo := Vector2(0.50, 0.30)
@export_range(0.05, 0.3, 0.005) var radio_joystick: float = 0.14
## Fracción del radio que no cuenta (dedo quieto = no camina).
@export_range(0.0, 0.5, 0.01) var zona_muerta: float = 0.14
## Más allá de esta fracción del radio cuenta como «a fondo».
@export_range(0.5, 1.0, 0.01) var a_fondo: float = 0.95
## En carro el joystick solo da volante (acelerar y frenar van en botones).
@export var carro_solo_volante := true

@export_group("Cámara (derecha)")
## Radianes que gira la cámara al arrastrar un alto de pantalla.
@export var giro_por_pantalla: float = 3.2
@export var inclina_por_pantalla: float = 1.8
@export var invertir_y := false

@export_group("Botones")
@export var botones_pie: Array[BotonTactil] = []
@export var botones_carro: Array[BotonTactil] = []
## Salen a pie y en carro (mapa, pausa).
@export var botones_siempre: Array[BotonTactil] = []

## Lo que dice el botón «E» cuando el aviso es subir a un carro (tecla F).
@export var texto_subir := "Subir"

@export_group("Botones de contexto")
## Botones chicos (píldoras) que piden otros sistemas según lo que pase: seguir /
## saltar diálogo, abandonar misión, radio, cambiar arma… Cada nodo del grupo
## «botones_tactiles» responde `botones_tactiles() -> Array` de diccionarios
## {texto, tecla: Key | accion: String | llamar: Callable}. Van en una fila arriba
## a la derecha, a la izquierda de ⏸ y Mapa. Medidas en fracciones del alto.
@export var contexto_derecha: float = 0.52   ## del borde derecho a la primera píldora (a la izquierda de «Bajar»)
@export var contexto_y: float = 0.29         ## centro de la fila, desde arriba (renglón de ⏸ y Mapa)
@export var contexto_alto: float = 0.095
@export var contexto_separacion: float = 0.025
@export var contexto_letra: float = 0.034
@export var contexto_color := Color(1, 0.878, 0.541, 1)

@export_group("Aspecto")
@export var color_fondo := Color(0.08, 0.09, 0.12, 0.38)
@export var color_borde := Color(1, 1, 1, 0.55)
@export var color_activo := Color(1.0, 0.78, 0.35, 0.65)
@export var color_texto := Color(1, 1, 1, 0.92)
## Tamaño de letra, fracción del alto.
@export var letra: float = 0.036

@export_group("Minimapa")
## Lado del minimapa al agrandarlo con el botón «Mapa» (fracción del alto).
@export var minimapa_tam_grande: float = 0.62

@export_group("Otros letreros con controles táctiles")
## El letrero de la calle (abajo a la derecha) se recorre a la izquierda de los
## botones: tantas veces el alto de la pantalla.
@export var corrimiento_nombre_calle: float = 0.62
## Los botones Créditos / Opciones (abajo a la izquierda, donde va el joystick)
## suben al centro de arriba.
@export var subir_creditos := true

@export_group("Web")
## Al primer toque pide pantalla completa y bloquea la orientación horizontal.
@export var pantalla_completa := true
