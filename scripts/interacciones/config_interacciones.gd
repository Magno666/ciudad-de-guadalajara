class_name ConfigInteracciones
extends Resource
## Parámetros de las interacciones a pie con el mobiliario (sentarse en bancas)
## y de la capa de colisión peatonal (escalinatas y rampas de los monumentos).
## Recurso del juego: recursos/interacciones/config_interacciones.tres.

@export_group("Aviso y tecla")
@export var tecla: Key = KEY_E            ## sentarse / pararse (igual que las demás "E")
@export var boton_control: int = 2         ## JOY_BUTTON_X
@export var texto_aviso := "Sentarte"
@export var texto_pararse := "Pararte"
@export var icono := "banca"               ## recursos/ui/iconos/<icono>.png (si no existe, sin ícono)
@export var prioridad_aviso := 0           ## debajo de tiendas, misiones y tren (2)
@export var cada_s := 0.2                  ## cada cuánto se busca la banca más cercana

@export_group("Bancas")
## Nombre de las MultiMesh de los cuadros con las bancas (Mob_<tipo>).
@export var nodo_bancas := "Mob_banca"
## Hasta esta distancia (m, en el plano) del asiento sale el aviso.
@export var alcance_m := 1.6
## Asiento en coordenadas de la banca (la de Poly Haven: 2.7 m a lo largo de X,
## respaldo hacia -Z, asiento a 0.45 m): centro del asiento en Z y medio largo
## útil en X (te sientas en el lugar más cercano a donde estás parado).
@export var asiento_z := 0.05
@export var asiento_medio_largo := 0.9
@export var alto_asiento := 0.45

@export_group("Animación")
@export var animaciones: AnimationLibrary = preload("res://recursos/interacciones/anim_sentado.res")
@export var velocidad_sentarse := 1.3
@export var velocidad_pararse := 1.5
@export var mezcla_s := 0.2                ## mezcla desde la pose en que venía
@export var acomodo_s := 0.3               ## lo que tarda en acomodarse frente al asiento
## Dónde queda la pelvis respecto al asiento cuando ya está sentado (m): un
## poco atrás del borde y arriba de la tabla.
@export var pelvis_sobre_asiento := Vector3(0.0, 0.07, -0.02)

@export_group("Cámara sentado")
@export var altura_camara_sentado := 1.3   ## pivote (m sobre los pies); de pie es ConfigJugador.altura_camara
@export var giro_camara := 150.0           ## grados respecto a la espalda: 180 = de frente, 150 = 3/4
@export var segundos_camara := 0.8

@export_group("Colisión peatonal")
## Capa de las escalinatas/rampas de los monumentos (hornear_monumentos.gd):
## solo el jugador la tiene en su máscara; los carros siguen como antes.
@export_range(1, 32) var capa_peatonal := 10
