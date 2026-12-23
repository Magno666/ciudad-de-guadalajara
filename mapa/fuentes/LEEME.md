# Capas de datos abiertos del mapa (`mapa/fuentes/`)

Capas **reutilizables e independientes de Godot**: cada una se baja, se limpia y se
guarda en WGS84 (lat/lon) repartida en mosaicos XYZ estándar (Web Mercator,
zoom 14, ~2.4 km en GDL; nombre `z14_X_Y.<ext>`). Sirven igual para QGIS, una web
u otro motor. Solo `gancho.py` las proyecta a metros del juego para
`mapa/importar_osm.py`. Parámetros en `config_fuentes.json`.

Los crudos (`*/crudo/`) y las salidas (`*/capa/`) **no van en git**: se rehacen con
los scripts. Cada `capa/indice.json` dice formato, fecha, conteos, parámetros y
atribución.

```bash
python3 mapa/fuentes/denue.py bajar && python3 mapa/fuentes/denue.py procesar
python3 mapa/fuentes/edificios.py bajar && python3 mapa/fuentes/edificios.py procesar
python3 mapa/fuentes/colonias.py bajar && python3 mapa/fuentes/colonias.py procesar   # después de denue
python3 mapa/fuentes/numeracion.py procesar   # necesita el crudo del DENUE y la caché mapa/osm/ (o KARAVUN_OSM=carpeta)
python3 mapa/importar_osm.py --radio-km 12    # usa las capas que existan
```

El importador las prende solas si existe su `capa/indice.json`; se apagan con
`--sin-denue`, `--sin-huellas` y `--sin-zonas` (colonias + numeración).

## 1. `denue/` — negocios (INEGI, DENUE)

- **Fuente:** descarga masiva del DENUE, Jalisco, CSV
  (`https://www.inegi.org.mx/contenidos/masiva/denue/denue_14_csv.zip`, versión
  11/2026, ~42 MB). Filtro: los 10 municipios de la ZMG (Guadalajara, Zapopan,
  San Pedro Tlaquepaque, Tonalá, Tlajomulco de Zúñiga, El Salto, Juanacatlán,
  Ixtlahuacán de los Membrillos, Zapotlanejo, Acatlán de Juárez): 234,164 negocios.
- **Licencia:** Términos de Libre Uso de la Información del INEGI (uso libre,
  incluso comercial, citando la fuente). Atribución en `recursos/CREDITOS.md`.
- **PRIVACIDAD Y MARCAS (regla firme):** se guarda SOLO coordenada, código SCIAN,
  estrato de personal, tipo de vialidad, piso, fijo/semifijo, tipo de plaza o
  mercado y datos de zona (colonia, CP, municipio). **Nunca** el nombre del
  negocio, la razón social, el teléfono, el correo, la web ni el número exterior:
  muchos negocios son de personas físicas, y el juego usa fachadas genéricas sin
  marcas. Tampoco se guarda el ID/CLEE del INEGI (para no poder volver a cruzar el
  registro). El número exterior solo se usa agregado por tramo (ver `numeracion/`).
- **Capa:** `denue/capa/z14_X_Y.csv` (UTF-8), columnas
  `lat,lon,scian,estrato,vialidad,piso,tipo,cencom,colonia,tipo_asent,cp,municipio`.
  `estrato`: 1 = 0–5 personas … 7 = 251 y más. `tipo`: F fijo / S semifijo.
  `piso`: PB, P1…, S (sótano), otro o vacío.
- **Giros:** `config_fuentes.json` → `denue_giros.scian` (prefijo SCIAN → lista de
  fachadas; gana el prefijo más largo; `cencom` manda si está en mercado/plaza).
  Todos los giros de la tabla tienen fachada en el atlas: los que no tienen arte
  propio (`recursos/arte_fachadas/<nombre>.png`) salen **procedurales**, con rótulo
  pintado (`mapa/fachadas_procedurales.py`, se ve con
  `python3 mapa/fachadas_procedurales.py catalogo.png`). Si un giro nuevo no está
  en `config_mapa.json` → `locales.nombres`, el edificio queda con planta baja
  genérica y se cuenta en `denue/capa/reporte_giros.json`.
