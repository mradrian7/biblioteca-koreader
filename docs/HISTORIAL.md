# Historial — Biblioteca (KOReader)

El historial detallado previo está en `[00] Lab/Kindle/docs/HISTORIAL.md` (carpeta local del Kindle, fuera de este repositorio).

## 2026-12-01
- La sección «Diario» de la barra inferior pasa a llamarse «Prensa», a pedido de Mariano.
- Corregido: «Fuentes» y «Actualizar» del RSS decían «Activa el plugin News downloader» aunque estaba activo, como vio Mariano en el Kindle. El código lo buscaba como `ui.news_downloader`, pero KOReader registra cada plugin con el nombre de su carpeta (`ui.newsdownloader`). Ahora prueba los dos nombres y, si no, lo pide a `PluginLoader`. La prueba del simulador usa el nombre real.
- Salir: el gesto de deslizar hacia abajo desde arriba se reemplazó por un botón de menú ☰, como el de KOReader, a pedido de Mariano. Está arriba a la derecha en Inicio, Libros, Diario y Notas, y abre un menú con Explorador de archivos, Historial, Menú de KOReader y Cerrar KOReader. Primero se puso una ✕, pero Mariano pidió el ☰. Simulador con 0 errores y una prueba nueva del menú.
- Inicio: el módulo del periódico pasa a ser dos tarjetas, «El Periódico» y «RSS», a pedido de Mariano. Nueva vista **RSS** (`bib_v_rss.lua`) que lista, de la más nueva a la más vieja, las noticias que descarga el plugin News downloader de KOReader. Tiene los botones «Fuentes» (la lista de feeds de KOReader) y «Actualizar» (sincroniza con wifi). El Diario tiene un botón «RSS ›». También se corrigió que la última fila de las listas (Libros, ficha, Diario, RSS) se dibujaba con un recuadro completo. Simulador con 0 errores y casos nuevos de RSS.
- Inicio, módulo Sorpréndeme: mejor alineación y balance, a pedido de Mariano. La portada ocupa todo el alto útil, con el borde superior a la altura de la etiqueta del módulo vecino, y el dado queda alineado a la izquierda con el título y a ras de la base de la portada. La fila Sorpréndeme/Frase pasa de 390 a 340 px. La frase usa 38, 34 o 30 px según su largo, para que entre. Simulador con 0 errores y sin desborde.
- Inicio, módulo Sorpréndeme rediseñado a pedido de Mariano («mejora el diseño», «el botón de abrir que sea el título»). Ahora tiene portada de 156×234 con sombra a la izquierda; a la derecha, la etiqueta (tocable, lleva a la pantalla Sorpréndeme), el título a 32 px y el autor en gris, y abajo el dado para pedir otro libro. Se quitó el botón «Abrir»: tocar el título o la portada abre el libro. Simulador con 0 errores y sin desborde.
- Inicio, módulo Sorpréndeme: se añadió la portada del libro (112×168 px, la real o la tipográfica) a la izquierda del título y el autor, y se quitó la línea de estado («Nunca abierto» / «Vas en el …»), a pedido de Mariano. Los módulos de la fila pasan de 360 a 390 px de alto. Simulador con 0 errores y sin desborde.
- Repositorio creado en GitHub (privado) con el plugin, las pruebas y el ejemplo del periódico.
- Pulsación larga en Libros: menú de KOReader del historial.
- Inicio: Frase del día en vez de Subrayado; racha en cuadritos tipo GitHub; mayúsculas con tildes correctas.
- Saludo con nombre configurable.
- Primera versión del plugin (propuesta 3 del diseño), probada en el simulador y copiada al Kindle.
