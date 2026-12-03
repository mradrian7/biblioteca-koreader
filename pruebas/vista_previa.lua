--[[
Vista previa aproximada en SVG de las pantallas de la Biblioteca, con el simulador.
Uso (desde esta carpeta):
    luajit vista_previa.lua ../biblioteca.koplugin <frontend de KOReader> . <carpeta de salida>
Dibuja rectángulos y textos con fuentes del sistema: sirve para ver la distribución y
los altos, no el aspecto exacto del Kindle (las letras reales miden algo distinto).
]]

dofile(arg[3] .. "/simulador.lua")
local salida = arg[4] or "."

-- Biblioteca de ejemplo --------------------------------------------------------------------
local ahora = os.time()
local libros = {
    "Ciencia ficción/Orson Scott Card - El juego de Ender.epub",
    "Novela y cuento/Carlos Ruiz Zafón - La sombra del viento.epub",
    "Novela y cuento/Jorge Luis Borges - El Aleph.epub",
    "Ciencia ficción/Ray Bradbury - Fahrenheit 451.epub",
    "Psicología y desarrollo personal/Daniel Kahneman - Pensar rápido, pensar despacio.epub",
    "Historia, crónica y memorias/Annie Jacobsen - The Pentagon's Brain.epub",
    "Novela y cuento/Gabriel García Márquez - Cien años de soledad.epub",
    "Ciencia ficción/Ursula K. Le Guin - Los desposeídos.epub",
}
for i, l in ipairs(libros) do AGREGAR_ARCHIVO("/mnt/us/Libros/" .. l, 500000, ahora - i * 86400) end
local ender = "/mnt/us/Libros/" .. libros[1]
SIDECARS[ender] = { percent_finished = 0.41, summary = { status = "reading" }, doc_pages = 505, partial_md5_checksum = "abc123" }
SIDECARS["/mnt/us/Libros/" .. libros[6]] = { percent_finished = 1, summary = { status = "complete", modified = os.date("%Y-%m") .. "-01" } }
HISTORIAL[1] = { file = ender, time = ahora - 3600 }
SIDECARS[ender].annotations = {
    { text = "Las únicas personas a las que quiero vencer son las que me tienen miedo.", drawer = "lighten",
      datetime = "2026-11-28 22:10:00", pageno = 211, chapter = "Capítulo 11" },
    { text = "En el momento en que realmente entiendo a mi enemigo, lo entiendo lo bastante bien como para vencerlo, también lo quiero.", drawer = "lighten",
      datetime = "2026-11-30 23:05:00", pageno = 238, chapter = "Capítulo 12", note = "La idea central del libro." },
    { text = "Ahora, mientras no esté peleando, sé exactamente quién soy.", drawer = "lighten",
      datetime = "2026-12-01 21:40:00", pageno = 260, chapter = "Capítulo 13" },
}
-- Más terminados este año, para ver las portadas apiladas.
for _, k in ipairs({ 3, 6, 7, 8 }) do
    SIDECARS["/mnt/us/Libros/" .. libros[k]] = { percent_finished = 1,
        summary = { status = "complete", modified = os.date("%Y") .. string.format("-%02d-15", k) } }
end
SIDECARS["/mnt/us/Libros/" .. libros[2]] = { percent_finished = 0.18, summary = { status = "reading" } }
SIDECARS["/mnt/us/Libros/" .. libros[5]] = { percent_finished = 0.72, summary = { status = "reading" } }
HISTORIAL[2] = { file = "/mnt/us/Libros/" .. libros[2], time = ahora - 86400 }
HISTORIAL[3] = { file = "/mnt/us/Libros/" .. libros[5], time = ahora - 4 * 86400 }
SIDECARS["/mnt/us/Libros/" .. libros[4]] = { percent_finished = 0.11, summary = { status = "reading" } }
HISTORIAL[4] = { file = "/mnt/us/Libros/" .. libros[4], time = ahora - 5 * 86400 }
AGREGAR_ARCHIVO("/ajustes/statistics.sqlite3", 1000, ahora)
for i = 1, 6 do
    AGREGAR_ARCHIVO(string.format("/datos/news/Fuente %d/26-11-%02d_06-%02d_Titular %d.epub", i % 3, 20 + i, i, i), 1000, ahora - i * 3600)
end

-- Lienzo que guarda lo que se pinta ---------------------------------------------------------
local trazos = {}
local function gris(c)
    c = tonumber(c) or 0
    return string.format("#%02x%02x%02x", c, c, c)
