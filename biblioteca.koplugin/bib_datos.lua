--[[
Datos del plugin Biblioteca: libros de la carpeta, progreso, historial,
estadísticas de lectura, subrayados y la edición del periódico.
Todo se lee del propio Kindle; no hay servidor.
]]

local DataStorage = require("datastorage")
local DocSettings = require("docsettings")
local DocumentRegistry = require("document/documentregistry")
local ReadHistory = require("readhistory")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")

local D = {}

D.GENEROS_FICCION = {
    ["Novela y cuento"] = true,
    ["Ciencia ficción"] = true,
    ["Juvenil"] = true,
}

local SIN_GENERO = "Sin género"

-- Carpeta de libros ----------------------------------------------------------

function D.raiz()
    local guardada = G_reader_settings:readSetting("biblioteca_raiz")
    if guardada and lfs.attributes(guardada, "mode") == "directory" then return guardada end
    if lfs.attributes("/mnt/us/Libros", "mode") == "directory" then return "/mnt/us/Libros" end
    return G_reader_settings:readSetting("home_dir") or require("apps/filemanager/filemanagerutil").getDefaultDir()
end

--- Saca autor y título del nombre del archivo.
--- Normal: «Autor - Título.epub». Exportado de Calibre: «Título - Autor (58).epub»
--- (el número final es el id de Calibre; se quita y se invierte el orden).
local function autor_y_titulo(nombre)
    local base = nombre:gsub("%.[^.]+$", "")
    local sin_id = base:match("^(.-)%s*%(%d+%)$")
    if sin_id then
        local titulo, autor = sin_id:match("^(.-) %- (.+)$")
        if titulo and autor then return autor, titulo end
        base = sin_id
    end
    local autor, titulo = base:match("^(.-) %- (.+)$")
    if autor and titulo then return autor, titulo end
    return nil, base
end

local cache = { libros = nil, raiz = nil, por_ruta = {} }

--- Recorre la carpeta de libros. Devuelve la lista (cacheada hasta D.olvidar()).
function D.libros()
    local raiz = D.raiz()
    if cache.libros and cache.raiz == raiz then return cache.libros end
    local lista, por_ruta = {}, {}
    local function recorrer(dir, rel)
        local ok, iter, obj = pcall(lfs.dir, dir)
        if not ok then return end
        for nombre in iter, obj do
            if nombre:sub(1, 1) ~= "." then
                local ruta = dir .. "/" .. nombre
                local modo = lfs.attributes(ruta, "mode")
                if modo == "directory" then
                    if not nombre:match("%.sdr$") then
                        recorrer(ruta, rel and (rel .. "/" .. nombre) or nombre)
                    end
                elseif modo == "file" and DocumentRegistry:hasProvider(ruta) then
                    local autor, titulo = autor_y_titulo(nombre)
                    local genero = rel and rel:match("^([^/]+)") or SIN_GENERO
                    local libro = {
                        ruta = ruta,
                        nombre = nombre,
                        titulo = titulo,
                        autor = autor,
                        genero = genero,
                        mtime = lfs.attributes(ruta, "modification") or 0,
                        tam = lfs.attributes(ruta, "size") or 0,
                        ext = (nombre:match("%.([^.]+)$") or ""):lower(),
                    }
                    table.insert(lista, libro)
                    por_ruta[ruta] = libro
                end
            end
        end
    end
    recorrer(raiz, nil)
    cache.libros, cache.raiz, cache.por_ruta = lista, raiz, por_ruta
    return lista
end

--- Olvida lo cacheado (al abrir la pantalla, volver de un libro o actualizar el RSS).
function D.olvidar()
    cache.libros = nil
    cache.por_ruta = {}
    cache.rss_carpeta, cache.rss_conf, cache.rss_hay, cache.rss_noticias = nil, nil, nil, nil
end

--- Libro por ruta; sirve también para libros fuera de la carpeta (historial).
function D.libro(ruta)
    D.libros()
    local l = cache.por_ruta[ruta]
    if l then return l end
    if lfs.attributes(ruta, "mode") ~= "file" then return nil end
    local _, nombre = util.splitFilePathName(ruta)
    local autor, titulo = autor_y_titulo(nombre)
    l = {
        ruta = ruta, nombre = nombre, titulo = titulo, autor = autor, genero = SIN_GENERO,
        mtime = lfs.attributes(ruta, "modification") or 0, tam = lfs.attributes(ruta, "size") or 0,
        ext = (nombre:match("%.([^.]+)$") or ""):lower(),
    }
    cache.por_ruta[ruta] = l
    return l
end

-- Estado de lectura ------------------------------------------------------------

local function limpiar_autores(a)
    if type(a) ~= "string" then return nil end
    a = a:gsub("\n", ", "):gsub("^%s+", ""):gsub("%s+$", "")
    if a == "" then return nil end
    return a
end

--- Completa el libro con progreso, estado, estrellas, páginas y sinopsis.
function D.estado(libro)
    if libro._estado then return libro end
    libro._estado = true
    libro.estado = "nuevo"
    if DocSettings:hasSidecarFile(libro.ruta) then
        local ok, ds = pcall(DocSettings.open, DocSettings, libro.ruta)
        if ok and ds then
            libro.abierto = true
            libro.porcentaje = ds:readSetting("percent_finished") or 0
            local resumen = ds:readSetting("summary") or {}
            if resumen.status == "complete" then libro.estado = "terminado"
            elseif resumen.status == "abandoned" then libro.estado = "abandonado"
            else libro.estado = "leyendo" end
            libro.estrellas = resumen.rating
            libro.terminado_el = resumen.modified
            libro.paginas = ds:readSetting("doc_pages")
            libro.md5 = ds:readSetting("partial_md5_checksum")
            local props = ds:readSetting("doc_props") or {}
            libro.descripcion = props.description
            if not libro.autor then libro.autor = limpiar_autores(props.authors) end
            if (not libro.titulo or libro.titulo == "") and props.title then libro.titulo = props.title end
            local anotaciones = ds:readSetting("annotations")
            libro._anotaciones = type(anotaciones) == "table" and anotaciones or {}
        end
    end
    return libro
end

-- Metadatos y portadas del caché de KOReader (plugin «coverbrowser») ---------

local function gestor_portadas()
    local ok, BIM = pcall(require, "bookinfomanager")
    if ok and BIM then return BIM end
end

