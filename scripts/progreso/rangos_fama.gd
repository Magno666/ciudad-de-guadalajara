class_name RangosFama
extends Resource
## Escala de rangos por Fama (recursos/progreso/rangos_fama.tres).
## La usa el marcador de Progreso (rango_fama_ui.gd) y quien quiera
## pedir requisitos por rango.

@export var minimos := PackedInt32Array([0, 10, 30, 60, 100, 160, 250, 400])   ## en orden creciente
@export var nombres := PackedStringArray(["Mortal"])

@export_group("Pantalla")
@export var color_nombre := Color(1.0, 0.82, 0.3)
@export var color_barra := Color(1.0, 0.78, 0.15, 0.95)
@export var color_fondo_barra := Color(0.1, 0.1, 0.1, 0.6)
@export var ancho_barra := 11.0                   ## × tamaño de letra
@export var alto_barra := 0.35                    ## × tamaño de letra
@export var tamano_aviso := 0.07                  ## fracción del alto de la pantalla
@export var altura_aviso := 0.56                  ## fracción del alto donde va el aviso de ascenso
@export var segundos_aviso := 4.5
@export var texto_aviso := "¡SUBISTE DE RANGO!"


func indice(valor: int) -> int:
	var i := 0
	for k in minimos.size():
		if valor >= minimos[k]:
			i = k
	return i


func nombre(i: int) -> String:
	return nombres[clampi(i, 0, nombres.size() - 1)] if not nombres.is_empty() else ""


func nombre_de(valor: int) -> String:
	return nombre(indice(valor))


## Mínimo del rango siguiente (-1 si ya es el último).
func siguiente(i: int) -> int:
	return minimos[i + 1] if i + 1 < minimos.size() else -1
