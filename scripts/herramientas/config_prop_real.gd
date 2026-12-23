class_name ConfigPropReal
extends ConfigCarroReal
## Un objeto del mobiliario realista (scripts/herramientas/hornear_props_reales.gd).
## De ConfigCarroReal usa: tipo (= nombre del mobiliario: poste, semaforo,
## banca, tinaco, puesto, bote, arbol), archivo, crédito, giro_y, materiales,
## omitir y cajas (piezas extra, p. ej. el toldo del puesto).

## Alto final (m); el modelo se escala parejo a esto.
@export var alto_m: float = 1.0
## Triángulos máximos de la malla (se reduce con meshoptimizer).
@export var tris_max: int = 1500
## Triángulos de la versión lejana (la que va en las MultiMesh de los cuadros).
@export var tris_lejos: int = 150
## "" = del archivo; "semaforo" o "tinaco" = se arma aquí (no hay CC0 bueno);
## "arbol" = impostor de cuadros cruzados con la tira de fotos de ConfigPropsReales.
@export var procedural: String = ""
## Corrimiento (m) del modelo ya escalado (p. ej. para que el brazo del poste
## quede hacia la calle, -Z).
@export var corrimiento: Vector3 = Vector3.ZERO
## Escala extra por eje después de escalar al alto (1 = sin cambio).
@export var estirar: Vector3 = Vector3.ONE
