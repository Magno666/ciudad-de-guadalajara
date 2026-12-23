class_name ConfigAndar
extends Resource
## Parámetros de la animación procedural de caminar/correr (scripts/npc/andar.gd).
## La comparten los peatones y el jugador. Ángulos en radianes.

@export_group("Paso")
## Metros que avanza en un ciclo completo (dos pasos) caminando y corriendo:
## la frecuencia sale de velocidad / zancada, así los pies no "patinan".
@export var zancada_caminar: float = 1.25
@export var zancada_correr: float = 2.3
## Velocidad (m/s) con la que la pose ya es de caminar completa…
@export var velocidad_paso: float = 1.1
## …y con la que ya es de correr completa (entre ambas se mezclan).
@export var velocidad_trote: float = 3.0
## Qué tan rápido sigue la animación a la velocidad real (1/s).
@export var suavizado_velocidad: float = 8.0

@export_group("Piernas")
@export var cadera_caminar: float = 0.36      ## muslo adelante/atrás
@export var cadera_correr: float = 0.62
@export var rodilla_recogida_caminar: float = 0.85  ## doblez al recoger la pierna
@export var rodilla_recogida_correr: float = 1.6
@export var rodilla_apoyo: float = 0.08       ## doblez leve de la pierna de apoyo
@export var rodilla_apoyo_correr: float = 0.35

@export_group("Brazos")
@export var hombro_caminar: float = 0.32      ## balanceo de brazos (al revés que las piernas)
@export var hombro_correr: float = 0.75
@export var codo_reposo: float = 0.12         ## codo un poco doblado parado
@export var codo_caminar: float = 0.28
@export var codo_correr: float = 1.45
@export var codo_extra_adelante: float = 0.3  ## se dobla más cuando el brazo va adelante
@export var abrir_brazos: float = 0.05        ## separación del cuerpo

@export_group("Torso")
@export var giro_torso: float = 0.07          ## giro de hombros contra la cadera
@export var balanceo_lateral: float = 0.025   ## vaivén de lado a lado
@export var inclinacion_caminar: float = 0.03
@export var inclinacion_correr: float = 0.2
@export var respiracion: float = 0.012        ## escala del pecho al respirar (parado)
@export var frecuencia_respiracion: float = 1.7 ## rad/s

@export_group("Caída")
@export var caida_brazos: float = 1.1         ## brazos abiertos tumbado
@export var caida_muslos: float = 0.55        ## muslos hacia arriba (rodillas levantadas)
@export var caida_rodillas: float = 1.0

@export_group("Pelea")
## Poses de pelea (Andar.pelea): guardia de box, jab, patada, batazo y pistola.
@export var guardia_hombro: float = 0.6       ## brazos arriba en guardia
@export var guardia_codo: float = 2.05        ## puños a la altura de la cara
@export var guardia_adentro: float = 0.35     ## puños hacia el centro
@export var jab_hombro: float = 1.52          ## brazo estirado al frente
@export var jab_codo: float = 0.05
@export var jab_giro: float = 0.4             ## giro de hombros al soltar el golpe
@export var patada_muslo: float = 1.45        ## pierna arriba al patear
@export var patada_recogida: float = 1.8      ## rodilla doblada antes de soltarla
@export var patada_inclinacion: float = 0.32  ## el torso se echa para atrás
@export var bate_giro_atras: float = 0.85     ## torso girado con el bate atrás
@export var bate_giro_adelante: float = 0.95
@export var pistola_codo_apoyo: float = 0.5   ## brazo que sostiene
@export var retroceso_brazo: float = 0.35     ## rad que sube el brazo al disparar
