class_name ConfigAparicion
extends Resource
## Aparición segura y desatorador del jugador (scripts/fisica/aparicion_segura.gd).
## Recurso del proyecto: recursos/fisica/config_aparicion.tres. Ver docs/colisiones.md.

@export_group("Esperar el mapa")
## Al aparecer (muerte, guarida, teletransporte) se espera a que el cuadro del
## punto esté en el árbol con su colisión. En la web llega por HTTP: hasta esto (s).
@export var espera_max_s: float = 45.0
## Cuadros físicos que se dejan pasar tras meter el cuadro (que la colisión y el
## mobiliario cercano ya estén en el espacio de física antes de revisar).
@export var cuadros_asentar: int = 3

@export_group("Buscar lugar libre")
## Radio (m, en planta) en que se buscan puntos de banqueta alrededor del pedido.
@export var radio_busqueda_m: float = 160.0
## Cada cuánto (m) se prueba un punto a lo largo de cada tramo de banqueta.
@export var paso_tramo_m: float = 3.0
## Desfases (m) a lo ancho de la banqueta desde su eje (la banqueta mide 2.5 m).
@export var desfases_ancho_m: PackedFloat32Array = PackedFloat32Array([0.0, 0.7, -0.7])
## Máximo de puntos que se revisan con la física (los más cercanos primero).
@export var max_revisados: int = 220
## El punto pedido mismo solo se acepta si está a menos de esto (m) del eje de
## una banqueta; si no (corazón de manzana, patio), se busca la banqueta.
@export var max_dist_banqueta_m: float = 3.0

@export_group("Validar un punto")
## El piso encontrado no puede estar más de esto (m) arriba del terreno (azotea,
## techo de un monumento) ni más abajo.
@export var alto_piso_max_m: float = 1.2
@export var bajo_piso_max_m: float = 1.0
## Rayos horizontales (a esta altura sobre el piso, y otra vez 0.6 m más arriba)
## para saber si el punto está encerrado (dentro de un edificio o de un patio
## cerrado). Largos de más (60 m) cuentan cualquier calle recta como encerrada:
## solo los rayos casi paralelos a la calle salen sin pegar en una fachada.
## (Muchos: con pocos, la entrada de una privada o de un patio con salida no le
## atina a ningún rayo y lo cuenta como encerrado.)
@export var rayos_encierro: int = 24
@export var largo_rayo_encierro_m: float = 25.0
@export var alto_rayos_m: float = 1.0
## Cuántos rayos tienen que salir libres para que NO cuente como encerrado.
@export var min_rayos_libres: int = 2
## Prueba de caminar: cast_motion de la cápsula esto (m) en 8
## direcciones; tienen que salir libres al menos `min_pasos_libres`.
@export var prueba_paso_m: float = 1.0
@export var min_pasos_libres: int = 2
## Se aparece esto (m) arriba del piso encontrado (el snap lo asienta).
@export var alto_aparicion_m: float = 0.15

@export_group("Desatorador")
@export var desatorador_activo: bool = true
## Cada cuánto (s) se revisa si el jugador quedó atorado.
@export var revisar_cada_s: float = 0.5
## Encerrado (rayos) o metido en una colisión esto (s) seguidos → se le saca.
@export var segundos_encerrado: float = 2.0
## Queriendo caminar y sin avanzar más de `avance_min_m` en esto (s), y además
## en el aire o empalmado con algo → se le saca.
@export var segundos_sin_avanzar: float = 4.0
@export var avance_min_m: float = 0.25
## Más abajo que esto (m) bajo el terreno → se le saca de inmediato.
@export var bajo_terreno_m: float = 2.5
## Encoge la cápsula al revisar si está empalmado (no contar el roce con el piso
## ni con la pared contra la que camina).
@export var encoger_m: float = 0.06
## Desatorarse desde el menú mueve al menos esto (m) aunque el punto actual se vea bien.
@export var distancia_min_menu_m: float = 2.0

@export_group("Interfaz")
@export var texto_boton: String = "Desatorarme"
@export var texto_aviso: String = "Te sacamos a la calle"
@export var segundos_aviso: float = 2.0