--- Añade portada_bb, sinopsis y páginas si KOReader ya las tiene en su caché.
-- Devuelve false si el libro aún no está en el caché.
function D.extra(libro, con_portada)
    local BIM = gestor_portadas()
    if not BIM then return true end
    if libro._extra and (libro.portada_bb or not con_portada) then return true end
    local ok, info = pcall(BIM.getBookInfo, BIM, libro.ruta, con_portada)
    if not ok or not info then return false end
    libro._extra = true
    if info.description and not libro.descripcion then libro.descripcion = info.description end
    if info.pages and not libro.paginas then libro.paginas = info.pages end
    if not libro.autor then libro.autor = limpiar_autores(info.authors) end
    if con_portada and info.cover_bb then libro.portada_bb = info.cover_bb end
    return true
end

--- Pide a KOReader extraer portadas y metadatos en segundo plano.
function D.extraer_portadas(libros, ancho, alto)
    local BIM = gestor_portadas()
    if not BIM or #libros == 0 then return false end
    local trabajos = {}
    for _, l in ipairs(libros) do
        table.insert(trabajos, { filepath = l.ruta, cover_specs = { max_cover_w = ancho, max_cover_h = alto } })
    end
    local ok = pcall(BIM.extractInBackground, BIM, trabajos)
    return ok
end

function D.extrayendo()
    local BIM = gestor_portadas()
    return BIM and BIM:isExtractingInBackground() or false
end

--- Sinopsis en texto plano de una línea.
function D.sinopsis(libro)
    local d = libro.descripcion
    if type(d) ~= "string" or d == "" then return nil end
    d = util.htmlToPlainTextIfHtml(d)
    d = d:gsub("%s+", " "):gsub("^%s+", "")
    if d == "" then return nil end
    return d
end

-- Historial ---------------------------------------------------------------------