end
local function escapar(t)
    return (tostring(t):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end
local lienzo = {}
function lienzo:paintRect(x, y, w, h, c)
    table.insert(trazos, string.format('<rect x="%d" y="%d" width="%d" height="%d" fill="%s"/>', x, y, w, h, gris(c)))
end
function lienzo:paintRoundedRect(x, y, w, h, c, r)
    table.insert(trazos, string.format('<rect x="%d" y="%d" width="%d" height="%d" rx="%d" fill="%s"/>', x, y, w, h, r or 0, gris(c)))
end
function lienzo:paintBorder(x, y, w, h, bw, c, r)
    table.insert(trazos, string.format('<rect x="%d" y="%d" width="%d" height="%d" rx="%d" fill="none" stroke="%s" stroke-width="%d"/>',
        x + bw / 2, y + bw / 2, w - bw, h - bw, r or 0, gris(c), bw))
end

local function familia(cara)
    local n = (cara and cara.nombre) or ""
    local f = n:match("Serif") or n:match("Literata") and "Georgia, serif" or "Helvetica, Arial, sans-serif"
    if f == "Serif" then f = "Georgia, serif" end
    local peso = (n:match("Bold") or n:match("neg")) and "bold" or "normal"
    local estilo = n:match("Italic") and "italic" or "normal"
    return f, peso, estilo
end
local function texto(x, y, t, cara, color)
    local f, peso, estilo = familia(cara)
    table.insert(trazos, string.format(
        '<text x="%d" y="%d" font-family="%s" font-weight="%s" font-style="%s" font-size="%d" fill="%s">%s</text>',
        x, y, f, peso, estilo, cara.size, gris(color), escapar(t)))
end

local TW = require("ui/widget/textwidget")
function TW:paintTo(_, x, y)
    local t = self.text or ""
    if self.max_width then
        local por_linea = math.floor(self.max_width / (self.face.size * 0.52))
        local n = 0
        for _ in t:gmatch("[^\128-\191]") do n = n + 1 end
        if n > por_linea then t = t:sub(1, math.max(1, por_linea - 1)) .. "…" end
    end
    texto(x, y + math.floor(self.face.size * 1.0), t, self.face, self.fgcolor)
end
local TB = require("ui/widget/textboxwidget")
function TB:paintTo(_, x, y)
    local por_linea = math.max(1, math.floor(self.width / (self.face.size * 0.52)))
    local lineas, actual = {}, ""
    for palabra in (self.text or ""):gmatch("%S+") do
        local prueba = actual == "" and palabra or (actual .. " " .. palabra)
        local n = 0
        for _ in prueba:gmatch("[^\128-\191]") do n = n + 1 end
        if n > por_linea and actual ~= "" then
            table.insert(lineas, actual)
            actual = palabra
        else
            actual = prueba
        end
    end
    if actual ~= "" then table.insert(lineas, actual) end
    local max = math.max(1, math.floor(self._h / self.line_height_px + 0.01))
    for i = 1, math.min(#lineas, max) do
        local l = lineas[i]
        if i == max and #lineas > max then l = l .. "…" end
        texto(x, y + (i - 1) * self.line_height_px + self.face.size, l, self.face, self.fgcolor)
    end
end

-- Un año de lecturas de muestra (determinista): unos días sí y otros no, con altibajos.
do
    local fechas, segs = {}, {}
    local hoy0 = os.time() - os.time() % 86400
    for i = 0, 340 do
        local v = (i * 37 + (i % 7) * 11) % 100
        if v < 55 then
            table.insert(fechas, os.date("%Y-%m-%d", os.time() - i * 86400))
            table.insert(segs, 600 + ((i * 53) % 60) * 90 + (i < 120 and 1800 or 0))
        end
    end
    LECTURA_DIAS = { fechas, segs }
end

-- Texto girado de los lomos: en SVG, rotate(90) deja la parte alta de las letras a la derecha.
local U = require("bib_ui")
function U.texto_vertical(_, tw, x, y)
    local t = tw.text or ""
    if tw.max_width then
        local cabe = math.floor(tw.max_width / (tw.face.size * 0.52))
        local n = 0
        for _ in t:gmatch("[^\128-\191]") do n = n + 1 end
        if n > cabe then t = t:sub(1, math.max(1, cabe - 1)) .. "…" end
    end
    local alto = tw:getSize().h
    local f, peso, estilo = familia(tw.face)
    table.insert(trazos, string.format(
        '<text transform="translate(%d %d) rotate(90)" font-family="%s" font-weight="%s" font-style="%s" font-size="%d" fill="%s">%s</text>',
        x + alto - math.floor(tw.face.size * 1.0), y, f, peso, estilo, tw.face.size, gris(tw.fgcolor), escapar(t)))
end

-- Pantallas --------------------------------------------------------------------------------
local Pantalla = require("bib_pantalla")
local P = Pantalla:new{ ui = { history = {}, menu = {} } }

local function guardar(vista, params, nombre)
    P.vista = vista
    local e = P:est_de(vista)
    for k, v in pairs(params or {}) do e[k] = v end
    P:construir()
    trazos = {}
    P[1]:paintTo(lienzo, 0, 0)
    local f = assert(io.open(salida .. "/" .. nombre .. ".svg", "w"))
    -- Lienzo cuadrado (la vista rápida de macOS hace miniaturas cuadradas) con la pantalla centrada.
    f:write('<svg xmlns="http://www.w3.org/2000/svg" width="1448" height="1448" viewBox="-188 0 1448 1448">',
        '<rect x="-188" width="1448" height="1448" fill="#ddd"/><rect width="1072" height="1448" fill="#fff"/>',
        table.concat(trazos, "\n"), "</svg>")
    f:close()
    print("guardada " .. nombre .. ".svg")
end

guardar("inicio", { pagina = 1 }, "inicio-1")
guardar("inicio", { pagina = 2 }, "inicio-2")
guardar("rss", { pagina = 1 }, "prensa")
guardar("notas", { pagina = 1 }, "notas")
guardar("libro", { ruta = ender, pagina = 1 }, "ficha")

-- Pantalla de bloqueo con PIN (con un PIN de prueba guardado: sin tecla «→»)
do
    local Bl = require("bib_bloqueo")
    Bl.guardar("2580")
    local t = Bl.Teclado:new{ modo = "desbloquear" }
    trazos = {}
    t:paintTo(lienzo, 0, 0)
    local f = assert(io.open(salida .. "/bloqueo.svg", "w"))
    f:write('<svg xmlns="http://www.w3.org/2000/svg" width="1448" height="1448" viewBox="-188 0 1448 1448">',
        '<rect x="-188" width="1448" height="1448" fill="#ddd"/><rect width="1072" height="1448" fill="#fff"/>',
        table.concat(trazos, "\n"), "</svg>")
    f:close()
    print("guardada bloqueo.svg")
end
