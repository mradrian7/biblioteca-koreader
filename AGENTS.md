# Instrucciones para agentes — Biblioteca (KOReader)

- Medidas en px del Kindle 11 (1072×1448, 300 ppp) con `U.px()`. Escala: texto mínimo 26 px (en las cifras, gráficos y leyendas de «Tu lectura» y en las fichas pequeñas del inicio se admite 22 px, porque no caben más grandes), normal 30–32, títulos 44–60, zonas táctiles 80–96 px. Textos de interfaz en español; los botones que vienen de KOReader quedan en el idioma de KOReader.
- Antes de copiar al Kindle o hacer commit: `luajit -bl` sobre cada `.lua` y `luajit pruebas/probar.lua` sin errores. Si agregas una vista, súmala a los casos de `probar.lua`.
- Para copiar al Kindle, KOReader debe estar cerrado; después ejecuta `dot_clean -m`.
- Bloqueo con PIN: nunca guardes el PIN en claro ni lo muestres; solo la huella con sal. No toques el PIN del plugin ScreenLock PIN (desactivado) que está en los ajustes del Kindle.
- Nunca guardes ni subas el token de Notion: lo escribe el usuario en el Kindle y vive solo en `koreader/settings/biblioteca.lua`.
- Usa las funciones de KOReader con `pcall` cuando puedan faltar según la versión instalada.
- Para revisar la distribución de una pantalla sin el Kindle: `luajit pruebas/vista_previa.lua` genera SVG aproximados (la letra real mide algo distinto; deja margen).
- Registra cada cambio en `docs/HISTORIAL.md` (lo más reciente primero). Commits en español.
