class_name ConfigTelemetria
extends Resource
## Parámetros de la telemetría.
## - Privada (pruebas del dueño): versión web en privado.invalid o .exe con --telemetria.
## - Pública (feature "publico" en la web, ciudad.produccioneschafas.com): eventos
##   anónimos a /t por window.pcT (lo define /t.js, incluido en el HTML del preset
##   «Web publico»). Sin UA, GPU ni posición exacta; respeta DNT/GPC (lo hace t.js).

@export var activa_en_web := true
## Builds de escritorio exportados con el feature "telemetria" (el .exe privado de pruebas)
@export var url_escritorio := "https://privado.invalid/telemetria/"
@export var cada_s := 10.0                 ## cada cuánto se manda un paquete (privada)
@export var ruta := "/telemetria/"         ## relativa al sitio (web) o URL completa (privada)
@export var umbral_tiron_ms := 100.0       ## un frame más largo que esto cuenta como tirón (privada)
## Web privada: errores del navegador (JS, WebGL perdido, Godot abortado, hilo
## principal trabado) como paquete tipo «error» {msg ≤ 200, sin query}.
@export var errores_navegador := true
@export var max_errores := 8               ## por pestaña
@export var trabado_navegador_ms := 3000.0 ## tarea larga del hilo principal que se reporta
## Web (privada y pública): cada cuánto se deja window.__pcEstado (qué hacía el
## juego) para mandarlo junto con un error aunque el WASM ya esté muerto. 0 = no.
@export var estado_js_cada_s := 1.0

@export_group("Pública (/t)")
@export var publica_activa := true
## Demo de Windows (feature «publico», sin web): mismos eventos anónimos por POST directo.
@export var escritorio_publica_activa := true
@export var url_publica_escritorio := "https://ciudad.produccioneschafas.com/t"
@export var escritorio_max_eventos := 120   ## por corrida, como el tope de t.js
@export var publica_cada_s := 60.0         ## cada cuánto se manda «rendimiento» (fps, memoria)
@export var umbral_trabado_ms := 2000.0    ## un frame más largo que esto = evento «trabado»
@export var max_trabados := 10             ## por sesión (pestaña)
