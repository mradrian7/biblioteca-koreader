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
AGREGAR_ARCHIVO("/ajustes/statistics.sqlite3", 1000, ahora) -- estadísticas de KOReader (simuladas)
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
SIDECARS[pentagon] = { percent_finished = 1, summary = { status = "complete", rating = 4, modified = os.date("%Y-%m") .. "-01" }, doc_pages = 797 }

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
-- Borrado sobre el disco virtual: las pruebas nunca tocan archivos de verdad.
_G.BORRADOS, _G.CARPETAS_BORRADAS = {}, {}
-- Las noticias de prueba tienen fechas fijas de noviembre: sin borrado hasta la prueba del final.
G_reader_settings:saveSetting("biblioteca_rss_dias", 0)
require("bib_datos")._fs = {
    borrar_archivo = function(r) if not FS.files[r] then return nil end FS.files[r] = nil; table.insert(BORRADOS, r); return true end,
    borrar_carpeta_vacia = function(r) FS.dirs[r] = nil; table.insert(CARPETAS_BORRADAS, r); return true end,
}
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
if #require("bib_datos").rss_noticias() ~= 10 and #require("bib_datos").rss_noticias() ~= 22 then fallo("RSS: se esperaban 10 noticias, hay " .. #require("bib_datos").rss_noticias()) end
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
    D.olvidar() -- la lista de noticias se guarda en memoria: hay que olvidarla al cambiar la config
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
    probar_vista("rss", { pagina = 1, fuente = "El Pitazo" }, "RSS fuente: El Pitazo")
    probar_vista("rss", { pagina = 1, categoria = "Venezuela", fuente = "El Pitazo" }, "RSS categoría + fuente")
    probar_vista("rss", { pagina = 1, categoria = "Mundo", fuente = "El Pitazo" }, "RSS fuente que no es de la categoría")
    probar_vista("rss", { pagina = 1, fuente = "Ya no existe" }, "RSS fuente que ya no existe")
    -- (probar_vista toca todos los botones, que cambian el estado: aquí se mira sin tocar)
    for _, caso in ipairs({ { "Mundo", "El Pitazo" }, { nil, "Ya no existe" } }) do
        local e = P:est_de("rss")
        e.pagina, e.categoria, e.fuente = 1, caso[1], caso[2]
        P.vista = "rss"
        P:construir()
        if e.fuente ~= nil then fallo("la fuente «" .. caso[2] .. "» debía quitarse") end
    end
    do
        local e = P:est_de("rss")
        e.pagina, e.categoria, e.fuente = 1, nil, "El Pitazo"
        P:construir()
        if e.fuente ~= "El Pitazo" then fallo("la fuente El Pitazo no debía quitarse") end
        e.fuente = nil
    end
    -- titulares reales de dos líneas: no debe pasarse de alto
    for i = 1, 12 do
        AGREGAR_ARCHIVO(string.format("/datos/news/Fuente 1/26-11-%02d_08-%02d_Zelenski felicitó a Feijóo por su victoria electoral en España y acordaron reunirse próximamente %d.epub", 10 + i, i, i), 1000, ahora)
    end
    D.olvidar()
    probar_vista("rss", { pagina = 1 }, "RSS titulares largos")
    probar_vista("rss", { pagina = 2, categoria = "Venezuela" }, "RSS titulares largos, Venezuela p2")
    D.rss_config = original
    D.olvidar()
end
if NOTICIAS_SYNC < 11 or NOTICIAS_SYNC % 10 == 0 then fallo("RSS: actualizar/fuentes no llamaron a News downloader (" .. NOTICIAS_SYNC .. ")") end

