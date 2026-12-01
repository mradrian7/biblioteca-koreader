dofile(arg[3] .. "/simulador.lua")

local errores = 0
local function fallo(msg) errores = errores + 1; io.stderr:write("ERROR: " .. msg .. "\n") end

-- Biblioteca de prueba ---------------------------------------------------------------------
local ahora = os.time()
local libros = {
    { "Ciencia ficción/Orson Scott Card/Orson Scott Card - El juego de Ender.epub", 900000 },
    { "Ciencia ficción/Ray Bradbury/Ray Bradbury - Fahrenheit 451.epub", 300000 },
    { "Ciencia ficción/George Orwell - 1984 (English).pdf", 2000000 },
    { "Espiritualidad y religión/San Josemaría Escrivá - Camino.epub", 200000 },
    { "Psicología y desarrollo personal/Daniel Kahneman - Thinking, Fast and Slow.epub", 1500000 },
    { "Diseño, arte y ciencias/Giorgia Lupi y Stefanie Posavec - Dear Data.epub", 5000000 },
    { "Historia, crónica y memorias/Annie Jacobsen/Annie Jacobsen - The Pentagon's Brain.epub", 1200000 },
    { "Novela y cuento/Carlos Ruiz Zafón/Carlos Ruiz Zafón - La sombra del viento.epub", 800000 },
    { "Novela y cuento/Jorge Luis Borges - El Aleph.epub", 250000 },
    { "Juvenil/Libro juvenil con un título muy pero muy largo para ver cómo se corta en pantalla.epub", 400000 },
    { "suelto sin autor.epub", 100000 },
}
for i = 1, 30 do table.insert(libros, { "Novela y cuento/Autor " .. i .. " - Novela número " .. i .. ".epub", 500000 + i }) end
for i, l in ipairs(libros) do
    AGREGAR_ARCHIVO("/mnt/us/Libros/" .. l[1], l[2], ahora - i * 86400)
end
-- archivos que no son libros y carpetas .sdr
AGREGAR_ARCHIVO("/mnt/us/Libros/Novela y cuento/notas.txt", 10, ahora)
AGREGAR_ARCHIVO("/mnt/us/Libros/Ciencia ficción/Orson Scott Card/Orson Scott Card - El juego de Ender.sdr/metadata.epub.lua", 10, ahora)

local ender = "/mnt/us/Libros/Ciencia ficción/Orson Scott Card/Orson Scott Card - El juego de Ender.epub"
local camino = "/mnt/us/Libros/Espiritualidad y religión/San Josemaría Escrivá - Camino.epub"
local pentagon = "/mnt/us/Libros/Historia, crónica y memorias/Annie Jacobsen/Annie Jacobsen - The Pentagon's Brain.epub"

local function anotaciones(n)
    local t = {}
    for i = 1, n do
        t[i] = { text = "Subrayado número " .. i .. " con algo de texto para ocupar más de una línea en la pantalla del Kindle.",
            drawer = "lighten", datetime = "2026-11-" .. string.format("%02d", (i % 28) + 1) .. " 10:00:0" .. (i % 10),
            pageno = i * 3, chapter = "Capítulo " .. i, note = (i % 4 == 0) and "una nota" or nil }
    end
    table.insert(t, { text = "marcador sin dibujo", datetime = "x" }) -- marcador: no cuenta
    return t
end

SIDECARS[ender] = { percent_finished = 0.41, summary = { status = "reading", rating = 5 }, doc_pages = 505,
    partial_md5_checksum = "abc123", doc_props = { description = "<p>La Tierra se ve amenazada por los insectores, una raza extraterrestre completamente ajena.</p>" },
    annotations = anotaciones(2) }
SIDECARS[camino] = { percent_finished = 0.64, summary = { status = "reading" }, doc_pages = 300,
    partial_md5_checksum = "def456", annotations = anotaciones(89) }
SIDECARS[pentagon] = { percent_finished = 1, summary = { status = "complete", rating = 4 }, doc_pages = 797 }

