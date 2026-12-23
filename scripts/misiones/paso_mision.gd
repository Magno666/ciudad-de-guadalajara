class_name PasoMision
extends Resource
## Un paso de una misión (ver docs/misiones.md). Qué campos usa depende de `tipo`:
##   ir_a              lugar, radio[, en_carro]
##   llegar_en_carro   lugar, radio (hay que llegar manejando)
##   hablar            dialogo ("Quién: texto" por línea)
##   esperar_en_lugar  lugar, radio, segundos (+ criticos_*: NPCs que te reinician el conteo)
##   recoger           lugar, radio, nombre_objeto
##   escapar           estrellas (Busqueda.forzar_estrellas); termina al quedar sin estrellas
##   carrera           ruta (RutaCarrera de recursos/carreras/), largo_carrera_m, lugar_maximo
## Todos: objetivo (texto arriba a la izquierda) y condiciones de fallo
## limite_s (tiempo) y radio_alejarse (lejos de `lugar`). Coordenadas REALES
## (metros, origen = Catedral; x = oriente, z = sur), como Ciudad.a_real().

@export_enum("ir_a", "llegar_en_carro", "hablar", "esperar_en_lugar", "recoger", "escapar", "carrera") var tipo := "ir_a"
@export_multiline var objetivo := ""            ## texto arriba a la izquierda
@export var nombre_lugar := ""                   ## para el letrero del marcador (opcional)
@export var lugar := Vector3.ZERO                ## real
@export var radio := 12.0                        ## m para "llegaste"
@export var en_carro := false                    ## ir_a: solo cuenta si vas manejando
@export var mostrar_marcador := true             ## columna/aro en `lugar`

## Dinero que te dan (o quitan) al empezar el paso (p. ej. para el pasaje del tren).
@export var dinero_al_entrar := 0

@export_group("Hablar")
## Una línea por entrada: "Quién: texto". {frase} = una frase al azar de Vecino.
@export var dialogo := PackedStringArray()

@export_group("Esperar en el lugar")
@export var segundos := 0.0
@export var criticos_max := 0                      ## cuántos a la vez (0 = ninguno)
@export var criticos_cada_s := 4.0                 ## cada cuánto aparece uno nuevo
@export var criticos_velocidad := 3.2              ## m/s
@export var criticos_radio_aparicion := 28.0       ## m del jugador
@export var criticos_radio_tocar := 1.3            ## más cerca que esto: te interrumpe (conteo a 0)
@export var criticos_radio_rebatir := 4.5          ## a esta distancia los corres con la tecla de acción
## Si trae nombres de ConfigMisiones.rivales (recursos/personajes/rivales.tres),
## los que llegan son esos rivales con su nombre y una de sus frases.
@export var criticos_rivales := PackedStringArray()

@export_group("Recoger")
@export var nombre_objeto := ""

@export_group("Escapar")
@export var estrellas := 2

@export_group("Carrera")
@export var ruta: RutaCarrera                    ## se reusa una ruta de las carreras
@export var nombre_carrera := ""
@export var largo_carrera_m := 0.0               ## 0 = la ruta completa; si no, se recorta ahí (meta)
@export var lugar_maximo := 1                    ## 1 = hay que ganar
@export var premio_carrera_dinero := 0           ## lo que da la carrera en sí (aparte del premio de la misión)
@export var premio_carrera_seguidores := 0
@export var rivales_carrera := -1                ## cuántos rivales (-1 = los de ConfigCarreras; 0 = contra reloj)
@export var nombres_rivales := PackedStringArray()  ## nombre sobre cada carro rival (si trae y rivales_carrera = -1, uno por nombre)

@export_group("Fallo")
@export var limite_s := 0.0                      ## 0 = sin límite de tiempo
@export var radio_alejarse := 0.0                ## 0 = no falla por alejarse de `lugar`
@export var motivo_alejarse := "Te alejaste demasiado"
@export var motivo_tiempo := "Se acabó el tiempo"