-- botón ☰
LLAMADAS.ultimo = nil
local okmenu, errmenu = pcall(P.mostrar_menu, P)
if not okmenu then fallo("menú ☰: " .. tostring(errmenu)) end
local dmenu = LLAMADAS.ultimo
if not (dmenu and dmenu.buttons and #dmenu.buttons == 7) then fallo("menú ☰: se esperaban 7 opciones (con el PIN y la meta)")
elseif not dmenu.buttons[2][1].text:match("modo avión") then fallo("menú ☰: falta el modo avión")
else
    local antes = #PULSADOS
    for _, f in ipairs(dmenu.buttons) do f[1].callback() end
    print("ok  menú ☰: " .. dmenu.buttons[1][1].text .. ", " .. dmenu.buttons[2][1].text .. ", " .. dmenu.buttons[3][1].text .. ", " .. dmenu.buttons[4][1].text .. ", " .. dmenu.buttons[5][1].text .. " (" .. (#PULSADOS - antes) .. " acciones)")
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

-- Las noticias nunca salen en «Seguir leyendo»
do
    local Dn = require("bib_datos")
    local okn, errn = pcall(function()
        local libro = Dn.libros()[1]
        if not libro then error("no hay libros en la prueba") end
        table.insert(HISTORIAL, 1, { file = libro.ruta, time = os.time() })
        Dn.olvidar()
        local antes = Dn.leyendo_ahora()
        if not antes then table.remove(HISTORIAL, 1) error("no hay libro en curso para la prueba") end
        local noticia = "/datos/news/Fuente 1/26-11-11_08-01_Zelenski felicitó a Feijóo por su victoria electoral en España y acordaron reunirse próximamente 1.epub"
        table.insert(HISTORIAL, 1, { file = noticia, time = os.time() + 60 })
        Dn.olvidar()
        local despues = Dn.leyendo_ahora()
        table.remove(HISTORIAL, 1)
        table.remove(HISTORIAL, 1)
        Dn.olvidar()
        if not despues or despues.ruta ~= antes.ruta then error("la noticia desplazó al libro en curso") end
        if Dn.es_noticia(antes.ruta) then error("el libro en curso parece una noticia") end
        probar_vista("inicio", { pagina = 1 }, "Inicio con una noticia recién abierta")
    end)
    if okn then print("ok  las noticias no salen en «Seguir leyendo»") else fallo("seguir leyendo: " .. tostring(errn)) end
end

-- Volver al RSS desde una noticia
do
    local Dv = require("bib_datos")
    local conf_original = Dv.rss_config
    Dv.rss_config = function() return { { "https://a/feed", categoria = "Venezuela", carpeta = "Fuente 1" } }, true end
    Dv.olvidar()
    local okv, errv = pcall(function()
        Pantalla.instancia = nil
        Pantalla.regreso = nil
        local P1 = Pantalla:new{ ui = { filesearcher = {} } }
        P1:ir("rss", { pagina = 2, categoria = "Venezuela" })
        P1:abrir_libro({ ruta = "/datos/news/Fuente 1/x.epub", regresar = true })
        if not (Pantalla.regreso and Pantalla.regreso.vista == "rss") then error("no guardó el regreso") end
        P1:onCloseWidget()
        local P2 = Pantalla:new{ ui = { filesearcher = {} } }
        if P2.vista ~= "rss" or P2:est_de("rss").categoria ~= "Venezuela" or P2:est_de("rss").pagina ~= 2 then
            error("no volvió a RSS · Venezuela · página 2 (" .. tostring(P2.vista) .. ")")
        end
        if Pantalla.regreso then error("el regreso no se borró") end
        P2[1]:paintTo(BB_FALSO(), 0, 0)
        P2:onCloseWidget()
    end)
    Dv.rss_config = conf_original
    Dv.olvidar()
    if okv then print("ok  volver de una noticia a RSS · Venezuela · página 2") else fallo("volver al RSS: " .. tostring(errv)) end

    -- botón «‹ RSS» en el lector
    local okb, errb = pcall(function()
        local Volver = require("bib_volver")
        if not Volver.es_noticia("/datos/news/El Pitazo/26-12-01_08-00_Algo.epub") then error("no reconoce una noticia") end
        if Volver.es_noticia("/mnt/us/Libros/Novela/libro.epub") then error("confunde un libro con una noticia") end
        local modulos, zonas, a_inicio = {}, {}, 0
        local ui = {
            document = { file = "/datos/news/El Pitazo/26-12-01_08-00_Algo.epub" },
            menu = { registerToMainMenu = function() end },
            view = { registerViewModule = function(_, nombre, w) modulos[nombre] = w end },
            registerTouchZones = function(_, z) for _, zz in ipairs(z) do table.insert(zonas, zz) end end,
            onHome = function() a_inicio = a_inicio + 1 end,
        }
        Pantalla.regreso = nil
        local b = Biblioteca:new{ ui = ui }
        b:onReaderReady()
        local capa = modulos[Volver.ID]
        if not capa then error("no se registró el botón en la vista") end
        capa:paintTo(BB_FALSO(), 0, 0)
        local z = zonas[1]
        if not (z and z.ges == "tap" and z.screen_zone.ratio_w > 0 and z.screen_zone.ratio_w < 0.3) then error("zona de toque rara") end
        z.handler({})
        if a_inicio ~= 1 then error("tocar no cerró la noticia") end
        if not (Pantalla.regreso and Pantalla.regreso.vista == "rss") then error("tocar no preparó el regreso al RSS") end
        Pantalla.regreso = nil
        -- en un libro normal no hay botón
        local modulos2 = {}
        ui.document = { file = "/mnt/us/Libros/Novela/libro.epub" }
        ui.view = { registerViewModule = function(_, n, w) modulos2[n] = w end }
        Biblioteca:new{ ui = ui }:onReaderReady()
        if next(modulos2) then error("puso el botón en un libro") end
    end)
    if okb then print("ok  botón «‹ RSS» en el lector (solo en noticias)") else fallo("botón RSS: " .. tostring(errb)) end
end

-- RSS: la lista se guarda en memoria y las noticias viejas se borran al actualizar
do
    local Dl = require("bib_datos")
    local okl, errl = pcall(function()
        -- memoria: sin D.olvidar() no se vuelve a recorrer la carpeta
        Dl.olvidar()
        local antes = #Dl.rss_noticias()
        AGREGAR_ARCHIVO("/datos/news/Memoria/26-12-01_09-00_Nueva.epub", 1000, os.time())
        if #Dl.rss_noticias() ~= antes then error("volvió a recorrer la carpeta sin olvidar") end
        Dl.olvidar()
        if #Dl.rss_noticias() ~= antes + 1 then error("tras olvidar no ve la noticia nueva") end

        local function nombre(t, titulo) return os.date("%y-%m-%d_%H-%M_", t) .. titulo .. ".epub" end
        local hace10, hace1 = os.time() - 10 * 86400, os.time() - 86400
        local vieja = "/datos/news/Vieja Fuente/" .. nombre(hace10, "Noticia vieja")
        local vieja_sin_fecha = "/datos/news/Otra Vieja/sin fecha vieja.epub"
        local reciente = "/datos/news/Vieja Fuente2/" .. nombre(hace1, "Noticia de ayer")
        AGREGAR_ARCHIVO(vieja, 1000, os.time())
        AGREGAR_ARCHIVO(vieja_sin_fecha, 1000, hace10)
        AGREGAR_ARCHIVO(reciente, 1000, os.time())
        AGREGAR_ARCHIVO("/datos/news/feed_config.lua", 100, hace10)
        AGREGAR_ARCHIVO("/mnt/us/Libros/Viejo/libro viejo.epub", 1000, hace10)
        table.insert(HISTORIAL, { file = vieja, time = hace10 })

        BORRADOS, CARPETAS_BORRADAS = {}, {}
        local borrados, carpetas_borradas = BORRADOS, CARPETAS_BORRADAS
        Dl.olvidar()
        local esperadas = 0
        for _, n in ipairs(Dl.rss_noticias()) do if n.fecha < os.time() - 3 * 86400 then esperadas = esperadas + 1 end end

        -- con «nunca» no se borra nada
        G_reader_settings:saveSetting("biblioteca_rss_dias", 0)
        if Dl.rss_limpiar() ~= 0 or #borrados ~= 0 then error("con 0 días borró algo") end
        G_reader_settings:saveSetting("biblioteca_rss_dias", nil)

        local n = Dl.rss_limpiar()
        if n ~= esperadas or #borrados ~= esperadas then error("borró " .. n .. ", se esperaban " .. esperadas) end
        if FS.files[vieja] or FS.files[vieja_sin_fecha] then error("no borró las noticias viejas") end
        if not FS.files[reciente] then error("borró una noticia de ayer") end
        if not FS.files["/datos/news/feed_config.lua"] then error("borró feed_config.lua") end
        if not FS.files["/mnt/us/Libros/Viejo/libro viejo.epub"] then error("borró un libro") end
        for _, r in ipairs(borrados) do if r:sub(1, 11) ~= "/datos/news" or not r:match("%.epub$") then error("borró algo fuera de las noticias: " .. r) end end
        for _, h in ipairs(HISTORIAL) do if h.file == vieja then error("la noticia borrada sigue en el historial") end end
        local quitada = false
        for _, c in ipairs(carpetas_borradas) do
            if c == "/datos/news" then error("borró la carpeta de noticias") end
            if c == "/datos/news/Vieja Fuente" then quitada = true end
        end
        if not quitada then error("no quitó la carpeta de fuente vacía") end
        if FS.dirs["/datos/news/Vieja Fuente2"] == nil then error("quitó una carpeta con noticias") end
        for _, x in ipairs(Dl.rss_noticias()) do if x.fecha < os.time() - 3 * 86400 then error("quedó una noticia vieja en la lista") end end
        print(string.format("ok  RSS: borradas %d noticias viejas, carpetas vacías quitadas: %d", n, #carpetas_borradas))
        probar_vista("rss", { pagina = 1 }, "RSS tras borrar las viejas")
    end)
    if not okl then fallo("borrar noticias viejas: " .. tostring(errl)) end
end

-- Frases: cambian al abrir y al tocar, sin repetir hasta pasar por todas
do
    local F = require("bib_frases")
    local n = #F.LISTA
    G_reader_settings:saveSetting("biblioteca_frase_pos", 0) -- inicio de una vuelta
    local vistas, primera = {}, F.del_dia().texto
    for _ = 1, n do
        local t = F.del_dia().texto
        if vistas[t] then fallo("frase repetida antes de pasar por todas: " .. t) end
        vistas[t] = true
        F.siguiente()
    end
    local antes = F.del_dia().texto
    Pantalla.regreso = nil
    local P2 = require("bib_pantalla"):new{ ui = P.ui }
    if F.del_dia().texto == antes then fallo("la frase no cambió al abrir la Biblioteca") end
    P2:onCloseWidget()
    Pantalla.instancia = P
    print("ok  frases: " .. n .. " sin repetir; cambia al abrir (primera: " .. primera:sub(1, 30) .. "…)")
end

-- Filtrar libros: sin barra de estado, géneros por cantidad o nombre, última fila sin recuadro
do
    local Dg = require("bib_datos")
    P.vista = "filtro"
    P:construir()
    if P._barra then fallo("Filtrar libros no debía tener barra de estado") end
    for _, modo in ipairs({ "cantidad", "nombre" }) do
        G_reader_settings:saveSetting("biblioteca_orden_generos", modo)
        local g = Dg.generos()
        for i = 2, #g do
            local a, b = g[i - 1], g[i]
            if modo == "nombre" and Dg.clave_orden(a.nombre) > Dg.clave_orden(b.nombre) then fallo("géneros mal ordenados por nombre: " .. a.nombre .. " / " .. b.nombre) end
            if modo == "cantidad" and a.cantidad < b.cantidad then fallo("géneros mal ordenados por cantidad") end
        end
        probar_vista("filtro", {}, "Filtrar libros por " .. modo)
    end
    G_reader_settings:saveSetting("biblioteca_orden_generos", nil)
    -- Las cantidades por género siguen al estado: suman lo mismo que el filtro.
    for _, est in ipairs({ "nuevo", "leyendo", "terminado" }) do
        local suma = 0
        for _, g in ipairs(Dg.generos(est)) do suma = suma + g.cantidad end
        local n = #Dg.filtrar({ estado = est })
        if suma ~= n then fallo("géneros en «" .. est .. "» suman " .. suma .. ", el filtro da " .. n) end
        probar_vista("filtro", { estado = est }, "Filtrar libros en " .. est .. " (" .. n .. ")")
    end
    if Dg.clave_orden("Ética") ~= "etica" then fallo("clave_orden no quita tildes") end
    print("ok  Filtrar libros: sin barra; géneros por cantidad y por nombre")
end

-- Portadas: cada vista usa una copia; liberar la vista no toca la portada del libro
do
    local liberada, copias = false, 0
    local original = {}
    function original:copy()
        copias = copias + 1
        return { free = function() end, getWidth = function() return 10 end, getHeight = function() return 15 end }
    end
    function original:free() liberada = true end
    local caja = require("bib_ui").portada({ titulo = "X", ruta = "/x.epub", portada_bb = original }, 100, 150)
    local img = caja[1]
    if copias ~= 1 or img.image == original or not img.image_disposable then
        fallo("la portada no usa una copia propia de la imagen")
    end
    if img.free then pcall(img.free, img) end
    if liberada then fallo("liberar la vista liberó la portada compartida del libro") end
    print("ok  portadas: cada vista dibuja una copia y no libera la del libro")
end

-- Barra de estado y modo avión ------------------------------------------------------
do
    local function textos_barra()
        local t = {}
        recorrer(P._barra, function(w) if w.text then table.insert(t, w.text) end end)
        return table.concat(t, " | ")
    end
    local function iconos_barra()
        local t = {}
        recorrer(P._barra, function(w) if w.tipo then table.insert(t, w.tipo) end end)
        return table.concat(t, " ")
    end
    for _, estado in ipairs({ "conectado", "encendido", "apagado" }) do
        SIM_WIFI = estado
        for _, vista in ipairs({ "inicio", "libros", "rss", "diario" }) do
            P.vista = vista
            P:construir()
            local txt, ico = textos_barra(), iconos_barra()
            if not txt:match("^[^|]+ de [^|]+ | 96 %% | %d+:%d%d") then fallo("barra en " .. vista .. ": " .. txt) end
            local esperado = estado == "apagado" and "sin_wifi bateria" or "wifi bateria"
            if ico ~= esperado then fallo("íconos de la barra (" .. estado .. "): " .. ico) end
        end
        pintar("barra " .. estado)
    end
    print("ok  barra de estado: " .. textos_barra())
    -- el reloj vuelve a pintar solo la barra
    P:actualizar_barra()
    -- modo avión desde el menú ☰
    SIM_WIFI = "conectado"
    P:modo_avion(true)
    if SIM_WIFI ~= "apagado" then fallo("modo avión no apagó el wifi") end
    P:modo_avion(false)
    if SIM_WIFI ~= "conectado" then fallo("quitar modo avión no encendió el wifi") end
    print("ok  modo avión: apagar y encender wifi")
end

-- Inicio rediseñado: datos de lectura, «Tu lectura», terminados y Prensa → RSS
do
    local D = require("bib_datos")
    local function textos()
        local t = {}
        recorrer(P[1], function(w) if w.text then table.insert(t, w.text) end end)
        return table.concat(t, " | ")
    end
    for i = #HISTORIAL, 1, -1 do HISTORIAL[i] = nil end
    HISTORIAL[1] = { file = ender, time = os.time() - 3600 }
    HISTORIAL[2] = { file = camino, time = os.time() - 2 * 86400 }
    D.olvidar()
    P.vista = "inicio"; P:est_de("inicio").pagina = 1; P:construir()
    local t1 = textos()
    for _, esperado in ipairs({ "HOY", "EN ESTE LIBRO", "RITMO", "RECIÉN AGREGADOS", "SORPRÉNDEME ›", "TAMBIÉN ESTÁS LEYENDO" }) do
        if not t1:find(esperado, 1, true) then fallo("inicio 1 sin «" .. esperado .. "»") end
    end
    if t1:find("FRASE DEL DÍA", 1, true) then fallo("inicio 1 todavía muestra el título «Frase del día»") end
    if t1:find("El Periódico", 1, true) then fallo("inicio 1 todavía muestra El Periódico") end
    if t1:find("| RSS |", 1, true) then fallo("inicio 1 todavía muestra la tarjeta del RSS") end
    if not t1:find("50 pág/h", 1, true) then fallo("ritmo del libro: se esperaban 50 pág/h en " .. t1) end
    P:est_de("inicio").pagina = 2; P:construir()
    local t2 = textos()
    for _, esperado in ipairs({ "HOY", "RACHA", "ESTA SEMANA", "ESTE MES", "RITMO", "ESTE AÑO", "TU SEMANA", "ACTIVIDAD",
        "TERMINADOS EN " .. os.date("%Y"), "PÁGINAS", "SUBRAYADOS", "sobre todo los jueves por la noche", "50 min/sesión" }) do
        if not t2:find(esperado, 1, true) then fallo("inicio 2 sin «" .. esperado .. "»") end
    end
    local det = D.lectura_detalle()
    if math.floor(det.por_dia[4]) ~= 600 then fallo("promedio del jueves: " .. tostring(det.por_dia[4])) end
    if det.franjas[2] ~= 1800 or det.franjas[4] ~= 6300 then fallo("franjas: " .. table.concat(det.franjas, ",")) end
    local ter = D.terminados()
    if ter.anio ~= 1 or ter.meses[tonumber(os.date("%m"))] ~= 1 then fallo("terminados: " .. ter.anio) end
    -- Prensa abre el RSS
    local prensa
    for _, s in ipairs(require("bib_ui").SECCIONES) do if s.texto == "Prensa" then prensa = s.id end end
    if prensa ~= "rss" then fallo("Prensa abre «" .. tostring(prensa) .. "», no el RSS") end
    -- sin estadísticas de KOReader
    FS.files["/ajustes/statistics.sqlite3"] = nil
    D._ritmo = nil
    probar_vista("inicio", { pagina = 1 }, "Inicio 1 sin estadísticas")
    probar_vista("inicio", { pagina = 2 }, "Inicio 2 sin estadísticas")
    AGREGAR_ARCHIVO("/ajustes/statistics.sqlite3", 1000, os.time())
    print("ok  inicio: datos de lectura, estadísticas, terminados y Prensa")
end

-- Bloqueo con PIN
do
    local Bl = require("bib_bloqueo")
    local function opciones_menu()
        local t = {}
        local original = P.elegir
        P.elegir = function(_, _, ops) t = ops end
        P:mostrar_menu()
        P.elegir = original
        local nombres = {}
        for _, o in ipairs(t) do nombres[o.texto] = o end
        return nombres
    end
    local function teclear(t, pin)
        -- toca las teclas de verdad: busca la que tiene ese texto y la pulsa
        for d in pin:gmatch(".") do
            local tocada = false
            recorrer(t[1], function(w)
                if not tocada and w.al_tocar and w[1] then
                    recorrer(w[1], function(x) if x.text == d then tocada = true end end)
                    if tocada then w.al_tocar() end
                end
            end)
            if not tocada then fallo("bloqueo: no encontré la tecla " .. d) end
        end
    end
    local function pintar_teclado(t, nombre)
        local okp, errp = pcall(function() t:paintTo(BB_FALSO(), 0, 0) end)
        if not okp then fallo("bloqueo " .. nombre .. " al pintar: " .. tostring(errp)) end
    end
    if Bl.activo() then fallo("bloqueo activo sin PIN") end
    for _, v in ipairs({ { "1", false }, { "12", true }, { "123456", true }, { "1234567", false }, { "12a4", false } }) do
        if Bl.es_valido(v[1]) ~= v[2] then fallo("es_valido(" .. v[1] .. ")") end
    end
    local menu = opciones_menu()
    if not menu["Poner bloqueo con PIN"] then fallo("menú ☰ sin «Poner bloqueo con PIN»") end
    -- poner: PIN de 1 dígito rechazado, luego 4 dígitos dos veces
    menu["Poner bloqueo con PIN"].accion()
    local t = Bl.instancia
    if not t or t.modo ~= "nuevo" then fallo("poner PIN no abrió el teclado nuevo") end
    pintar_teclado(t, "nuevo")
    teclear(t, "7"); t:entrar()
    if Bl.activo() or t.primero then fallo("aceptó un PIN de 1 dígito") end
    teclear(t, "2580"); t:entrar()
    teclear(t, "2581"); t:entrar()
    if Bl.activo() then fallo("guardó un PIN que no coincide") end
    teclear(t, "2580"); t:entrar()
    teclear(t, "2580"); t:entrar()
    if not Bl.activo() then fallo("no guardó el PIN") end
    if Bl.instancia then fallo("el teclado no se cerró al guardar") end
    local guardado = G_reader_settings:readSetting("biblioteca_pin")
    if type(guardado) ~= "table" or tostring(guardado.huella):find("2580", 1, true) or guardado.pin then
        fallo("el PIN se guardó a la vista")
    end
    if guardado.largo ~= 4 then fallo("no se guardó el largo del PIN") end
    -- máximo 6 dígitos al teclear (al poner un PIN nuevo, que no se comprueba solo)
    do
        local tn = Bl.Teclado:new{ modo = "nuevo" }
        teclear(tn, "12345678")
        if #tn.escrito ~= 6 then fallo("se pudieron escribir " .. #tn.escrito .. " dígitos") end
    end
    Bl.bloquear()
    t = Bl.instancia
    if not t or t.modo ~= "desbloquear" then fallo("bloquear no abrió el teclado") end
    pintar_teclado(t, "desbloquear")
    -- pantalla limpia: sin hora, título, puntos ni tecla de entrar
    recorrer(t[1], function(w)
        if w.text and not w.text:match("^%d$") and w.text ~= "‹" then fallo("al desbloquear se ve «" .. w.text .. "»") end
    end)
    -- 5 fallos (se comprueba solo al cuarto dígito): espera
    for _ = 1, 5 do teclear(t, "1111") end
    if #t.escrito ~= 0 then fallo("tras fallar quedaron dígitos escritos") end
    if Bl.espera() <= 0 or Bl.espera() > 30 then fallo("tras 5 fallos la espera es " .. Bl.espera()) end
    pintar_teclado(t, "en espera")
    teclear(t, "2580")
    if #t.escrito ~= 0 then fallo("en espera se pudo teclear") end
    -- pasa la espera: el PIN bueno abre solo, sin tecla de entrar
    G_reader_settings:saveSetting("biblioteca_pin_espera", os.time() - 1)
    teclear(t, "2580")
    if Bl.instancia then fallo("el PIN correcto no desbloqueó") end
    -- PIN puesto sin largo guardado: sale «→» y al acertar se guarda el largo
    do
        local g = G_reader_settings:readSetting("biblioteca_pin")
        g.largo = nil
        G_reader_settings:saveSetting("biblioteca_pin", g)
        Bl.bloquear()
        local tv = Bl.instancia
        local flecha = false
        recorrer(tv[1], function(w) if w.text == "→" then flecha = true end end)
        if not flecha then fallo("sin largo guardado falta la tecla «→»") end
        teclear(tv, "2580"); tv:entrar()
        if Bl.instancia then fallo("con «→» no desbloqueó") end
        if G_reader_settings:readSetting("biblioteca_pin").largo ~= 4 then fallo("no guardó el largo al acertar") end
    end
    if G_reader_settings:readSetting("biblioteca_pin_fallos") then fallo("los fallos no se borraron al acertar") end
    -- segunda tanda: 60 s
    G_reader_settings:saveSetting("biblioteca_pin_fallos", 5)
    Bl.comprobar("0000"); Bl.comprobar("0000"); Bl.comprobar("0000"); Bl.comprobar("0000"); Bl.comprobar("0000")
    if Bl.espera() <= 30 or Bl.espera() > 60 then fallo("la segunda tanda debía esperar 60 s: " .. Bl.espera()) end
    G_reader_settings:delSetting("biblioteca_pin_espera"); G_reader_settings:delSetting("biblioteca_pin_fallos")
    -- despertar: main.lua pone el teclado
    Biblioteca.onResume({})
    if not Bl.instancia then fallo("al despertar no se pidió el PIN") end
    Bl.instancia:cerrar()
    -- cambiar
    menu = opciones_menu()
    if not (menu["Cambiar PIN"] and menu["Quitar bloqueo con PIN"]) then fallo("menú ☰ sin cambiar/quitar PIN") end
    menu["Cambiar PIN"].accion()
    t = Bl.instancia
    pintar_teclado(t, "verificar")
    teclear(t, "2580")
    t = Bl.instancia
    if not t or t.modo ~= "nuevo" then fallo("cambiar PIN no pidió el nuevo") end
    teclear(t, "46"); t:entrar(); teclear(t, "46"); t:entrar()
    if Bl.comprobar("2580") or not Bl.comprobar("46") then fallo("el PIN no cambió") end
    -- quitar (con Cancelar primero)
    opciones_menu()["Quitar bloqueo con PIN"].accion()
    Bl.instancia:cerrar()
    if not Bl.activo() then fallo("cancelar quitó el PIN") end
    opciones_menu()["Quitar bloqueo con PIN"].accion()
    t = Bl.instancia
    teclear(t, "46")
    if Bl.activo() then fallo("no se quitó el PIN") end
    Biblioteca.onResume({})
    if Bl.instancia then fallo("sin PIN se pidió el PIN al despertar") end
    print("ok  bloqueo con PIN: poner, teclear, esperar, desbloquear, cambiar y quitar")
end

print(string.format("\nPintadas: %d · libros abiertos en pruebas: %d · errores: %d", LLAMADAS.pintadas, #LLAMADAS.abiertos, errores))
os.exit(errores == 0 and 0 or 1)
