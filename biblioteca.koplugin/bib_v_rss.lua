--[[
RSS: noticias descargadas por el plugin «News downloader» de KOReader.
Las fuentes se configuran con «Fuentes» (la lista de feeds de KOReader) y
«Actualizar» descarga lo nuevo (necesita wifi). Cada noticia es un EPUB;
tocarla la abre en KOReader.
]]

local D = require("bib_datos")
local U = require("bib_ui")

local V = {}

local POR_PAGINA = 6

function V.paginas()
    return math.max(1, math.ceil(#D.rss_noticias() / POR_PAGINA))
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
            P:reconstruir("full")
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

local function fila(P, n, ultima)
    local iw = P.CW - U.px(60)
    local contenido = U.extremos(U.columna({
        U.etiqueta(n.fuente),
        U.hueco_v(8),
        U.parrafo(n.titulo, "serif_neg", 34, iw, { lineas_max = 2, interlineado = 0.1 }),
        U.hueco_v(6),
        U.linea(D.hace(n.fecha), "sans", 26, { color = U.GRIS_TEXTO }),
    }), U.icono("derecha", 36), P.CW)
    local caja = U.caja({ ancho = P.CW, relleno = { 20, 0, 20, 0 },
        lados = (not ultima) and { abajo = true } or nil, borde = (not ultima) and U.px(3) or 0 }, contenido)
    return U.tocable(caja, function() P:abrir_libro({ ruta = n.ruta }) end)
end

function V.construir(P, e)
    e.pagina = e.pagina or 1
    local noticias = D.rss_noticias()
    local fuentes = D.rss_fuentes()

    local actualizar = U.boton("Actualizar", function() V.actualizar(P) end,
        { negro = true, icono = "otro", lado_icono = 28, alto = 80, tam = 30 })
    local editar = U.boton("Fuentes", function() V.fuentes(P) end, { alto = 80, tam = 30 })
    local datos = {}
    if fuentes then table.insert(datos, fuentes .. (fuentes == 1 and " fuente" or " fuentes")) end
    table.insert(datos, #noticias .. (#noticias == 1 and " noticia" or " noticias"))
    if noticias[1] then table.insert(datos, "última " .. D.hace(noticias[1].fecha)) end

    local arriba = {
        P:boton_volver("Volver"),
        U.extremos(U.linea("RSS", "serif_neg", 76), U.fila({ editar, U.hueco_h(14), actualizar }), P.CW),
        U.hueco_v(10),
        P:linea_doble(P.CW),
        U.caja({ ancho = P.CW, relleno = { 14, 0, 14, 0 }, lados = { abajo = true }, borde = U.px(3) },
            U.linea(table.concat(datos, " · "), "sans_neg", 28, { ancho_max = P.CW })),
    }
    local abajo = {}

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

    local total = math.max(1, math.ceil(#noticias / POR_PAGINA))
    if e.pagina > total then e.pagina = total end
    local desde = (e.pagina - 1) * POR_PAGINA + 1
    local hasta = math.min(#noticias, desde + POR_PAGINA - 1)
    for i = desde, hasta do
        table.insert(arriba, fila(P, noticias[i], i == hasta))
    end
    if total > 1 then
        table.insert(abajo, P:indicador("Página " .. e.pagina .. " de " .. total .. " · desliza para pasar"))
        table.insert(abajo, U.hueco_v(18))
    end
    table.insert(abajo, P:nav("diario"))
    return P:componer(arriba, abajo)
end

return V
