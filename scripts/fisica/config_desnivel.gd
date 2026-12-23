class_name ConfigDesnivel
extends Resource
## Asiento de los monumentos sobre el relieve (scripts/fisica/desnivel_monumento.gd).
## Recurso del proyecto: recursos/fisica/config_desnivel.tres.

## Lado (m) de la rejilla de muestras del terreno bajo cada malla del monumento.
@export var paso_m := 2.0
## Máximo de muestras por lado de la textura de desnivel (mallas muy grandes
## usan un paso mayor).
@export_range(2, 256) var max_muestras := 96
## Desnivel máximo (m) que se corrige, hacia arriba o hacia abajo.
@export var limite_m := 1.6
## Los vértices hasta esta altura local (m) siguen el terreno completo...
@export var alto_lleno_m := 3.0
## ... y desde esta ya no se mueven (en medio, transición suave). Así el piso,
## jardines, rejas, bancas y pedestales siguen al terreno y lo alto (torres,
## cúpulas, columnas) se queda donde estaba.
@export var alto_cero_m := 14.0
## Formas de colisión cuya parte de arriba queda bajo esto (m, local) se mueven
## completas con el terreno (bancas, pedestales, faroles, rampas). Las más altas
## (muros) solo se alargan hacia abajo si el terreno baja.
@export var alto_mueble_m := 3.0
## Monumentos que NO se ajustan (id de mapa/monumentos/monumentos.json): p. ej.
## el estadio, hundido a propósito en su hondonada.
@export var excluidos := PackedStringArray()