HISTORIAL[1] = { file = ender, time = ahora - 3600 }
HISTORIAL[2] = { file = camino, time = ahora - 2 * 86400 }
HISTORIAL[3] = { file = pentagon, time = ahora - 10 * 86400 }
HISTORIAL[4] = { file = "/mnt/us/borrado.epub", time = ahora - 20 * 86400 }

EDICION = { fecha = "2026-11-30", hora = "6:00", notas = {} }
for i = 1, 12 do
    EDICION.notas[i] = { seccion = "Sección " .. i, fuente = "Fuente " .. (i % 3), titular = "Titular de la nota " .. i .. " que puede ocupar varias líneas en la portada del periódico",
        bajada = "Bajada de la nota " .. i, cuerpo = string.rep("palabra ", 600), hora = "5:" .. (10 + i) }
end

-- Recorrido ----------------------------------------------------------------------------------
local Pantalla = require("bib_pantalla")
_G.NOTICIAS_SYNC = 0
local ui = { filesearcher = { onShowFileSearch = function() end },
    newsdownloader = { lazyInitialization = function() end,
        loadConfigAndProcessFeeds = function() NOTICIAS_SYNC = NOTICIAS_SYNC + 1 end,
        viewFeedList = function() NOTICIAS_SYNC = NOTICIAS_SYNC + 10 end },
    history = { onShowHist = function() table.insert(PULSADOS, "historial") end },
    menu = { onShowMenu = function() table.insert(PULSADOS, "menu koreader") end,
        exitOrRestart = function() table.insert(PULSADOS, "cerrar koreader") end } }
local P = Pantalla:new{ ui = ui }

local function recorrer(w, f, prof)
    prof = prof or 0
    if type(w) ~= "table" or prof > 60 then return end
    f(w)
    for _, h in ipairs(w) do recorrer(h, f, prof + 1) end
end

local function pintar(nombre)
    local ok, err = pcall(function() P[1]:paintTo(BB_FALSO(), 0, 0) end)
    if not ok then fallo(nombre .. " al pintar: " .. tostring(err)) end
end

