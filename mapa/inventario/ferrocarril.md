## Ferrocarril (Ferromex) — `mapa/transporte/ferrocarril.json`

`python3 -I mapa/transporte/extraer_ferrocarril.py` saca del pbf local TODO el
ferrocarril pesado (no el Tren Ligero, que va en `transporte.json`): vías
`railway=rail` con su uso (troncal, patio, ladero, espuela, cambio), las
abandonadas, estaciones/patios y los **cruces con calles grandes**. Mismo
sistema de coordenadas que `transporte.json` (metros locales, origen Catedral,
+Z = sur); cada vía trae `km` (distancia mínima a la Catedral) para separar la
pública (≤ 8 km) de la privada. Operador en OSM: **Ferromex** (carga); el único
servicio de pasajeros es turístico (**José Cuervo Express**, sale de la
estación de Guadalajara; nombre comercial → en el juego «tren turístico»).

Lo que dice OSM (verificado en el pbf, 2026-12-20):

- **Línea I** (troncal, Ferromex): la del Bajío/Irapuato ↔ Manzanillo; entra
  por el oriente (El Salto / Las Juntas), pasa por la **estación y el patio de
  Guadalajara** (col. Ferrocarril / Las Juntas, 2–5 km al sur de la Catedral) y
  sale al poniente rumbo a Manzanillo. 151 km en el pbf, 13 km a < 8 km.
- **Línea T** (troncal, Ferromex): la del Pacífico (ex Sud Pacífico, a Tepic /
  Nogales); sale al poniente y norponiente por Zapopan. 56 km en el pbf, 7.5 km
  a < 8 km.
- **Patio de ferrocarril de Guadalajara** (`railway=yard`, 120+ vías de patio:
  72 km de vía dentro de 8 km): el gran patio de maniobras al sur, entre
  Av. Colón, Calz. Lázaro Cárdenas y Av. 8 de Julio. Es lo que más se ve desde la
  calle: decenas de vías paralelas con furgones y tolvas.
- **Espuelas**: 250 ramales industriales (43 km a < 8 km), sobre todo a la Zona
  Industrial (Lázaro Cárdenas / 8 de Julio / Periférico Sur) y El Salto.
  «Antigua Línea I» y «Línea IZ» son espuelas largas.
- **Abandonadas**: tramos sueltos (2.7 km a < 8 km) y el antiguo
  «Ferrocarril Guadalajara–Aguascalientes» (fuera, > 25 km).
- **Estaciones** (no SITEUR): la **Estación de Guadalajara** (`José Cuervo
  Express` en OSM, junto a Calz. Independencia Sur y Av. Washington, 2.3 km al
  sur; edificio de 1950 con su explanada, Wikidata Q112617746), el
  **Patio de Guadalajara**, el patio de Tlajomulco y la Estación La Capilla
  (fuera).

Cómo se ve (para modelar): doble vía con balasto gris y durmientes de concreto,
postes de señal, cercas de malla; el patio es una explanada de grava con
10–20 vías paralelas, furgones, tolvas de grano, plataformas con contenedores
y góndolas, casetas y una torre de control; cruces a nivel con plumas
rojo-blanco, «Cruce de ferrocarril» en cruz de San Andrés y franjas en el
asfalto. Los pasos inferiores de Independencia Sur, Colón y Mariano Otero
pasan **debajo** de las vías (la calle baja en trinchera).
