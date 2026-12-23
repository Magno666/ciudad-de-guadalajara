class_name ConfigModoDios
extends Resource
## Parámetros del MODO DIOS (solo versión privada): recursos/modo_dios/config_modo_dios.tres.
## Ver scripts/modo_dios/modo_dios.gd y docs/dlc.md.

@export_group("Teclas")
## Abre el panel del modo dios (también hay botón en Opciones).
@export var tecla_menu: Key = KEY_F9
## Hora +1 y clima siguiente: las de recursos/cielo/config_cielo.tres
## (tecla_hora / tecla_clima, F7/F8); solo con el modo dios prendido.

@export_group("Poderes")
@export var dinero := 100000
## Multiplicador del daño al jugador con el modo dios prendido (0 = invencible).
@export var resistencia := 0.0
## Cada cuánto (s) se borra la búsqueda de la policía y se repone la vida.
@export var cada := 0.25

@export_group("Teletransporte")
## Lugares (coordenadas reales del mapa, metros: x = este, z = sur). Se cae en
## la banqueta más cercana al punto.
@export var lugares_nombres: PackedStringArray = PackedStringArray()
@export var lugares_xz: PackedVector2Array = PackedVector2Array()
## Radio (m) para buscar banqueta alrededor del punto.
@export var radio_banqueta := 160.0
## Espera máxima (s) a que cargue la ciudad en el destino.
@export var espera_carga := 20.0

@export_group("Pedir carro")
## Metros por delante del jugador (además del largo del carro).
@export var distancia_carro := 2.5

@export_group("Textos")
@export var titulo := "MODO DIOS"
@export var texto_hud := "MODO DIOS"
@export var texto_boton := "Modo dios"
@export var texto_clic := "%s · clic en el minimapa (Esc cancela)"
## En el cel no hay Esc: tocar fuera del minimapa cancela.
@export var texto_clic_tactil := "%s · toca el minimapa (fuera de él cancela)"
@export var color_hud := Color(1, 0.84, 0.2)
@export var letra_hud := 0.032
