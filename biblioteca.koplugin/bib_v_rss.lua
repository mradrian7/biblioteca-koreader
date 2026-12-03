--[[
RSS: noticias descargadas por el plugin «News downloader» de KOReader.
Arriba, botones para filtrar por categoría (campo `categoria` de cada fuente)
y un desplegable para filtrar por fuente (solo las de la categoría elegida).
Las fuentes se configuran con «Fuentes» (la lista de feeds de KOReader) y
«Actualizar» descarga lo nuevo (necesita wifi). Cada noticia es un EPUB;
tocarla la abre en KOReader.
]]

local D = require("bib_datos")
local U = require("bib_ui")

local V = {}

local POR_PAGINA = 6
local POR_PAGINA_CON_CATEGORIAS = 5

--- Noticias de la categoría elegida (todas si no hay categoría).
local function de_categoria(e)
    local todas = D.rss_noticias()
    if not (e and e.categoria) then return todas end
    local res = {}
    for _, n in ipairs(todas) do
        if n.categoria == e.categoria then table.insert(res, n) end
    end
    return res
end

--- Noticias de la categoría y de la fuente elegidas.
local function filtradas(e)
    local lista = de_categoria(e)
    if not (e and e.fuente) then return lista end
    local res = {}
    for _, n in ipairs(lista) do
        if n.fuente == e.fuente then table.insert(res, n) end
    end
    return res
end

--- Fuentes con noticias en la categoría elegida: { { nombre, cantidad } }, por nombre.
local function fuentes_de(e)
    local cuenta, lista = {}, {}
    for _, n in ipairs(de_categoria(e)) do
        if not cuenta[n.fuente] then
            cuenta[n.fuente] = 0
            table.insert(lista, n.fuente)
        end
        cuenta[n.fuente] = cuenta[n.fuente] + 1
    end
    table.sort(lista, function(a, b) return a:lower() < b:lower() end)
    local res = {}
    for _, f in ipairs(lista) do table.insert(res, { nombre = f, cantidad = cuenta[f] }) end
    return res
end

