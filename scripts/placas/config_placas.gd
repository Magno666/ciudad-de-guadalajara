class_name ConfigPlacas
extends Resource
## Parámetros del sistema de placas (scripts/placas/placas.gd).
## Instancia: recursos/placas/config_placas.tres.

@export_group("Datos")
## Textos y ubicaciones de las placas (con sus fuentes).
@export_file("*.json") var ruta_datos := "res://recursos/placas/placas.json"

@export_group("Cuándo sale el aviso")
## Distancia máxima (horizontal, m) del jugador a la placa.
@export var alcance_m := 3.6
## Diferencia de altura máxima (m) entre los pies del jugador y la placa.
@export var alto_max_m := 2.6
## Mínimo de cos(ángulo) entre la vista de la cámara y la dirección a la placa
## (0.55 ≈ 57°: la placa tiene que estar más o menos enfrente en la pantalla).
@export var vista_min := 0.55
## Mínimo de cos(ángulo) del lado de enfrente (0 = cualquier lado de enfrente).
@export var frente_min := -0.15
## Se cierra solo si el jugador se aleja más de esto (m).
@export var cerrar_lejos_m := 5.5
@export var cada_s := 0.2

@export_group("Aviso y tecla")
@export var tecla: Key = KEY_E           ## igual que las demás "E" (el botón táctil la manda)
@export var boton_control: int = 2       ## JOY_BUTTON_X
@export var texto_aviso := "Leer placa"
@export var texto_cerrar := "Cerrar placa"
@export var prioridad_aviso := 1         ## encima de las bancas (0), debajo de tiendas y misiones (2)
@export var prioridad_cerrar := 6        ## mientras se lee, la E es para cerrar
@export var icono := "placa"             ## recursos/ui/iconos/placa.png si algún día existe

@export_group("Placas físicas (estelas y placas de muro)")
## Las estelas/placas de muro se dibujan hasta esta distancia de la cámara.
@export var visible_hasta_m := 160.0
@export var alto_estela := 1.15
@export var ancho_placa := 0.62
@export var alto_placa := 0.42

@export_group("Panel")
@export var color_fondo := Color(0.16, 0.13, 0.09, 0.94)
@export var color_borde := Color(0.74, 0.6, 0.33)
@export var color_titulo := Color(0.96, 0.86, 0.6)
@export var color_texto := Color(0.93, 0.9, 0.84)
## Ancho del panel como fracción de la pantalla (y tope en pixeles).
@export var ancho_frac := 0.62
@export var ancho_max_px := 760
