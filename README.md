# Biblioteca para KOReader

Plugin de KOReader con una pantalla de inicio propia, diseñada a tamaño real para el Kindle 11 (6", 1072×1448, 300 ppp, 16 grises). Está escrito en Lua con los widgets de KOReader y no necesita servidor.

## Qué hace
- **Barra de estado** (arriba, en todas las pantallas): el día a la izquierda y, a la derecha, wifi, batería y hora; se actualiza cada minuto. En el menú ☰ se pone o quita el **modo avión** (apaga o enciende el wifi).
- **Inicio**, en 2 páginas que se pasan deslizando:
  - Página 1, de arriba abajo: saludo con tu nombre; la frase del día en letra grande, sin caja (toca para ver otra); seguir leyendo con sus datos (hoy, tiempo con el libro, ritmo en páginas por hora y fecha estimada de fin, o lo que falta); «También estás leyendo» en una fila (hasta 3 libros más en curso, con portada, título, autor y avance); y abajo dos columnas: a la izquierda los recién agregados en lista (portada pequeña, título y autor; «Ver los N ›» abre la lista completa) y a la derecha, más chico, el recuadro de **Sorpréndeme**: un libro sin empezar al azar con portada, título y autor, y un dado pequeño en la esquina de abajo a la derecha que elige otro; «Sorpréndeme ›» abre la pantalla con filtros. Letra mínima de 26 px en las dos páginas del inicio. En el inicio, tocar un título o una portada abre la **ficha** del libro (vista previa); mantenerlo pulsado lo abre directamente. «Continuar» y la portada grande de seguir leyendo abren el libro con un toque. El RSS no está en el inicio: se entra desde «Prensa» en la barra de abajo.
  - Página 2 («Tu lectura»), solo resultados (sin pronósticos), sin cajas y con rayas finas entre bloques: hoy, esta semana (desde el lunes) y este mes (desde el día 1), cada uno con tiempo y páginas; tu semana día a día en barras (hoy en negro) comparada con la semana pasada hasta el mismo día; racha (y récord del último año), ritmo (con la duración media de las sesiones) y horas de este año; actividad en cuadritos tipo GitHub con una sola frase («Leíste X de los últimos 60 días, sobre todo los … por la …»); y, al final, el año en dos mitades: a la izquierda los terminados (la cifra, la meta si la hay y los libros de pie en una repisa con título y autor en el lomo, al estilo de la vista de lomos de Bookshelf; tocar un lomo abre su ficha) y a la derecha las páginas y los subrayados del año (tocar los subrayados abre Notas). La meta se fija tocando ese bloque o desde ☰ › «Meta de libros del año» (6, 12, 24, 36 o 52). Todo sale de las estadísticas de lectura de KOReader (`statistics.sqlite3`); los terminados, del estado de cada libro y la fecha en que se marcó.
- **Libros**: lista de 6 por página o mosaico de 3×2, con filtro por estado y género y 4 órdenes. Mantener pulsado un libro abre el menú de KOReader: estado, Reset, Collections, Delete, Remove from history, Show folder, información, portada, descripción y botones de otros plugins.
- **Ficha del libro**: progreso, Continuar y sus subrayados.
- **Sorpréndeme**: un libro al azar con filtros (sin empezar, ficción, corto, género) y el motivo de la elección.
- **Prensa**: abre directamente el RSS. El Periódico (`bib_v_diario.lua`, lee `/mnt/us/periodico/edicion.json` con el formato de `periodico-ejemplo.json`) está oculto por ahora: no sale en Prensa ni en el inicio.
- **RSS**: noticias descargadas por el plugin **News downloader** de KOReader, que viene incluido, en orden de fecha. «Fuentes» abre la lista de feeds de KOReader para añadir o quitar RSS; «Actualizar» descarga lo nuevo (necesita wifi). Cada noticia es un EPUB que se lee sin conexión. Arriba hay botones de categoría (Todas, Venezuela, Mundo…): salen del campo `categoria` de cada fuente en `feed_config.lua`, junto con `fuente` (nombre que se muestra) y `carpeta` (comienzo del nombre de la carpeta que crea News downloader, que es el título del canal RSS). Al final de esa fila, el desplegable «Todas las fuentes ▾» filtra por fuente: lista las fuentes de la categoría elegida con cuántas noticias tiene cada una. News downloader ignora esos campos y los conserva al editar las fuentes. Cada noticia muestra el día y la hora de publicación. News downloader no borra nada por su cuenta: al tocar «Actualizar», la Biblioteca borra las noticias de más de 3 días (por fecha de publicación; si no la trae, por fecha de descarga), con su progreso y su entrada del historial, y quita las carpetas de fuente que quedan vacías. Los días se cambian en Herramientas → Biblioteca → RSS (1, 2, 3, 7 o 14 días, o nunca). Al leerla, el botón «‹ RSS» (arriba a la izquierda) vuelve a la lista en la misma categoría y página.
- **Notas**: todos los subrayados en recuadros (la cita entre comillas, la nota si la hay, y el libro y la página), los más recientes primero. El botón «Todos los libros ▾» deja elegir un libro con subrayados para ver solo los suyos (✕ quita el filtro). Envío a Notion (una página por libro).
- **Ficha del libro** (al tocar un libro en Inicio o Libros): portada, género, título, autor, avance y «Continuar/Empezar»; estadísticas de ese libro (tiempo leído y sesiones, ritmo y duración media de la sesión, lo que falta y fecha estimada de fin —o la fecha en que se terminó—, días con lectura y desde cuándo) y las últimas 4 semanas en barras; debajo, sus subrayados (los que quepan por página).
- **Bloqueo con PIN** (2 a 6 dígitos): en el menú ☰, «Poner bloqueo con PIN» pide el PIN dos veces; luego salen «Cambiar PIN» y «Quitar bloqueo con PIN», que piden el actual. Con el bloqueo puesto, al abrir KOReader y al despertar el Kindle (también dentro de un libro) la pantalla queda en blanco con solo el teclado numérico, de trazo fino, en el cuadrante de abajo a la derecha: sin hora, título ni puntos. El PIN se comprueba solo al escribir su último dígito; si falla, la pantalla parpadea y se empieza de nuevo, y al acertar vuelves a donde estabas. «‹» borra. (Un PIN puesto antes de esta versión muestra «→» para entrar hasta el primer acierto.) Tras 5 fallos seguidos hay que esperar 30 s, y cada tanda de 5 fallos más duplica la espera (hasta 15 min). El PIN no se guarda: solo su huella SHA-256 con sal y cuántos dígitos tiene, en los ajustes de KOReader. Protege KOReader, no el sistema del Kindle ni el acceso por cable USB. Reemplaza al plugin ScreenLock PIN, que queda instalado pero desactivado en KOReader.

## Configuración en el Kindle
Todo está en Herramientas → Biblioteca:
- abrir al iniciar;
- nombre del saludo;
- carpeta de libros (por defecto `/mnt/us/Libros`, donde la primera carpeta es el género);
- archivo del periódico;
- días que se guardan las noticias del RSS (3 por defecto);
- conexión con Notion.

Para añadir frases propias, crea `/mnt/us/frases.txt` con una frase por línea: `La frase — Autor`. Con 10 frases o más, la Biblioteca usa solo ese archivo. El orden es al azar: cambia cada vez que abres la Biblioteca, al despertar el Kindle y al tocarla, sin repetir hasta pasar por todas.

Para salir, toca el botón ☰ (arriba a la derecha en Inicio, Libros, Prensa y Notas). Abre un menú con Explorador de archivos, modo avión, bloqueo con PIN, Meta de libros del año, Historial, Menú de KOReader y Cerrar KOReader. Abajo, siempre a la misma altura en todas las pantallas, una barra de íconos (casa con chimenea, libros, periódico y comillas, al estilo de Flaticon UIcons, dibujados en el plugin) lleva a Inicio, Libros, Prensa y Notas.

## Si olvidas el PIN
Con KOReader cerrado y el Kindle conectado al Mac, abre `koreader/settings.reader.lua` y borra el bloque `["biblioteca_pin"] = { ... },` (y, si están, las líneas `biblioteca_pin_fallos` y `biblioteca_pin_espera`). Al abrir KOReader ya no pedirá PIN.

## Instalar o actualizar
Con KOReader cerrado y el Kindle montado:
```bash
rsync -a --exclude '._*' biblioteca.koplugin/ /Volumes/Kindle/koreader/plugins/biblioteca.koplugin/ && dot_clean -m /Volumes/Kindle/koreader/plugins
```
Después hay que reiniciar KOReader (el plugin solo se lee al arrancar). Comprueba que en `koreader/plugins` no haya otra carpeta de la Biblioteca (`ls -a /Volumes/Kindle/koreader/plugins | grep -i bibli` debe dar solo `biblioteca.koplugin`; un archivo `._biblioteca.koplugin` de 4 KB es metadato del Mac, sin efecto, y `dot_clean` sobre `plugins` lo quita): si se instala desde la App Store de KOReader, queda en `._biblioteca.koplugin` con el mismo nombre y KOReader carga esa en lugar de esta.

## Probar en el Mac
Necesitas `luajit` y una copia de `koreader/frontend` (por ejemplo, un clon del repositorio de KOReader):
```bash
cd pruebas && luajit probar.lua ../biblioteca.koplugin <ruta>/koreader/frontend .
```
La prueba arma y pinta todas las pantallas con datos falsos, toca cada botón y prueba el menú de pulsación larga.

Para ver una vista previa aproximada (SVG) del inicio y de Prensa:
```bash
cd pruebas && luajit vista_previa.lua ../biblioteca.koplugin <ruta>/koreader/frontend . <carpeta de salida>
```

## Estructura
- `biblioteca.koplugin/`: el plugin.
  - `main.lua`: registro y menú.
  - `bib_pantalla.lua`: navegación, gestos y menú de libro.
  - `bib_ui.lua`: componentes visuales.
  - `bib_datos.lua`: libros, estadísticas, subrayados y periódico.
  - `bib_notion.lua`: envío a Notion.
  - `bib_frases.lua`: frases del día.
  - `bib_bloqueo.lua`: bloqueo con PIN (teclado, huella del PIN y esperas).
  - `bib_v_*.lua`: las vistas.
- `pruebas/`: simulador de KOReader y casos de prueba.
- `periodico-ejemplo.json`: formato del periódico.

## Pendiente
- [PENDIENTE: generar `edicion.json` (periódico) y hacerlo llegar al Kindle]
- [PENDIENTE: crear la integración y la base de Notion y probar el envío real]