- **En el juego:** `gancho.asignar_denue` pone cada negocio en el frente de su
  edificio: el que lo contiene, o el frente más cercano a < 14 m; si no hay, el
  frente libre más cercano **de la misma manzana** (sin cruzar una calle) a
  < 30 m (`distancia_manzana_m`). Cada edificio (de frente ≥ 3 m; ≥ 9 m para escuela, templo, hospital y demás giros grandes, que además se quedan con el edificio entero y toman `pisos_grandes`) aguanta un local por cada 4.5 m de
  frente (`ancho_local_m`): **varios locales por edificio**, cada uno en su bahía
  (`"tiendas": [[giro, bahía], …]`; `"tienda"` es el primero). Los de más
  personal escogen primero. **OSM gana:** edificios con tienda de OSM no se tocan
  y un negocio DENUE a < 15 m de uno de OSM del mismo giro se toma como repetido.
  Los cuadros cubiertos por el DENUE llevan `"negocios": "denue"` y ahí el
  generador ya **no** pone tiendas al azar.

## 2. `edificios/` — huellas reales (ML)

- **Fuentes evaluadas** (muestras de 600 × 600 m contra OSM, dic 2026):
  - *Microsoft Global ML Building Footprints* (ODbL 1.0; 4 quadkeys nivel 9,
    ~105 MB). Huellas limpias y bien cuadradas, **pero con huecos enormes en GDL**:
    0 huellas en el Centro y en Oblatos. **Sin altura** en esta zona.
  - *Google Open Buildings v3* (CC BY 4.0 **o** ODbL 1.0, a elegir; tile S2 nivel 4
    `843`, 1.7 GB, se lee en streaming y solo se guarda la caja de la ZMG,
    ~290 MB). Cobertura completa y bien alineada con las calles de OSM. Su tabla de
    umbrales para el tile 843 da 80 % de precisión con confianza ≥ 0.843; en la
    ciudad, las de 0.75–0.84 se ven reales (casas en hilera), las < 0.75 son más
    pedacitos y falsos.
  - **Elegido: `ambas`, Google principal**; la capa guarda Google desde confianza
    0.70 y el gancho usa 0.70 en la ciudad densa (misma regla de densidad de
    calles que el relleno) y 0.75 fuera (`gancho.confianza_min_rural`). De
    Microsoft solo entran las que no se enciman con Google (rellena huecos de
    Google). Con 0.70: 2.42 millones de huellas (2.27 M Google, 0.15 M MS).
- **Limpieza:** área 15–60,000 m², Douglas-Peucker a 0.6 m (máx. 16 vértices; si
  no, 1.8 m), solo anillo exterior. Altura real si la fuente la trae (2.5–250 m);
  si no, la estimación de pisos del importador.
- **Capa:** `edificios/capa/z14_X_Y.geojson`: un `FeatureCollection` por mosaico,
  polígonos WGS84 con `properties`: `fuente` (`google`/`ms`), `area_m2`,
  `confianza`, `altura_m` (si hay). ~1.9 millones de huellas, ~500 MB.
- **En el juego** (`gancho.huellas`): **OSM gana** — se descarta la huella si más
  del 25 % de sus puntos de muestra cae dentro de un edificio OSM (o contiene el
  centro de uno), o si más del 25 % cae sobre una calle. Las que quedan entran
  como edificios reales (`"ml": "google"|"ms"`, id `h…`) antes del relleno, así
  el **relleno inventado** solo llena donde no hay ni OSM ni huellas.