--- Noticias por página: las que caben de verdad (se calcula al construir la vista,
--- con títulos de dos líneas como caso peor).
local function por_pagina(P)
    return (P and P._rss_por_pagina) or (#D.rss_categorias() > 0 and POR_PAGINA_CON_CATEGORIAS or POR_PAGINA)
end

function V.paginas(P, e)
    return math.max(1, math.ceil(#filtradas(e) / por_pagina(P)))
end

--- Desplegable de fuentes: «Todas las fuentes ▾» o el nombre de la elegida.
local function boton_fuente(P, e)
    return U.boton(e.fuente or "Todas las fuentes", function()
        local opciones = { { texto = "Todas las fuentes", marcada = e.fuente == nil, accion = function()
            e.fuente, e.pagina = nil, 1
            P:reconstruir("ui")
        end } }
        for _, f in ipairs(fuentes_de(e)) do
            table.insert(opciones, { texto = f.nombre .. " (" .. f.cantidad .. ")", marcada = e.fuente == f.nombre,
                accion = function()
                    e.fuente, e.pagina = f.nombre, 1
                    P:reconstruir("ui")
                end })
        end
        P:elegir(e.categoria and ("Fuentes de " .. e.categoria) or "Fuentes", opciones)
    end, { negro = e.fuente ~= nil, alto = 64, tam = 26, relleno_h = 22, icono = "abajo", lado_icono = 22 })
end

--- Botones de categoría y desplegable de fuente; pasan a una segunda línea si no caben.
local function categorias(P, e, cats)
    local opciones = {}
    if #cats > 0 then
        table.insert(opciones, { texto = "Todas", valor = nil })
        for _, c in ipairs(cats) do table.insert(opciones, { texto = c, valor = c }) end
    end
    local filas, actual, ancho = {}, {}, 0
    local hueco = U.px(12)
    local botones = {}
    for _, o in ipairs(opciones) do
        local activa = e.categoria == o.valor
        table.insert(botones, U.boton(o.texto, function()
            e.categoria = o.valor
            e.pagina = 1
            P:reconstruir("ui")
        end, { negro = activa, alto = 64, tam = 26, relleno_h = 22 }))
    end
    table.insert(botones, boton_fuente(P, e))
    for _, b in ipairs(botones) do
        local w = b:getSize().w
        if #actual > 0 and ancho + hueco + w > P.CW then
            table.insert(filas, U.fila(actual))
            actual, ancho = {}, 0
        end
        if #actual > 0 then
            table.insert(actual, U.hueco_h_px(hueco))
            ancho = ancho + hueco
        end
        table.insert(actual, b)
        ancho = ancho + w
    end
    if #actual > 0 then table.insert(filas, U.fila(actual)) end
    local col = {}
    for i, f in ipairs(filas) do
        if i > 1 then table.insert(col, U.hueco_v(12)) end
        table.insert(col, f)
    end
    return U.caja({ ancho = P.CW, relleno = { 18, 0, 18, 0 }, lados = { abajo = true }, borde = U.px(3) },
        U.columna(col))
end

--- Instancia del plugin News downloader, o nil si está desactivado.
--- KOReader guarda cada plugin con el nombre de su carpeta («newsdownloader»).
local function lector(P)
    local ui = P.ui or {}
    local nd = ui.newsdownloader or ui.news_downloader
    if not nd then
        local ok, PluginLoader = pcall(require, "pluginloader")
        if ok and PluginLoader.getPluginInstance then
            nd = PluginLoader:getPluginInstance("newsdownloader")
        end
    end
    if nd and nd.loadConfigAndProcessFeeds then
        if nd.lazyInitialization then pcall(nd.lazyInitialization, nd) end
        return nd
    end
end

function V.actualizar(P)
    local nd = lector(P)
    if not nd then
        P:mensaje("Activa el plugin «News downloader» de KOReader (Herramientas → Más herramientas → Plugins).")
        return
    end
    local NetworkMgr = require("ui/network/manager")
    local Trapper = require("ui/trapper")
    NetworkMgr:runWhenOnline(function()
        Trapper:wrap(function()
            nd:loadConfigAndProcessFeeds()
            -- News downloader no borra nada: aquí se van las noticias de más de N días.
            local ok, borradas = pcall(D.rss_limpiar)
            if not ok then
                require("logger").warn("Biblioteca: fallo al borrar noticias viejas", borradas)
                borradas = 0
            end
            D.olvidar()
            P:reconstruir("full")
            if borradas > 0 then
                P:mensaje(borradas .. (borradas == 1 and " noticia borrada" or " noticias borradas")
                    .. " por tener más de " .. D.rss_dias() .. (D.rss_dias() == 1 and " día." or " días."), 3)
            end
        end)
    end)
end

function V.fuentes(P)
    local nd = lector(P)
    if not nd then
        P:mensaje("Activa el plugin «News downloader» de KOReader (Herramientas → Más herramientas → Plugins).")
        return
    end
    local Trapper = require("ui/trapper")
    Trapper:wrap(function() nd:viewFeedList() end)
end

--- Línea «16 fuentes · 210 noticias · …» (siempre de una línea: mismo alto).
local function linea_datos(P, datos)
    return U.caja({ ancho = P.CW, relleno = { 14, 0, 14, 0 }, lados = { abajo = true }, borde = U.px(3) },
        U.linea(table.concat(datos, " · "), "sans_neg", 28, { ancho_max = P.CW }))
end

local function fila(P, n, ultima)
    local iw = P.CW - U.px(60)
    local contenido = U.extremos(U.columna({
        U.etiqueta(n.fuente),
        U.hueco_v(6),
        U.parrafo(n.titulo, "serif_neg", 34, iw, { lineas_max = 2, interlineado = 0.1 }),
        U.hueco_v(4),
        U.linea(n.publicada and D.dia_y_hora(n.fecha) or ("Descargada " .. D.hace(n.fecha)),
            "sans", 26, { color = U.GRIS_TEXTO }),
    }), U.icono("derecha", 36), P.CW)
    local caja = U.caja({ ancho = P.CW, relleno = { 14, 0, 14, 0 },
        lados = (not ultima) and { abajo = true } or nil, borde = (not ultima) and U.px(3) or 0 }, contenido)
    return U.tocable(caja, function() P:abrir_libro({ ruta = n.ruta, regresar = true }) end)
end

function V.construir(P, e)
    e.pagina = e.pagina or 1
    local cats = D.rss_categorias()
    if e.categoria then
        local existe = false
        for _, c in ipairs(cats) do if c == e.categoria then existe = true end end
        if not existe then e.categoria = nil end
    end
    if e.fuente then
        local existe = false
        for _, f in ipairs(fuentes_de(e)) do if f.nombre == e.fuente then existe = true end end
        if not existe then e.fuente = nil end
    end
    local noticias = filtradas(e)
    local fuentes = D.rss_fuentes()

    local actualizar = U.boton("Actualizar", function() V.actualizar(P) end,
        { negro = true, icono = "otro", lado_icono = 28, alto = 80, tam = 30 })
    local editar = U.boton("Fuentes", function() V.fuentes(P) end, { alto = 80, tam = 30 })
    local datos = {}
    if fuentes then table.insert(datos, fuentes .. (fuentes == 1 and " fuente" or " fuentes")) end
    table.insert(datos, #noticias .. (#noticias == 1 and " noticia" or " noticias")
        .. ((e.fuente or e.categoria) and (" en " .. (e.fuente or e.categoria)) or ""))
    if noticias[1] then table.insert(datos, "última " .. D.hace(noticias[1].fecha)) end

    local arriba = {
        P:barra_volver("Volver"),
        U.extremos(U.linea("RSS", "serif_neg", 76), U.fila({ editar, U.hueco_h(14), actualizar }), P.CW),
        U.hueco_v(10),
        P:linea_doble(P.CW),
        linea_datos(P, datos),
    }
    local i_datos = #arriba
    if #cats > 0 or #D.rss_noticias() > 0 then table.insert(arriba, categorias(P, e, cats)) end
    local abajo = {}

    if #noticias == 0 and (e.categoria or e.fuente) then
        table.insert(arriba, U.hueco_v(40))
        table.insert(arriba, U.parrafo("No hay noticias de " .. (e.fuente or e.categoria) .. ".", "serif_neg", 44, P.CW))
        table.insert(arriba, U.hueco_v(20))
        table.insert(arriba, U.parrafo("Toca «Actualizar» con el wifi encendido para descargar lo nuevo.",
            "sans", 30, P.CW, { color = U.GRIS_TEXTO }))
        table.insert(abajo, P:nav("diario"))
        return P:componer(arriba, abajo)
    end

    if #noticias == 0 then
        table.insert(arriba, U.hueco_v(40))
        table.insert(arriba, U.parrafo("Todavía no hay noticias descargadas.", "serif_neg", 44, P.CW))
        table.insert(arriba, U.hueco_v(20))
        table.insert(arriba, U.parrafo(
            "Toca «Fuentes» para añadir los RSS que quieras (medios, blogs, boletines) y luego «Actualizar» con el wifi encendido. Cada noticia se guarda en el Kindle para leerla sin conexión.",
            "sans", 30, P.CW, { color = U.GRIS_TEXTO }))
        table.insert(abajo, P:nav("diario"))
        return P:componer(arriba, abajo)
    end

    -- Cuántas filas caben entre la cabecera y la parte de abajo (indicador + barra),
    -- midiendo una fila de muestra con título de dos líneas.
    local alto_util = P.H - P.PAD_T - P.PAD_B
    local usado = 0
    for _, w in ipairs(arriba) do usado = usado + w:getSize().h end
    for _, w in ipairs({ P:nav("diario") }) do
        usado = usado + w:getSize().h
    end
    local muestra = fila(P, { fuente = "Muestra", fecha = os.time(), publicada = true,
        titulo = string.rep("Titular de muestra bastante largo ", 8) }, false)
    local alto_fila = math.max(1, muestra:getSize().h)
    if muestra.free then muestra:free() end
    P._rss_por_pagina = math.max(1, math.floor((alto_util - usado) / alto_fila))
    local n_pag = P._rss_por_pagina
    local total = math.max(1, math.ceil(#noticias / n_pag))
    if e.pagina > total then e.pagina = total end
    if total > 1 then
        -- la página va en la línea de datos (en lugar de un indicador abajo, para que quepa una noticia más)
        local con_pagina = {}
        for _, d in ipairs(datos) do if not d:match("^última") then table.insert(con_pagina, d) end end
        table.insert(con_pagina, "página " .. e.pagina .. " de " .. total)
        arriba[i_datos] = linea_datos(P, con_pagina)
    end
    local desde = (e.pagina - 1) * n_pag + 1
    local hasta = math.min(#noticias, desde + n_pag - 1)
    for i = desde, hasta do
        table.insert(arriba, fila(P, noticias[i], i == hasta))
    end
    table.insert(abajo, P:nav("diario"))
    return P:componer(arriba, abajo)
end

return V
