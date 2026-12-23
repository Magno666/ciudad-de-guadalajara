class_name ConfigCritico
extends Resource
## Una CRÍTICO (critico, molesto o critico inquisidora): qué cuerpo, qué animación,
## colores del shader y LOD. Ver docs/criticos.md. Los .tres van en
## recursos/npc/criticos/.

## cuerpo_<variante>.scn en recursos/personajes (preparar_personajes.gd).
@export var variante := "critico"
@export var animaciones: AnimationLibrary = preload("res://recursos/npc/criticos/animaciones_criticos.res")
@export var anim_caminar := "critico_caminar"
@export var anim_parada := "critico_parada"
## Velocidad de reproducción de cada una.
@export var vel_caminar: float = 1.0
@export var vel_parada: float = 1.0
## Animación para cuando la mueven rápido ("" = acelerar la de caminar).
@export var anim_correr := ""
## m/s a los que cada animación no patina con velocidad de reproducción 1.
@export var paso: float = 1.0
@export var paso_correr: float = 5.5
## Arriba de esto (m/s) usa anim_correr.
@export var umbral_correr: float = 1.6
## Límites de la velocidad de reproducción al seguir el movimiento.
@export var escala_min: float = 0.5
@export var escala_max: float = 2.2
## Estatura final (m). 0 = la del cuerpo.
@export var altura: float = 0.0
@export var shader: Shader = preload("res://recursos/npc/criticos/critico.gdshader")
@export var ruido: Texture2D = preload("res://recursos/npc/criticos/ruido_criticos.tres")
## Uniformes del shader (nombre → valor), encima de los de la variante.
@export var parametros := {}

@export_group("Luz chica opcional (0 = sin luz dinámica)")
@export var luz_energia: float = 0.0
@export var luz_rango: float = 1.2
@export var luz_color := Color(0.6, 0.75, 1.0)
## Hueso al que va pegada y su posición en el espacio del hueso.
@export var luz_hueso := "hand_r"
@export var luz_posicion := Vector3.ZERO
## Solo de noche (Cielo) y hasta esta distancia a la cámara.
@export var luz_hasta: float = 25.0

@export_group("LOD (distancia a la cámara, m)")
@export var lod_cerca: float = 20.0
@export var lod_medio: float = 45.0
@export var cuadros_medio: int = 2
@export var lod_lejos: float = 90.0
@export var cuadros_lejos: int = 4
@export var fin_visible: float = 160.0
@export var fin_sombra: float = 35.0
@export var revisar_lod: float = 0.25