local function probar_vista(vista, params, nombre)
    P.vista = vista
    local e = P:est_de(vista)
    for k, v in pairs(params or {}) do e[k] = v end
    local ok, err = pcall(P.construir, P)
    if not ok then fallo(nombre .. " al construir: " .. tostring(err)); return end
    -- si construir capturó un error, la vista muestra el mensaje de error
    local texto_error = false
    recorrer(P[1], function(w) if w.text == "No se pudo mostrar esta pantalla." then texto_error = true end end)
    if texto_error then
        local detalle
        recorrer(P[1], function(w) if w.text and w.text:match("%.lua:%d+") then detalle = w.text end end)
        fallo(nombre .. ": la vista falló: " .. tostring(detalle))
        return
    end
    pintar(nombre)
    -- tocar cada zona
    local zonas = {}
    recorrer(P[1], function(w) if w.al_tocar or w.al_mantener then table.insert(zonas, w) end end)
    for i, z in ipairs(zonas) do
        for _, f in ipairs({ z.al_tocar, z.al_mantener }) do
            P.vista = vista
            for k, v in pairs(params or {}) do e[k] = v end
            local ok2, err2 = pcall(f)
            if not ok2 then fallo(nombre .. " al tocar zona " .. i .. ": " .. tostring(err2)) end
            if P[1] then pintar(nombre .. " tras tocar zona " .. i) end
        end
    end
    print(string.format("ok  %-28s zonas: %d", nombre, #zonas))
end

local casos = {
    { "inicio", { pagina = 1 }, "Inicio 1" },
    { "inicio", { pagina = 2 }, "Inicio 2" },
    { "libros", { pagina = 1, modo = "lista" }, "Libros lista" },
    { "libros", { pagina = 2, modo = "lista", orden = "titulo" }, "Libros lista p2 título" },
    { "libros", { pagina = 1, modo = "mosaico" }, "Libros mosaico" },
    { "libros", { pagina = 1, modo = "lista", genero = "Ciencia ficción", estado = "leyendo" }, "Libros filtrados" },
    { "libros", { pagina = 1, modo = "lista", genero = "Juvenil", estado = "terminado" }, "Libros sin resultado" },
    { "filtro", {}, "Filtro" },
    { "libro", { ruta = camino, pagina = 1 }, "Libro Camino" },
    { "libro", { ruta = camino, pagina = 30 }, "Libro Camino última" },
    { "libro", { ruta = "/mnt/us/Libros/suelto sin autor.epub", pagina = 1 }, "Libro sin datos" },
    { "notas", { pagina = 1 }, "Notas" },
    { "sorpresa", {}, "Sorpréndeme" },
    { "sorpresa", { filtros = { corto = true, ficcion = true, sin_empezar = true }, ruta = false, sin_resultado = false }, "Sorpréndeme filtros" },
    { "diario", { pagina = 1 }, "Diario portada" },
    { "diario", { pagina = 3 }, "Diario página 3" },
    { "rss", { pagina = 1 }, "RSS vacío" },
}
for _, c in ipairs(casos) do probar_vista(c[1], c[2], c[3]) end

-- RSS con noticias descargadas
for i = 1, 9 do
    AGREGAR_ARCHIVO(string.format("/datos/news/Fuente %d/26-11-%02d_06-%02d_Titular de la noticia número %d con texto largo.epub", i % 3, 20 + i, i, i), 1000, ahora - i * 3600)
end
AGREGAR_ARCHIVO("/datos/news/Otra/sin fecha.epub", 1000, ahora)
require("bib_datos").olvidar()
probar_vista("rss", { pagina = 1 }, "RSS noticias")
probar_vista("rss", { pagina = 2 }, "RSS página 2")
probar_vista("inicio", { pagina = 1 }, "Inicio con RSS")
if #require("bib_datos").rss_noticias() ~= 10 then fallo("RSS: se esperaban 10 noticias, hay " .. #require("bib_datos").rss_noticias()) end
-- RSS con categorías (campos propios en feed_config.lua)
do
    local D = require("bib_datos")
    local original = D.rss_config
    D.rss_config = function()
        return {
            { "https://a/feed", categoria = "Venezuela", fuente = "El Pitazo", carpeta = "Fuente 1" },
            { "https://b/feed", categoria = "Mundo", fuente = "Al Jazeera", carpeta = "fuente 2" },
            { "https://c/feed", categoria = "Economía", fuente = "CNBC", carpeta = "No existe" },
            { "https://d/feed" },
        }, true
    end
    local cats = D.rss_categorias()
    if table.concat(cats, ",") ~= "Venezuela,Mundo,Economía" then fallo("RSS: categorías " .. table.concat(cats, ",")) end
    local n_ven, n_sin = 0, 0
    for _, n in ipairs(D.rss_noticias()) do
        if n.categoria == "Venezuela" then
            n_ven = n_ven + 1
            if n.fuente ~= "El Pitazo" then fallo("RSS: nombre de fuente " .. tostring(n.fuente)) end
        elseif not n.categoria then n_sin = n_sin + 1 end
    end
    if n_ven ~= 3 or n_sin ~= 4 then fallo("RSS: reparto por categoría " .. n_ven .. "/" .. n_sin) end
    probar_vista("rss", { pagina = 1 }, "RSS categorías: Todas")
    probar_vista("rss", { pagina = 1, categoria = "Venezuela" }, "RSS categorías: Venezuela")
    probar_vista("rss", { pagina = 1, categoria = "Economía" }, "RSS categoría vacía")
    probar_vista("rss", { pagina = 1, categoria = "Borrada" }, "RSS categoría que ya no existe")
    D.rss_config = original
end
if NOTICIAS_SYNC < 11 or NOTICIAS_SYNC % 10 == 0 then fallo("RSS: actualizar/fuentes no llamaron a News downloader (" .. NOTICIAS_SYNC .. ")") end

-- botón ☰
LLAMADAS.ultimo = nil
local okmenu, errmenu = pcall(P.mostrar_menu, P)
if not okmenu then fallo("menú ☰: " .. tostring(errmenu)) end
local dmenu = LLAMADAS.ultimo
if not (dmenu and dmenu.buttons and #dmenu.buttons == 4) then fallo("menú ☰: se esperaban 4 opciones")
else
    local antes = #PULSADOS
    for _, f in ipairs(dmenu.buttons) do f[1].callback() end
    print("ok  menú ☰: " .. dmenu.buttons[1][1].text .. ", " .. dmenu.buttons[2][1].text .. ", " .. dmenu.buttons[3][1].text .. ", " .. dmenu.buttons[4][1].text .. " (" .. (#PULSADOS - antes) .. " acciones)")
end

-- menú de pulsación larga sobre un libro
local D = require("bib_datos")
for _, ruta in ipairs({ ender, "/mnt/us/Libros/suelto sin autor.epub" }) do
    local libro = D.libro(ruta)
    LLAMADAS.ultimo = nil
    local okm, errm = pcall(P.menu_libro, P, libro)
    if not okm then fallo("menú de libro: " .. tostring(errm)) end
    local dlg = LLAMADAS.ultimo
    if not (dlg and dlg.buttons) then fallo("menú de libro no se mostró para " .. ruta)
    else
        local textos = {}
        for _, fila in ipairs(dlg.buttons) do
            for _, b in ipairs(fila) do
                table.insert(textos, b.text)
                if b.enabled ~= false and b.callback then
                    local okb, errb = pcall(b.callback)
                    if not okb then fallo("botón " .. b.text .. ": " .. tostring(errb)) end
                end
            end
        end
        print("ok  menú: " .. dlg.title .. " → " .. table.concat(textos, ", "))
    end
end
-- la pulsación larga de la lista abre el menú
P.vista = "libros"; local elm = P:est_de("libros"); elm.modo = "lista"; elm.genero = nil; elm.estado = "todos"; elm.pagina = 1; P:construir()
local llamado = false
local original = P.menu_libro
P.menu_libro = function() llamado = true end
recorrer(P[1], function(w) if w.al_mantener and not llamado then w.al_mantener() end end)
P.menu_libro = original
if not llamado then fallo("la pulsación larga en la lista no abre el menú") end

-- paginación por gestos
P.vista = "libros"; local el = P:est_de("libros"); el.pagina = 1; el.genero = nil; el.estado = "todos"
P:onDeslizarBib(nil, { direction = "west", pos = { x = 500, y = 700 } })
if P:est_de("libros").pagina ~= 2 then fallo("deslizar no pasó de página") end

-- sin periódico ni historial
EDICION = nil
for k in pairs(HISTORIAL) do HISTORIAL[k] = nil end
require("bib_datos").olvidar()
probar_vista("diario", { pagina = 1 }, "Diario sin edición")
probar_vista("inicio", { pagina = 1, sorpresa = false }, "Inicio sin historial")
probar_vista("notas", { pagina = 1 }, "Notas vacías")

-- main.lua
local Biblioteca = require("main")
local menu = {}
local ok, err = pcall(function()
    Pantalla.instancia = nil
    local b = Biblioteca:new{ ui = { menu = { registerToMainMenu = function() end }, document = nil } }
    b:addToMainMenu(menu)
    for _, item in ipairs(menu.biblioteca.sub_item_table) do
        if item.text_func then item.text_func() end
        if item.sub_item_table_func then item.sub_item_table_func() end
        if item.checked_func then item.checked_func() end
    end
end)
if not ok then fallo("main.lua: " .. tostring(err)) end
if not Pantalla.instancia then fallo("main.lua no abrió la pantalla al iniciar") end

print(string.format("\nPintadas: %d · libros abiertos en pruebas: %d · errores: %d", LLAMADAS.pintadas, #LLAMADAS.abiertos, errores))
os.exit(errores == 0 and 0 or 1)