- **Arreglos de manzana** (`mapa/fuentes/manzanas.py`, parámetros en
  `config_fuentes.json` → `gancho`), solo en la ciudad densa:
  1. **Fachada al paño:** las huellas son el techo visto desde arriba y suelen
     quedar 1–3 m metidas; si la franja hasta la banqueta está libre, la arista
     del frente se lleva a la orilla de la banqueta (`adelantar_max_m`).
  2. **Lotes por fachada:** Google a veces junta una manzana entera (Centro). Las
     huellas de más de 450 m² o con un frente de más de 20 m se parten en lotes
     de 6–15 m de frente (semilla estable) con un fondo de 14–26 m por arista;
     en las esquinas la calle más larga se queda con el lote de esquina; lo de
     enfrente se reparte a la mitad; el centro queda como cuerpo bajo (patio si
     la huella no es convexa). Cada lote es un edificio (`"lote": 1`, id
     `h…_k_i`, `"gen": true` para que su frente sea la arista 0) con altura,
     color y fachada propios. No se parten las de una institución grande del
     DENUE (escuela, hospital, súper, fábrica…, estrato ≥ 31 personas).
     Las paredes pegadas a un vecino van en `"oc": [[arista, alto tapado]]` y el
     generador no las dibuja.
  3. **Huecos de las hileras** (colonias populares): por cada lado de cada calle
     se juntan los frentes que ya hay; un hueco de 0.8–10 m entre dos vecinos se
     tapa con una casa pegada (misma línea de fachada, fondo y alto parecidos);
     de 10–36 m solo si el frente alrededor está lleno al 50 % (se parte en
     casas de ≤ 10 m). Llevan `"ml": "hueco"`, id `r…`, `"gen": true`. Lo que
     quede lo llena el relleno de siempre.

## 3. `colonias/` — colonia, CP y municipio

- **Fuentes:** asentamiento, CP y municipio de cada registro del DENUE (datos de
  zona) + respaldo de OSM (`place=neighbourhood|suburb|quarter` y límites
  `admin_level` 9–10; en GDL hay ~740 lugares y 1 límite) donde el DENUE no llega.
- **Capa:** `colonias/capa/z14_X_Y.csv`, un renglón por celda de una rejilla de
  0.0005° (~52 × 55 m): `lat,lon` (centro), `colonia,cp,municipio,fuente,votos`.
  Celda `i = floor(lon / 0.0005)`, `j = floor(lat / 0.0005)`. Voto ponderado
  (1 / (d + 20 m)) de los 9 negocios más cercanos a < 250 m.
- **En el juego:** cada `mapa/intermedio/c_I_J.json` trae
  `"zona": {"paso": 50, "nombres": [[colonia, cp, municipio], …], "celdas": [25]}`
  (rejilla de 5 × 5 de 50 m, renglón = z, desde la esquina del cuadro; -1 = sin
  dato). La lee `scripts/ui/nombre_calle.gd`.

## 4. `numeracion/` — números de calle por tramo

- **Privacidad:** se guarda SOLO el rango agregado de cada tramo (ajuste lineal
  local de ≥ 3 negocios de la misma calle); nunca un número individual.
- **Cómo:** cada número limpio (solo dígitos, > 0; fuera "SN", "KM …", letras) se
  pega a la vía de OSM con el mismo nombre a < 40 m; vías con el mismo nombre que
  se tocan forman una calle; sobre su eje se ajusta número ~ posición en ±250 m de
  cada tramo (respeta reinicios). Si no crece de forma consistente (≥ 75 % de
  parejas), el tramo queda sin número. El lado de los pares se deduce si ≥ 75 %.
- **Suavizado:** los tramos que se tocan comparten el número del nodo (promedio)
  y, sobre el eje de la calle, la numeración se hace monótona (regresión
  isotónica), partiendo donde se reinicia (caída > máx(50, 40 %)). Así no hay
  saltos entre tramos vecinos (dic 2026: 3,137 nodos con salto > 10 → 0).
  `indice.json` → `"saltos"` trae la cuenta.
- **Capa:** `numeracion/capa/z14_X_Y.json` (mosaico del punto medio de la vía):
  `{"<id vía OSM>": {"n": nombre, "t": {"<k>": [ini, fin, pares]}}}`; `k` = segmento
  `p[k] → p[k+1]` de la vía; `pares` 1 = izquierda (lado (-dz, dx) en metros del
  juego), -1 = derecha, 0 = no se sabe. Depende de los ids de OSM del momento.
- **En el juego:** cada tramo de `"calles"` puede traer `"num": [ini, fin, pares]`.