--- ¿Es una noticia descargada por News downloader (está en su carpeta)?
function D.es_noticia(ruta)
    if type(ruta) ~= "string" then return false end
    local carpeta = D.rss_carpeta()
    return carpeta ~= "" and ruta:sub(1, #carpeta) == carpeta
end

--- Libros abiertos, del más reciente al más antiguo: { {libro=, cuando=} }
--- Las noticias del RSS no cuentan: nunca salen en «Seguir leyendo».
function D.historial(n)
    pcall(ReadHistory.reload, ReadHistory)
    local res = {}
    for _, item in ipairs(ReadHistory.hist or {}) do
        if item.file and not D.es_noticia(item.file) and lfs.attributes(item.file, "mode") == "file" then
            local l = D.libro(item.file)
            if l then
                l.ultima = item.time
                table.insert(res, { libro = l, cuando = item.time })
                if n and #res >= n then break end
            end
        end
    end
    return res
end

function D.leyendo_ahora()
    for _, h in ipairs(D.historial(10)) do
        D.estado(h.libro)
        if h.libro.estado ~= "terminado" then return h.libro end
    end
end

function D.recien_agregados(n)
    local copia = {}
    for _, l in ipairs(D.libros()) do table.insert(copia, l) end
    table.sort(copia, function(a, b) return a.mtime > b.mtime end)
    local res = {}
    for i = 1, math.min(n, #copia) do res[i] = copia[i] end
    return res
end

--- Géneros con su cantidad de libros. Con `estado` ("nuevo", "leyendo", "terminado")
--- solo cuenta los libros en ese estado (los géneros sin ninguno quedan con 0).
function D.generos(estado)
    local cuenta, orden = {}, {}
    local por_estado = estado and estado ~= "todos"
    for _, l in ipairs(D.libros()) do
        if not cuenta[l.genero] then
            cuenta[l.genero] = 0
            table.insert(orden, l.genero)
        end
        local suma = true
        if por_estado then
            D.estado(l)
            local e = l.estado == "abandonado" and "leyendo" or l.estado
            suma = (e == estado)
        end
        if suma then cuenta[l.genero] = cuenta[l.genero] + 1 end
    end
    local res = {}
    for _, g in ipairs(orden) do table.insert(res, { nombre = g, cantidad = cuenta[g] }) end
    local por_nombre = D.orden_generos() == "nombre"
    table.sort(res, function(a, b)
        local na, nb = D.clave_orden(a.nombre), D.clave_orden(b.nombre)
        if por_nombre then
            if na ~= nb then return na < nb end
            return a.cantidad > b.cantidad
        end
        if a.cantidad ~= b.cantidad then return a.cantidad > b.cantidad end
        return na < nb
    end)
    return res
end

--- Orden de la lista de géneros en «Filtrar libros»: "cantidad" (por defecto) o "nombre".
function D.orden_generos()
    return G_reader_settings:readSetting("biblioteca_orden_generos") == "nombre" and "nombre" or "cantidad"
end

local SIN_TILDE = {
    ["á"] = "a", ["é"] = "e", ["í"] = "i", ["ó"] = "o", ["ú"] = "u", ["ü"] = "u", ["ñ"] = "n~",
    ["Á"] = "a", ["É"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ú"] = "u", ["Ü"] = "u", ["Ñ"] = "n~",
}

--- Clave para ordenar alfabéticamente en español: sin mayúsculas ni tildes (la ñ va tras la n).
function D.clave_orden(texto)
    local t = tostring(texto or "")
    for con, sin in pairs(SIN_TILDE) do t = t:gsub(con, sin) end
    return t:lower()
end

function D.autores()
    local vistos, n = {}, 0
    for _, l in ipairs(D.libros()) do
        local a = l.autor or ""
        if a ~= "" and not vistos[a] then vistos[a] = true; n = n + 1 end
    end
    return n
end

-- Filtro y orden de la biblioteca ------------------------------------------------

D.ORDENES = {
    { id = "recientes", texto = "Recientes" },
    { id = "agregados", texto = "Agregados" },
    { id = "titulo", texto = "Título A–Z" },
    { id = "autor", texto = "Autor A–Z" },
}

local function sin_acentos(s)
    s = (s or ""):lower()
    local mapa = { ["á"] = "a", ["é"] = "e", ["í"] = "i", ["ó"] = "o", ["ú"] = "u", ["ü"] = "u", ["ñ"] = "n" }
    for k, v in pairs(mapa) do s = s:gsub(k, v) end
    return s
end

--- filtro = { genero = nil|nombre, estado = "todos"|"nuevo"|"leyendo"|"terminado" }
function D.filtrar(filtro, orden)
    filtro = filtro or {}
    local res = {}
    local necesita_estado = filtro.estado and filtro.estado ~= "todos"
    if orden == "recientes" then
        -- Marca la última lectura de cada libro.
        for _, h in ipairs(D.historial()) do h.libro.ultima = h.cuando end
    end
    for _, l in ipairs(D.libros()) do
        local pasa = (not filtro.genero) or l.genero == filtro.genero
        if pasa and necesita_estado then
            D.estado(l)
            local e = l.estado == "abandonado" and "leyendo" or l.estado
            pasa = (e == filtro.estado)
        end
        if pasa then table.insert(res, l) end
    end
    local cmp
    if orden == "titulo" then
        cmp = function(a, b) return sin_acentos(a.titulo) < sin_acentos(b.titulo) end
    elseif orden == "autor" then
        cmp = function(a, b)
            local x, y = sin_acentos(a.autor), sin_acentos(b.autor)
            if x ~= y then return x < y end
            return sin_acentos(a.titulo) < sin_acentos(b.titulo)
        end
    elseif orden == "agregados" then
        cmp = function(a, b) return a.mtime > b.mtime end
    else
        cmp = function(a, b)
            local x, y = a.ultima or 0, b.ultima or 0
            if x ~= y then return x > y end
            return a.mtime > b.mtime
        end
    end
    table.sort(res, cmp)
    return res
end

-- Estadísticas de KOReader (plugin «statistics») ----------------------------------

local function abrir_estadisticas()
    local ruta = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
    if lfs.attributes(ruta, "mode") ~= "file" then return nil end
    local ok, SQ3 = pcall(require, "lua-ljsqlite3/init")
    if not ok then return nil end
    local ok2, conn = pcall(SQ3.open, ruta)
    if not ok2 then return nil end
    return conn
end

local function consulta(conn, sql)
    local ok, res = pcall(conn.exec, conn, sql)
    if not ok then
        logger.warn("Biblioteca: consulta fallida", res)
        return nil
    end
    return res
end

local function medianoche(t)
    local d = os.date("*t", t)
    d.hour, d.min, d.sec = 0, 0, 0
    return os.time(d)
end

--- { racha = días, semana = segundos, dias = {7 valores, lunes primero}, hoy = índice,
---   mapa = segundos por día de las últimas `semanas` semanas (lunes de la primera = 1),
---   mapa_hoy = índice de hoy en `mapa`, semanas = n }
function D.estadisticas(semanas)
    semanas = semanas or 22
    local res = { racha = 0, semana = 0, dias = { 0, 0, 0, 0, 0, 0, 0 }, hoy = 1, disponible = false,
        mapa = {}, semanas = semanas, mapa_hoy = 1, mejor_racha = 0 }
    for i = 1, semanas * 7 do res.mapa[i] = 0 end
    local conn = abrir_estadisticas()
    if not conn then return res end
    res.disponible = true
    local hoy0 = medianoche(os.time())
    local wday = os.date("*t").wday -- 1 = domingo
    local desde_lunes = (wday + 5) % 7
    res.hoy = desde_lunes + 1
    local lunes = hoy0 - desde_lunes * 86400
    local primer_lunes = lunes - (semanas - 1) * 7 * 86400
    res.mapa_hoy = (semanas - 1) * 7 + res.hoy
    local filas = consulta(conn, string.format(
        "SELECT date(start_time,'unixepoch','localtime'), sum(duration) FROM page_stat_data WHERE start_time >= %d GROUP BY 1;",
        primer_lunes - 86400))
    if filas and filas[1] then
        local indice = {}
        -- +3600 s para que un cambio de horario no corra la fecha.
        for i = 0, semanas * 7 - 1 do indice[os.date("%Y-%m-%d", primer_lunes + i * 86400 + 3600)] = i + 1 end
        local base = (semanas - 1) * 7
        for i = 1, #filas[1] do
            local k = indice[filas[1][i]]
            if k then
                local s = tonumber(filas[2][i]) or 0
                res.mapa[k] = s
                if k > base then
                    res.dias[k - base] = s
                    res.semana = res.semana + s
                end
            end
        end
    end
    local dias = consulta(conn, string.format(
        "SELECT DISTINCT date(start_time,'unixepoch','localtime') FROM page_stat_data WHERE start_time >= %d ORDER BY 1 DESC;",
        hoy0 - 400 * 86400))
    if dias and dias[1] then
        local leidos = {}
        for i = 1, #dias[1] do leidos[dias[1][i]] = true end
        local t = hoy0 + 3600
        if not leidos[os.date("%Y-%m-%d", t)] then t = t - 86400 end -- hoy aún sin leer: cuenta desde ayer
        while leidos[os.date("%Y-%m-%d", t)] do
            res.racha = res.racha + 1
            t = t - 86400
        end
        -- Mejor racha del último año: la tanda más larga de días seguidos con lectura.
        local seguidos = 0
        t = hoy0 - 400 * 86400 + 3600
        for _ = 0, 400 do
            if leidos[os.date("%Y-%m-%d", t)] then
                seguidos = seguidos + 1
                if seguidos > res.mejor_racha then res.mejor_racha = seguidos end
            else
                seguidos = 0
            end
            t = t + 86400
        end
    end
    pcall(conn.close, conn)
    return res
end

local function numero(filas, col)
    if filas and filas[col or 1] and filas[col or 1][1] then return tonumber(filas[col or 1][1]) or 0 end
    return 0
end

--- Lectura de un libro: { tiempo = segundos con el libro, ritmo = páginas por hora,
--- hoy = segundos leídos hoy (todos los libros), termina = fecha estimada de fin }.
--- Campos en nil si no hay datos.
function D.libro_stats(libro)
    local res = {}
    local conn = abrir_estadisticas()
    if not conn then return res end
    D.estado(libro)
    if libro.md5 and libro.md5:match("^%x+$") then
        local f = consulta(conn, string.format(
            "SELECT total_read_time, total_read_pages FROM book WHERE md5 = '%s' ORDER BY last_open DESC LIMIT 1;", libro.md5))
        local t, p = numero(f, 1), numero(f, 2)
        if t > 0 then res.tiempo = t end
        if t >= 600 and p >= 10 then res.ritmo = p / t * 3600 end
    end
    local hoy0 = medianoche(os.time())
    res.hoy = numero(consulta(conn, string.format(
        "SELECT sum(duration) FROM page_stat_data WHERE start_time >= %d;", hoy0)))
    -- Promedio diario de las últimas dos semanas, para estimar cuándo termina.
    local quincena = numero(consulta(conn, string.format(
        "SELECT sum(duration) FROM page_stat_data WHERE start_time >= %d;", hoy0 - 14 * 86400)))
    pcall(conn.close, conn)
    local restante = D.tiempo_restante(libro)
    local diario = quincena / 14
    if restante and diario >= 5 * 60 then
        res.termina = os.time() + math.max(0, restante) / diario * 86400
    end
    return res
end

--- Estadísticas de un libro para su ficha:
--- { tiempo, paginas_leidas, ritmo (pág/h), dias (con lectura), primera, ultima (fechas),
---   sesiones, sesion (media en s), ultimos = 28 valores de segundos por día (hoy el último) }
function D.libro_detalle(libro)
    local res = { ultimos = {} }
    for i = 1, 28 do res.ultimos[i] = 0 end
    D.estado(libro)
    if not (libro.md5 and libro.md5:match("^%x+$")) then return res end
    local conn = abrir_estadisticas()
    if not conn then return res end
    local f = consulta(conn, string.format(
        "SELECT id, total_read_time, total_read_pages FROM book WHERE md5 = '%s' ORDER BY last_open DESC LIMIT 1;", libro.md5))
    local id = numero(f, 1)
    if id > 0 then
        res.disponible = true
        local t, p = numero(f, 2), numero(f, 3)
        if t > 0 then res.tiempo = t end
        if p > 0 then res.paginas_leidas = p end
        if t >= 600 and p >= 10 then res.ritmo = p / t * 3600 end
        local g = consulta(conn, string.format(
            "SELECT count(DISTINCT date(start_time,'unixepoch','localtime')), min(start_time), max(start_time) FROM page_stat_data WHERE id_book = %d;", id))
        res.dias = numero(g, 1)
        if res.dias > 0 then res.primera, res.ultima = numero(g, 2), numero(g, 3) end
        g = consulta(conn, string.format([[
SELECT sum(CASE WHEN pausa IS NULL OR pausa > 600 THEN 1 ELSE 0 END), sum(duration) FROM (
  SELECT duration, start_time - LAG(start_time + duration) OVER (ORDER BY start_time) AS pausa
  FROM page_stat_data WHERE id_book = %d);]], id))
        local n, total = numero(g, 1), numero(g, 2)
        if n > 0 then res.sesiones, res.sesion = n, total / n end
        local hoy0 = medianoche(os.time())
        local desde = hoy0 - 27 * 86400
        g = consulta(conn, string.format(
            "SELECT date(start_time,'unixepoch','localtime'), sum(duration) FROM page_stat_data WHERE id_book = %d AND start_time >= %d GROUP BY 1;",
            id, desde - 3600))
        if g and g[1] then
            local indice = {}
            for i = 0, 27 do indice[os.date("%Y-%m-%d", desde + i * 86400 + 3600)] = i + 1 end
            for i = 1, #g[1] do
                local k = indice[g[1][i]]
                if k then res.ultimos[k] = tonumber(g[2][i]) or 0 end
            end
        end
    end
    pcall(conn.close, conn)
    return res
end

--- Estadísticas para «Tu lectura»:
--- { mes = segundos este mes, paginas_mes, por_dia = promedio de segundos por día de la
---   semana en las últimas 12 semanas (lunes primero), franjas = segundos en madrugada,
---   mañana, tarde y noche, sesion = duración media de una sesión, ritmo = páginas por
---   hora, top = { titulo, segundos } del libro más leído este año }
function D.lectura_detalle()
    local res = { mes = 0, paginas_mes = 0, por_dia = { 0, 0, 0, 0, 0, 0, 0 }, franjas = { 0, 0, 0, 0 } }
    local conn = abrir_estadisticas()
    if not conn then return res end
    res.disponible = true
    local hoy = os.date("*t")
    local inicio_mes = os.time({ year = hoy.year, month = hoy.month, day = 1, hour = 0 })
    local inicio_anio = os.time({ year = hoy.year, month = 1, day = 1, hour = 0 })
    local desde = medianoche(os.time()) - 12 * 7 * 86400
    local f = consulta(conn, string.format(
        "SELECT sum(duration), count(*) FROM page_stat_data WHERE start_time >= %d;", inicio_mes))
    res.mes, res.paginas_mes = numero(f, 1), numero(f, 2)
    f = consulta(conn, string.format(
        "SELECT strftime('%%w', start_time, 'unixepoch', 'localtime'), sum(duration) FROM page_stat_data WHERE start_time >= %d GROUP BY 1;", desde))
    if f and f[1] then
        for i = 1, #f[1] do
            local w = tonumber(f[1][i]) -- 0 = domingo
            if w then res.por_dia[(w + 6) % 7 + 1] = (tonumber(f[2][i]) or 0) / 12 end
        end
    end
    f = consulta(conn, string.format(
        "SELECT strftime('%%H', start_time, 'unixepoch', 'localtime'), sum(duration) FROM page_stat_data WHERE start_time >= %d GROUP BY 1;", desde))
    if f and f[1] then
        for i = 1, #f[1] do
            local h = tonumber(f[1][i])
            if h then
                local k = (h < 6) and 1 or (h < 12 and 2 or (h < 19 and 3 or 4))
                res.franjas[k] = res.franjas[k] + (tonumber(f[2][i]) or 0)
            end
        end
    end
    -- Sesiones: una pausa de más de 10 minutos empieza una sesión nueva.
    f = consulta(conn, string.format([[
SELECT sum(CASE WHEN pausa IS NULL OR pausa > 600 THEN 1 ELSE 0 END), sum(duration) FROM (
  SELECT duration, start_time - LAG(start_time + duration) OVER (ORDER BY start_time) AS pausa
  FROM page_stat_data WHERE start_time >= %d);]], desde))
    local sesiones, total = numero(f, 1), numero(f, 2)
    if sesiones > 0 then res.sesion = total / sesiones end
    f = consulta(conn, string.format([[
SELECT b.title, sum(p.duration) FROM page_stat_data p JOIN book b ON b.id = p.id_book
WHERE p.start_time >= %d GROUP BY p.id_book ORDER BY 2 DESC LIMIT 1;]], inicio_anio))
    if f and f[1] and f[1][1] then res.top = { titulo = tostring(f[1][1]), segundos = tonumber(f[2][1]) or 0 } end
    pcall(conn.close, conn)
    local spp = D.ritmo_general()
    if spp and spp > 0 then res.ritmo = 3600 / spp end
    return res
end

--- Libros terminados: { anio = n este año, meses = {12 cuentas de este año},
--- anterior = n el año pasado, total = n, libros_anio, segundos_anio }. La fecha es la del último cambio de estado
--- en KOReader («modified» del resumen); si falta, la última vez que se abrió.
function D.terminados()
    local res = { anio = 0, anterior = 0, total = 0, meses = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 },
        libros_anio = {}, segundos_anio = 0 }
    local abierto_el = {}
    local conn = abrir_estadisticas()
    if conn then
        local f = consulta(conn, "SELECT md5, last_open FROM book;")
        if f and f[1] then
            for i = 1, #f[1] do abierto_el[tostring(f[1][i])] = tonumber(f[2][i]) end
        end
        local enero = os.time({ year = tonumber(os.date("%Y")), month = 1, day = 1, hour = 0 })
        res.segundos_anio = numero(consulta(conn, string.format(
            "SELECT sum(duration) FROM page_stat_data WHERE start_time >= %d;", enero)), 1)
        pcall(conn.close, conn)
    end
    local este = tonumber(os.date("%Y"))
    for _, l in ipairs(D.libros()) do
        if DocSettings:hasSidecarFile(l.ruta) then
            D.estado(l)
            if l.estado == "terminado" then
                res.total = res.total + 1
                local anio, mes
                if type(l.terminado_el) == "string" then
                    anio, mes = l.terminado_el:match("^(%d%d%d%d)%-(%d%d)")
                end
                if not anio and l.md5 and abierto_el[l.md5] then
                    anio, mes = os.date("%Y", abierto_el[l.md5]), os.date("%m", abierto_el[l.md5])
                end
                anio, mes = tonumber(anio), tonumber(mes)
                if anio == este and mes then
                    res.anio = res.anio + 1
                    res.meses[mes] = res.meses[mes] + 1
                    table.insert(res.libros_anio, { libro = l, mes = mes })
                elseif anio == este - 1 then
                    res.anterior = res.anterior + 1
                end
            end
        end
    end
    -- Los más recientes primero.
    table.sort(res.libros_anio, function(a, b) return a.mes > b.mes end)
    return res
end

--- Tiempo leído por semana en el año en curso (semanas de lunes a domingo):
--- { semanas = { {seg, mes}, ... }, actual = índice de esta semana, mejor = segundos }.
--- Cada semana cuenta para el mes de su jueves (la semana 1 es de enero aunque empiece
--- en diciembre, y la última de diciembre aunque acabe en enero).
function D.semanas_anio()
    local res = { semanas = {}, actual = 1, mejor = 0 }
    local anio = tonumber(os.date("%Y"))
    local ene1 = os.time({ year = anio, month = 1, day = 1, hour = 12 })
    local lunes0 = medianoche(ene1 - ((os.date("*t", ene1).wday + 5) % 7) * 86400)
    local dic31 = os.time({ year = anio, month = 12, day = 31, hour = 12 })
    local n = math.floor((dic31 - lunes0) / (7 * 86400)) + 1
    -- +3600 s para que un cambio de horario no corra la fecha.
    local indice = {}
    for i = 0, n * 7 - 1 do indice[os.date("%Y-%m-%d", lunes0 + i * 86400 + 3600)] = math.floor(i / 7) + 1 end
    for k = 1, n do
        local jueves = lunes0 + ((k - 1) * 7 + 3) * 86400 + 3600
        local mes = tonumber(os.date("%m", jueves))
        if tonumber(os.date("%Y", jueves)) ~= anio then mes = (k == 1) and 1 or 12 end
        res.semanas[k] = { seg = 0, mes = mes }
    end
    res.actual = indice[os.date("%Y-%m-%d")] or n
    local conn = abrir_estadisticas()
    if not conn then return res end
    local filas = consulta(conn, string.format(
        "SELECT date(start_time,'unixepoch','localtime'), sum(duration) FROM page_stat_data WHERE start_time >= %d GROUP BY 1;",
        lunes0))
    pcall(conn.close, conn)
    if filas and filas[1] then
        for i = 1, #filas[1] do
            local k = indice[filas[1][i]]
            if k then res.semanas[k].seg = res.semanas[k].seg + (tonumber(filas[2][i]) or 0) end
        end
    end
    for _, x in ipairs(res.semanas) do res.mejor = math.max(res.mejor, x.seg) end
    return res
end

--- Meta de libros del año (número) o nil si no hay.
function D.meta_anual()
    local m = G_reader_settings:readSetting("biblioteca_meta_anual")
    return (type(m) == "number" and m > 0) and m or nil
end

function D.poner_meta_anual(n)
    if n and n > 0 then
        G_reader_settings:saveSetting("biblioteca_meta_anual", n)
    else
        G_reader_settings:delSetting("biblioteca_meta_anual")
    end
    if G_reader_settings.flush then G_reader_settings:flush() end
end

--- Lo leído hoy, esta semana (desde el lunes) y este mes (desde el día 1):
--- { hoy = { seg, pag }, semana = { seg, pag }, mes = { seg, pag } }. Páginas = páginas pasadas.
function D.periodos()
    local res = { hoy = { seg = 0, pag = 0 }, semana = { seg = 0, pag = 0 }, mes = { seg = 0, pag = 0 } }
    local conn = abrir_estadisticas()
    if not conn then return res end
    local hoy0 = medianoche(os.time())
    local desde_lunes = (os.date("*t").wday + 5) % 7
    local lunes = medianoche(hoy0 - desde_lunes * 86400 + 3600)
    local d = os.date("*t")
    local dia1 = os.time({ year = d.year, month = d.month, day = 1, hour = 0 })
    for k, desde in pairs({ hoy = hoy0, semana = lunes, mes = dia1 }) do
        local f = consulta(conn, string.format(
            "SELECT sum(duration), count(*) FROM page_stat_data WHERE start_time >= %d;", desde))
        res[k].seg, res[k].pag = numero(f, 1), numero(f, 2)
    end
    pcall(conn.close, conn)
    return res
end

--- Segundos por página promedio: del libro si hay datos, si no del total.
local function segundos_por_pagina(conn, md5)
    if md5 and md5:match("^%x+$") then
        local f = consulta(conn, string.format(
            "SELECT total_read_time, total_read_pages FROM book WHERE md5 = '%s' ORDER BY last_open DESC LIMIT 1;", md5))
        if f and f[1] and f[1][1] then
            local t, p = tonumber(f[1][1]) or 0, tonumber(f[2][1]) or 0
            if p >= 10 and t > 0 then return t / p end
        end
    end
    local g = consulta(conn, "SELECT sum(total_read_time), sum(total_read_pages) FROM book;")
    if g and g[1] and g[1][1] then
        local t, p = tonumber(g[1][1]) or 0, tonumber(g[2][1]) or 0
        if p >= 50 and t > 0 then return t / p end
    end
end

--- Segundos que faltan para terminar el libro, o nil si no hay datos.
function D.tiempo_restante(libro)
    D.estado(libro)
    if not libro.paginas then D.extra(libro, false) end
    if not libro.paginas then return nil end
    local conn = abrir_estadisticas()
    if not conn then return nil end
    local spp = segundos_por_pagina(conn, libro.md5)
    pcall(conn.close, conn)
    if not spp then return nil end
    return libro.paginas * (1 - (libro.porcentaje or 0)) * spp
end

--- Segundos promedio por página del lector (para estimar libros sin abrir).
function D.ritmo_general()
    if D._ritmo ~= nil then return D._ritmo or nil end
    local conn = abrir_estadisticas()
    if not conn then D._ritmo = false; return nil end
    D._ritmo = segundos_por_pagina(conn, nil) or false
    pcall(conn.close, conn)
    return D._ritmo or nil
end

--- Libro corto: menos de ~4 h. Usa páginas si se conocen; si no, el tamaño del EPUB.
function D.es_corto(libro)
    D.estado(libro)
    if not libro.paginas then D.extra(libro, false) end
    if libro.paginas then
        local spp = D.ritmo_general() or 72
        return libro.paginas * spp <= 4 * 3600, libro.paginas * spp
    end
    if libro.ext == "epub" then return libro.tam > 0 and libro.tam < 350 * 1024, nil end
    return false, nil
end

-- Subrayados ----------------------------------------------------------------------

--- Subrayados del libro: { {id, texto, nota, capitulo, fecha, pagina} }
function D.subrayados(libro)
    D.estado(libro)
    local res = {}
    for _, a in ipairs(libro._anotaciones or {}) do
        if type(a) == "table" and a.text and a.text ~= "" and (a.drawer or a.pos0) then
            table.insert(res, {
                id = tostring(a.datetime or "") .. "|" .. tostring(a.pageno or a.page or ""),
                texto = a.text:gsub("%s+", " "),
                nota = a.note,
                capitulo = a.chapter,
                fecha = a.datetime,
                pagina = a.pageno,
            })
        end
    end
    return res
end

--- Un subrayado distinto cada día, tomado de los libros del historial.
function D.subrayado_del_dia()
    local todos = {}
    for _, h in ipairs(D.historial(40)) do
        for _, s in ipairs(D.subrayados(h.libro)) do
            if #s.texto <= 220 then table.insert(todos, { sub = s, libro = h.libro }) end
        end
    end
    if #todos == 0 then return nil end
    local dia = tonumber(os.date("%Y%j")) or 1
    return todos[(dia % #todos) + 1]
end

-- RSS (plugin «News downloader» de KOReader) ------------------------------------------

--- Carpeta donde News downloader guarda las noticias (con / al final).
--- Se guarda en memoria hasta D.olvidar(): se consulta una vez por cada libro del historial.
function D.rss_carpeta()
    if not cache.rss_carpeta then cache.rss_carpeta = D._rss_carpeta_leer() end
    return cache.rss_carpeta
end

function D._rss_carpeta_leer()
    local ok, LuaSettings = pcall(require, "luasettings")
    if ok then
        local ok2, ajustes = pcall(LuaSettings.open, LuaSettings, DataStorage:getSettingsDir() .. "/news_settings.lua")
        if ok2 and ajustes and ajustes.readSetting then
            local propia = ajustes:readSetting("custom_dl_dir")
            if propia and propia ~= "" then
                return propia:sub(-1) == "/" and propia or (propia .. "/")
            end
        end
    end
    local base = DataStorage.getFullDataDir and DataStorage:getFullDataDir() or DataStorage:getDataDir()
    return base .. "/news/"
end

--- Fuentes de feed_config.lua (lista vacía si no hay archivo).
--- Cada fuente puede llevar campos propios que News downloader ignora:
---   categoria = "Mundo", fuente = "Al Jazeera" (nombre a mostrar),
---   carpeta = "Al Jazeera" (comienzo del nombre de la carpeta que crea News downloader,
---   que es el título del canal RSS).
function D.rss_config()
    if cache.rss_conf then return cache.rss_conf, cache.rss_hay end
    local conf, hay = {}, false
    local ruta = D.rss_carpeta() .. "feed_config.lua"
    if lfs.attributes(ruta, "mode") == "file" then
        local ok, leida = pcall(dofile, ruta)
        if ok and type(leida) == "table" then conf, hay = leida, true end
    end
    cache.rss_conf, cache.rss_hay = conf, hay
    return conf, hay
end

--- Cantidad de fuentes configuradas en feed_config.lua (nil si no hay archivo).
function D.rss_fuentes()
    local conf, hay = D.rss_config()
    if not hay then return nil end
    return #conf
end

--- Categorías de las fuentes, en el orden del archivo.
function D.rss_categorias()
    local res, visto = {}, {}
    for _, f in ipairs(D.rss_config()) do
        local c = type(f) == "table" and f.categoria
        if type(c) == "string" and c ~= "" and not visto[c] then
            visto[c] = true
            table.insert(res, c)
        end
    end
    return res
end

local function minusculas(s) return (s or ""):lower() end

--- Busca la fuente del archivo que corresponde a una carpeta de noticias.
local function fuente_de_carpeta(conf, carpeta)
    local c = minusculas(carpeta)
    for _, f in ipairs(conf) do
        if type(f) == "table" and type(f.carpeta) == "string" and f.carpeta ~= "" then
            local buscar = minusculas(f.carpeta)
            if c == buscar or c:sub(1, #buscar) == buscar then return f end
        end
    end
end

--- Noticias descargadas, la más nueva primero:
--- { ruta, titulo, fuente, categoria (o nil), fecha (os.time), publicada }
--- publicada = true si la fecha es la de publicación (viene en el nombre del archivo);
--- si no, es la fecha de descarga.
--- La lista se guarda en memoria hasta D.olvidar(): pasar de página no vuelve a
--- recorrer la carpeta. No la modifiques: se comparte entre las vistas.
function D.rss_noticias()
    if not cache.rss_noticias then cache.rss_noticias = D._rss_noticias_leer() end
    return cache.rss_noticias
end

function D._rss_noticias_leer()
    local res = {}
    local raiz = D.rss_carpeta():gsub("/+$", "")
    if lfs.attributes(raiz, "mode") ~= "directory" then return res end
    local function recorrer(dir, fuente, prof)
        if prof > 3 then return end
        for nombre in lfs.dir(dir) do
            if nombre ~= "." and nombre ~= ".." and not nombre:match("^%.") and not nombre:match("%.sdr$") then
                local ruta = dir .. "/" .. nombre
                local modo = lfs.attributes(ruta, "mode")
                if modo == "directory" then
                    recorrer(ruta, fuente or nombre, prof + 1)
                elseif modo == "file" and nombre:lower():match("%.epub$") then
                    local base = nombre:gsub("%.[Ee][Pp][Uu][Bb]$", "")
                    local aa, mm, dd, hh, mi, resto = base:match("^(%d%d)%-(%d%d)%-(%d%d)_(%d%d)%-(%d%d)_(.*)$")
                    local fecha
                    if aa then
                        fecha = os.time({ year = 2000 + tonumber(aa), month = tonumber(mm), day = tonumber(dd),
                            hour = tonumber(hh), min = tonumber(mi) })
                        base = resto
                    else
                        fecha = lfs.attributes(ruta, "modification") or 0
                    end
                    table.insert(res, { ruta = ruta, titulo = base:gsub("_", " "), fuente = fuente or "RSS", fecha = fecha,
                        publicada = aa ~= nil })
                end
            end
        end
    end
    pcall(recorrer, raiz, nil, 0)
    local conf = D.rss_config()
    for _, n in ipairs(res) do
        local f = fuente_de_carpeta(conf, n.fuente)
        if f then
            n.categoria = f.categoria
            if type(f.fuente) == "string" and f.fuente ~= "" then n.fuente = f.fuente end
        end
    end
    table.sort(res, function(a, b) return a.fecha > b.fecha end)
    return res
end

--- Días que se guardan las noticias antes de borrarlas (0 = no borrar nunca).
D.RSS_DIAS_POR_DEFECTO = 3
function D.rss_dias()
    local d = G_reader_settings:readSetting("biblioteca_rss_dias")
    if type(d) ~= "number" or d < 0 then d = D.RSS_DIAS_POR_DEFECTO end
    return d
end

--- Borrado de archivos (aparte para poder imitarlo en las pruebas).
D._fs = {
    borrar_archivo = function(ruta) return os.remove(ruta) end,
    borrar_carpeta_vacia = function(ruta) return lfs.rmdir and lfs.rmdir(ruta) end,
}

--- ¿Está vacía la carpeta?
local function carpeta_vacia(dir)
    local ok, iter, obj = pcall(lfs.dir, dir)
    if not ok then return false end
    for nombre in iter, obj do
        if nombre ~= "." and nombre ~= ".." then return false end
    end
    return true
end

--- Borra las noticias de más de `dias` días (por defecto, el ajuste) con su progreso
--- y su entrada del historial, y luego las carpetas de fuente que quedan vacías.
--- Solo toca EPUB dentro de la carpeta de News downloader; feed_config.lua no se toca.
--- La fecha es la de publicación (nombre del archivo) o, si no la trae, la de descarga.
--- Devuelve cuántas noticias borró.
function D.rss_limpiar(dias)
    dias = dias or D.rss_dias()
    if not dias or dias <= 0 then return 0 end
    D.olvidar()
    local limite = os.time() - dias * 86400
    local raiz = D.rss_carpeta():gsub("/+$", "")
    local borradas, carpetas = 0, {}
    for _, n in ipairs(D.rss_noticias()) do
        if n.fecha < limite and D.es_noticia(n.ruta) then
            local tenia_progreso = DocSettings:hasSidecarFile(n.ruta)
            if D._fs.borrar_archivo(n.ruta) then
                borradas = borradas + 1
                if tenia_progreso then
                    pcall(function() DocSettings:open(n.ruta):purge() end)
                end
                pcall(ReadHistory.removeItemByPath, ReadHistory, n.ruta)
                local dir = n.ruta:match("^(.*)/[^/]+$")
                if dir and dir ~= raiz then carpetas[dir] = true end
            else
                logger.warn("Biblioteca: no se pudo borrar la noticia", n.ruta)
            end
        end
    end
    -- Carpetas de fuente vacías, de la más honda a la menos honda.
    local lista = {}
    for dir in pairs(carpetas) do table.insert(lista, dir) end
    table.sort(lista, function(a, b) return #a > #b end)
    for _, dir in ipairs(lista) do
        while dir and dir ~= raiz and dir:sub(1, #raiz + 1) == raiz .. "/" and carpeta_vacia(dir) do
            if not D._fs.borrar_carpeta_vacia(dir) then break end
            dir = dir:match("^(.*)/[^/]+$")
        end
    end
    D.olvidar()
    return borradas
end

-- Periódico ------------------------------------------------------------------------

function D.ruta_periodico()
    return G_reader_settings:readSetting("biblioteca_periodico") or "/mnt/us/periodico/edicion.json"
end

--- Lee la edición del periódico (JSON). Devuelve edicion o nil, motivo.
function D.periodico()
    local ruta = D.ruta_periodico()
    local f = io.open(ruta, "r")
    if not f then return nil, "sin_archivo" end
    local texto = f:read("*a")
    f:close()
    local ok, rapidjson = pcall(require, "rapidjson")
    if not ok then return nil, "sin_json" end
    local ok2, ed = pcall(rapidjson.decode, texto)
    if not ok2 or type(ed) ~= "table" or type(ed.notas) ~= "table" or #ed.notas == 0 then
        return nil, "invalido"
    end
    ed.fuentes = 0
    local vistas = {}
    for _, n in ipairs(ed.notas) do
        if n.fuente and not vistas[n.fuente] then vistas[n.fuente] = true; ed.fuentes = ed.fuentes + 1 end
    end
    ed.modificado = lfs.attributes(ruta, "modification")
    return ed
end

-- Formatos en español ---------------------------------------------------------------

local DIAS = { "domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado" }
local DIAS_CORTOS = { "Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb" }
local MESES = { "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto",
    "septiembre", "octubre", "noviembre", "diciembre" }
local MESES_CORTOS = { "ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic" }
D.MESES_CORTOS = MESES_CORTOS

--- Día y hora de una fecha: «Hoy, 14:05», «Ayer, 19:59» o «28 nov, 19:59».
function D.dia_y_hora(t)
    local d = os.date("*t", t)
    local hoy = os.date("*t")
    local ayer = os.date("*t", os.time() - 86400)
    local hora = string.format("%d:%02d", d.hour, d.min)
    if d.year == hoy.year and d.yday == hoy.yday then return "Hoy, " .. hora end
    if d.year == ayer.year and d.yday == ayer.yday then return "Ayer, " .. hora end
    local dia = d.day .. " " .. MESES_CORTOS[d.month]
    if d.year ~= hoy.year then dia = dia .. " " .. d.year end
    return dia .. ", " .. hora
end

function D.hora(t)
    local d = os.date("*t", t)
    if G_reader_settings:isTrue("twelve_hour_clock") then
        local h = d.hour % 12
        if h == 0 then h = 12 end
        return string.format("%d:%02d %s", h, d.min, d.hour < 12 and "a. m." or "p. m.")
    end
    return string.format("%d:%02d", d.hour, d.min)
end

function D.fecha_corta(t)
    local d = os.date("*t", t)
    return string.format("%s %d %s", DIAS_CORTOS[d.wday], d.day, MESES_CORTOS[d.month])
end

function D.fecha_larga(t, con_dia)
    local d = os.date("*t", t)
    local s = string.format("%d de %s", d.day, MESES[d.month])
    if con_dia then s = DIAS[d.wday]:gsub("^%l", string.upper) .. " " .. s end
    return s
end

--- "2026-11-30" → tiempo local a mediodía.
function D.fecha_iso(s)
    local a, m, d = tostring(s or ""):match("^(%d+)-(%d+)-(%d+)")
    if not a then return nil end
    return os.time{ year = tonumber(a), month = tonumber(m), day = tonumber(d), hour = 12 }
end

--- Nombre para el saludo; se cambia en Herramientas → Biblioteca. Vacío = sin nombre.
function D.nombre()
    local n = G_reader_settings:readSetting("biblioteca_nombre")
    if n == nil then n = "Mariano" end
    return n
end

function D.saludo()
    local h = os.date("*t").hour
    local s
    if h < 6 then s = "Buenas noches"
    elseif h < 13 then s = "Buenos días"
    elseif h < 20 then s = "Buenas tardes"
    else s = "Buenas noches" end
    local n = D.nombre()
    if n ~= "" then s = s .. ", " .. n end
    return s
end

function D.hace(t)
    if not t or t == 0 then return "" end
    local dias = math.floor((medianoche(os.time()) - medianoche(t)) / 86400 + 0.5)
    if dias <= 0 then return "hoy" end
    if dias == 1 then return "ayer" end
    if dias < 30 then return "hace " .. dias .. " d" end
    local meses = math.floor(dias / 30)
    if meses < 12 then return meses == 1 and "hace 1 mes" or ("hace " .. meses .. " meses") end
    local anios = math.floor(dias / 365)
    return anios == 1 and "hace 1 año" or ("hace " .. anios .. " años")
end

function D.duracion(seg, larga)
    seg = math.floor((seg or 0) + 0.5)
    local h = math.floor(seg / 3600)
    local m = math.floor((seg % 3600) / 60)
    if h > 0 then
        if larga then return string.format("%d h %d min", h, m) end
        return string.format("%d h", h), string.format("%d min", m)
    end
    return string.format("%d min", m), ""
end

function D.porcentaje(p)
    return string.format("%d %%", math.floor((p or 0) * 100 + 0.5))
end

--- Nivel de batería (0-100) o nil si el aparato no tiene batería.
function D.nivel_bateria()
    local Device = require("device")
    if not Device:hasBattery() then return nil end
    local ok, cap = pcall(function() return Device:getPowerDevice():getCapacity() end)
    if ok and type(cap) == "number" then return cap end
end

function D.bateria()
    local cap = D.nivel_bateria()
    if cap then return cap .. " %" end
end

--- Estado del wifi: "conectado", "encendido" (sin red), "apagado" o nil si el
--- aparato no lo maneja (en ese caso no se muestra nada).
function D.wifi()
    local Device = require("device")
    if not (Device.hasWifiToggle and Device:hasWifiToggle()) then return nil end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if not ok then return nil end
    local ok_on, on = pcall(NetworkMgr.isWifiOn, NetworkMgr)
    if not ok_on then return nil end
    if not on then return "apagado" end
    local ok_c, conectado = pcall(NetworkMgr.isConnected, NetworkMgr)
    return (ok_c and conectado) and "conectado" or "encendido"
end

-- Sorpréndeme -------------------------------------------------------------------------

--- filtros = { sin_empezar=bool, ficcion=bool, corto=bool, genero=nombre|nil }
-- Devuelve libro, motivo (texto) o nil si nada cumple.
function D.sorpresa(filtros, excluir, actual)
    filtros = filtros or {}
    excluir = excluir or {}
    local candidatos = {}
    for _, l in ipairs(D.libros()) do
        local ok = not excluir[l.ruta]
        if ok and filtros.genero then ok = l.genero == filtros.genero end
        if ok and filtros.ficcion then ok = D.GENEROS_FICCION[l.genero] == true end
        if ok and filtros.sin_empezar then D.estado(l); ok = not l.abierto end
        if ok then table.insert(candidatos, l) end
    end
    -- «Corto» es más caro de calcular: se prueba al azar hasta encontrar uno.
    local intentos = 0
    while #candidatos > 0 and intentos < 80 do
        intentos = intentos + 1
        local i = math.random(#candidatos)
        local l = candidatos[i]
        local corto, segundos = false, nil
        if filtros.corto then
            corto, segundos = D.es_corto(l)
        end
        if not filtros.corto or corto then
            return l, D.motivo(l, actual, segundos)
        end
        table.remove(candidatos, i)
    end
    return nil
end

--- Explicación de por qué salió este libro, solo con hechos.
function D.motivo(libro, actual, segundos)
    D.estado(libro)
    local partes = {}
    if not libro.abierto then
        local dias = math.floor((os.time() - (libro.mtime or 0)) / 86400)
        if libro.mtime and dias < 60 then
            table.insert(partes, "Lo agregaste " .. D.hace(libro.mtime) .. " y todavía no lo abres.")
        else
            table.insert(partes, "Nunca lo has abierto.")
        end
    elseif libro.estado == "terminado" then
        table.insert(partes, "Ya lo terminaste: ¿una relectura?")
    else
        local cuando = libro.ultima and (" " .. D.hace(libro.ultima)) or ""
        table.insert(partes, "Lo dejaste en el " .. D.porcentaje(libro.porcentaje) .. cuando .. ".")
    end
    if segundos then
        table.insert(partes, "Es corto: unas " .. math.max(1, math.floor(segundos / 3600 + 0.5)) .. " h.")
    end
    if actual and actual.genero == libro.genero and actual.ruta ~= libro.ruta and libro.genero ~= SIN_GENERO then
        table.insert(partes, "Es del mismo estante que el libro que estás leyendo.")
    end
    return table.concat(partes, " ")
end

return D
