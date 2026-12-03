--[[
Piezas de dibujo comunes del plugin Biblioteca.

Todas las medidas se escriben en «px de diseño» de la pantalla del Kindle 11
(1072 × 1448, 300 ppp) y se escalan con U.px() al ancho real del aparato.
Escala de la propuesta 3: texto mínimo 26 px, normal 30–32 px, títulos 44–60 px,
botones de 80–96 px de alto.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local ImageWidget = require("ui/widget/imagewidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Widget = require("ui/widget/widget")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Screen = Device.screen

local U = {}

U.ANCHO_DISENO = 1072

U.NEGRO = Blitbuffer.COLOR_BLACK
U.BLANCO = Blitbuffer.COLOR_WHITE
U.GRIS_TEXTO = Blitbuffer.Color8(0x33)   -- texto secundario (contraste alto)
U.GRIS_CLARO = Blitbuffer.Color8(0xD6)   -- texto secundario sobre negro
U.GRIS_PISTA = Blitbuffer.Color8(0xCC)   -- fondo de barras de progreso
U.GRIS_SOMBRA = Blitbuffer.Color8(0xBB)
U.GRIS_MEDIO = Blitbuffer.Color8(0x55)
U.GRIS_PORTADA = Blitbuffer.Color8(0xE2)

-- Escala -------------------------------------------------------------------

function U.factor()
    return math.min(Screen:getWidth(), Screen:getHeight()) / U.ANCHO_DISENO
end

function U.px(n)
    return math.floor(n * U.factor() + 0.5)
end

-- Fuentes ------------------------------------------------------------------
-- Literata y Atkinson Hyperlegible están en /mnt/us/fonts del Kindle;
-- si faltan se usan las Noto que trae KOReader.

local FUENTES = {
    sans = { "AtkinsonHyperlegible-Regular.ttf", "NotoSans-Regular.ttf" },
    sans_neg = { "AtkinsonHyperlegible-Bold.ttf", "NotoSans-Bold.ttf" },
    sans_ita = { "AtkinsonHyperlegible-Italic.ttf", "NotoSans-Italic.ttf" },
    serif = { "Literata-Regular.ttf", "NotoSerif-Regular.ttf" },
    serif_neg = { "Literata-Bold.ttf", "NotoSerif-Bold.ttf" },
    serif_ita = { "Literata-Italic.ttf", "NotoSerif-Italic.ttf" },
}

local cache_caras = {}

function U.cara(tipo, tam)
    local clave = tipo .. ":" .. tam .. ":" .. Screen:getWidth()
    if cache_caras[clave] then return cache_caras[clave] end
    -- Font:getFace escala con scaleBySize: pedimos el tamaño que, ya escalado,
    -- da los px deseados.
    local deseado = U.px(tam)
    local base = deseado * 1000 / Screen:scaleBySize(1000)
    local cara
    for _, nombre in ipairs(FUENTES[tipo] or FUENTES.sans) do
        cara = Font:getFace(nombre, base)
        if cara then break end
    end
    cara = cara or Font:getFace("cfont", base)
    cache_caras[clave] = cara
    return cara
end

-- Texto --------------------------------------------------------------------

--- Una línea; se corta con «…» si supera ancho_max.
function U.linea(texto, tipo, tam, opciones)
    opciones = opciones or {}
    return TextWidget:new{
        text = texto or "",
        face = U.cara(tipo, tam),
        fgcolor = opciones.color or U.NEGRO,
        max_width = opciones.ancho_max,
        padding = 0,
    }
end

--- Párrafo de ancho fijo; con lineas_max se corta con «…».
function U.parrafo(texto, tipo, tam, ancho, opciones)
    opciones = opciones or {}
    local params = {
        text = texto or "",
        face = U.cara(tipo, tam),
        width = ancho,
        fgcolor = opciones.color or U.NEGRO,
        bgcolor = opciones.fondo or U.BLANCO,
        alignment = opciones.alinear or "left",
        line_height = opciones.interlineado or 0.2,
    }
    local caja = TextBoxWidget:new(params)
    if opciones.lineas_max then
        local alto_linea = caja.line_height_px or math.floor((1 + params.line_height) * params.face.size + 0.5)
        local alto_max = alto_linea * opciones.lineas_max
        if caja:getSize().h > alto_max then
            caja:free()
            params.height = alto_max
            params.height_adjust = true
            params.height_overflow_show_ellipsis = true
            caja = TextBoxWidget:new(params)
        end
    end
    return caja
end

-- Espacios y grupos --------------------------------------------------------

function U.hueco_v(n) return VerticalSpan:new{ width = U.px(n) } end
function U.hueco_h(n) return HorizontalSpan:new{ width = U.px(n) } end
function U.hueco_h_px(n) return HorizontalSpan:new{ width = math.max(0, n) } end
function U.hueco_v_px(n) return VerticalSpan:new{ width = math.max(0, n) } end

function U.columna(hijos, alinear)
    local g = VerticalGroup:new{ align = alinear or "left" }
    for _, h in ipairs(hijos) do table.insert(g, h) end
    return g
end

function U.fila(hijos, alinear)
    local g = HorizontalGroup:new{ align = alinear or "center" }
    for _, h in ipairs(hijos) do table.insert(g, h) end
    return g
end

--- Fila con el primer hijo a la izquierda y el segundo a la derecha.
function U.extremos(izq, der, ancho, alinear)
    local libre = ancho - izq:getSize().w - der:getSize().w
    return U.fila({ izq, U.hueco_h_px(libre), der }, alinear or "center")
end

-- Caja: borde, esquinas redondeadas, fondo, relleno y tamaño fijo -----------

local Caja = WidgetContainer:extend{
    ancho = nil, alto = nil,      -- px reales; nil = se ajusta al contenido
    borde = 0, radio = 0,
    fondo = nil, color_borde = nil,
    relleno = 0,                  -- número o { arriba, derecha, abajo, izquierda }
    alinear = "left",             -- "left" | "center" | "right"
    valinear = "top",             -- "top" | "center" | "bottom"
    lados = nil,                  -- { arriba=true, ... } para bordes sueltos (sin radio)
    sombra = 0,                   -- desplazamiento de la sombra gris
}
U.Caja = Caja

function Caja:_rellenos()
    local r = self.relleno or 0
    if type(r) == "number" then return r, r, r, r end
    return r[1] or 0, r[2] or 0, r[3] or 0, r[4] or 0
end

function Caja:getSize()
    local ra, rd, rb, ri = self:_rellenos()
    local b = self.lados and 0 or self.borde
    local c = self[1] and self[1]:getSize() or Geom:new{ w = 0, h = 0 }
    local w = self.ancho or (c.w + ri + rd + 2 * b)
    local h = self.alto or (c.h + ra + rb + 2 * b)
    return Geom:new{ w = w + (self.sombra or 0), h = h + (self.sombra or 0) }
end

function Caja:paintTo(bb, x, y)
    local tam = self:getSize()
    local s = self.sombra or 0
    local w, h = tam.w - s, tam.h - s
    self.dimen = Geom:new{ x = x, y = y, w = w, h = h }
    local b = self.borde or 0
    local color_borde = self.color_borde or U.NEGRO
    if s > 0 then
        bb:paintRoundedRect(x + s, y + s, w, h, U.GRIS_SOMBRA, self.radio)
    end
    if self.lados then
        if self.fondo then bb:paintRect(x, y, w, h, self.fondo) end
        if self.lados.arriba then bb:paintRect(x, y, w, b, color_borde) end
        if self.lados.abajo then bb:paintRect(x, y + h - b, w, b, color_borde) end
        if self.lados.izquierda then bb:paintRect(x, y, b, h, color_borde) end
        if self.lados.derecha then bb:paintRect(x + w - b, y, b, h, color_borde) end
        b = 0
    elseif b > 0 then
        bb:paintRoundedRect(x, y, w, h, color_borde, self.radio)
        bb:paintRoundedRect(x + b, y + b, w - 2 * b, h - 2 * b, self.fondo or U.BLANCO,
            math.max(0, (self.radio or 0) - b))
    elseif self.fondo then
        bb:paintRoundedRect(x, y, w, h, self.fondo, self.radio)
    end
    if not self[1] then return end
    local ra, rd, rb, ri = self:_rellenos()
    local c = self[1]:getSize()
    local ix, iy = x + b + ri, y + b + ra
    local iw, ih = w - 2 * b - ri - rd, h - 2 * b - ra - rb
    if self.alinear == "center" then ix = ix + math.floor((iw - c.w) / 2)
    elseif self.alinear == "right" then ix = ix + iw - c.w end
    if self.valinear == "center" then iy = iy + math.floor((ih - c.h) / 2)
    elseif self.valinear == "bottom" then iy = iy + ih - c.h end
    self[1]:paintTo(bb, ix, iy)
    if self.recortar and (self.radio or 0) > 0 then
        -- Tapa lo que el contenido pintó fuera de las esquinas redondeadas
        -- y vuelve a dibujar el borde por encima.
        local exterior = self.fondo_exterior or U.BLANCO
        local r = math.min(self.radio, math.floor(h / 2), math.floor(w / 2))
        for dy = 0, r - 1 do
            local dist = r - dy - 0.5
            local dx = r - math.floor(math.sqrt(math.max(0, r * r - dist * dist)) + 0.5)
            if dx > 0 then
                bb:paintRect(x, y + dy, dx, 1, exterior)
                bb:paintRect(x + w - dx, y + dy, dx, 1, exterior)
                bb:paintRect(x, y + h - 1 - dy, dx, 1, exterior)
                bb:paintRect(x + w - dx, y + h - 1 - dy, dx, 1, exterior)
            end
        end
        if (self.borde or 0) > 0 then
            bb:paintBorder(x, y, w, h, self.borde, color_borde, r)
        end
    end
end

function U.caja(params, hijo)
    local c = Caja:new(params)
    c[1] = hijo
    return c
end

-- Zona que se puede tocar ---------------------------------------------------

local Tocable = InputContainer:extend{
    al_tocar = nil,
    al_mantener = nil,
}

function Tocable:init()
    self.ges_events = {
        TocarZona = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } },
        MantenerZona = { GestureRange:new{ ges = "hold", range = function() return self.dimen end } },
    }
end

function Tocable:onTocarZona()
    if self.al_tocar then
        self.al_tocar()
        return true
    end
end

function Tocable:onMantenerZona()
    if self.al_mantener then
        self.al_mantener()
        return true
    end
end

function U.tocable(widget, al_tocar, al_mantener)
    return Tocable:new{ widget, al_tocar = al_tocar, al_mantener = al_mantener }
end

-- Barra de progreso redondeada -----------------------------------------------

local Barra = Widget:extend{ ancho = 100, alto = 12, porcentaje = 0, fondo = nil, relleno = nil }

function Barra:getSize() return Geom:new{ w = self.ancho, h = self.alto } end

function Barra:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.ancho, h = self.alto }
    local r = math.floor(self.alto / 2)
    bb:paintRoundedRect(x, y, self.ancho, self.alto, self.fondo or U.GRIS_PISTA, r)
    local p = math.max(0, math.min(1, self.porcentaje or 0))
    local lleno = math.floor(self.ancho * p)
    if lleno > 0 then
        bb:paintRoundedRect(x, y, math.max(lleno, self.alto), self.alto, self.relleno or U.NEGRO, r)
    end
end

function U.barra(ancho, alto, porcentaje, fondo, relleno)
    return Barra:new{ ancho = ancho, alto = alto, porcentaje = porcentaje, fondo = fondo, relleno = relleno }
end

-- Rectángulo lleno (puntos, barras del gráfico, líneas) ----------------------

local Rect = Widget:extend{ ancho = 10, alto = 10, color = nil, radio = 0, borde = 0 }

function Rect:getSize() return Geom:new{ w = self.ancho, h = self.alto } end

function Rect:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.ancho, h = self.alto }
    if self.borde > 0 then
        bb:paintRoundedRect(x, y, self.ancho, self.alto, self.color or U.NEGRO, self.radio)
        bb:paintRoundedRect(x + self.borde, y + self.borde, self.ancho - 2 * self.borde,
            self.alto - 2 * self.borde, U.BLANCO, math.max(0, self.radio - self.borde))
    else
        bb:paintRoundedRect(x, y, self.ancho, self.alto, self.color or U.NEGRO, self.radio)
    end
end

function U.rect(ancho, alto, color, radio, borde)
    return Rect:new{ ancho = ancho, alto = alto, color = color, radio = radio or 0, borde = borde or 0 }
end

-- Íconos dibujados con rectángulos (sin depender de archivos SVG) -----------

local Icono = Widget:extend{ tipo = "buscar", lado = 36, color = nil, nivel = nil, lleno = false, fondo = nil }

function Icono:getSize()
    -- la batería es más ancha que alta
    if self.tipo == "bateria" then return Geom:new{ w = math.floor(self.lado * 1.6), h = self.lado } end
    return Geom:new{ w = self.lado, h = self.lado }
end

local function circulo(bb, cx, cy, r, grosor, color)
    -- Anillo aproximado por filas.
    for dy = -r, r do
        local ext = math.floor(math.sqrt(math.max(0, r * r - dy * dy)) + 0.5)
        local ri = r - grosor
        local int = (math.abs(dy) <= ri) and math.floor(math.sqrt(math.max(0, ri * ri - dy * dy)) + 0.5) or -1
        if int < 0 then
            bb:paintRect(cx - ext, cy + dy, 2 * ext + 1, 1, color)
        else
            bb:paintRect(cx - ext, cy + dy, ext - int, 1, color)
            bb:paintRect(cx + int + 1, cy + dy, ext - int, 1, color)
        end
    end
end

local function linea_gruesa(bb, x0, y0, x1, y1, grosor, color)
    local pasos = math.max(math.abs(x1 - x0), math.abs(y1 - y0))
    local m = math.floor(grosor / 2)
    for i = 0, pasos do
        local t = pasos == 0 and 0 or i / pasos
        local px = math.floor(x0 + (x1 - x0) * t + 0.5)
        local py = math.floor(y0 + (y1 - y0) * t + 0.5)
        bb:paintRect(px - m, py - m, grosor, grosor, color)
    end
end

--- Rellena un polígono convexo (lista de {x, y}) fila por fila.
local function rellenar_poligono(bb, puntos, color)
    local ymin, ymax = math.huge, -math.huge
    for _, p in ipairs(puntos) do
        if p[2] < ymin then ymin = p[2] end
        if p[2] > ymax then ymax = p[2] end
    end
    for fy = ymin, ymax do
        local xa, xb = math.huge, -math.huge
        for n = 1, #puntos do
            local a, b = puntos[n], puntos[n % #puntos + 1]
            if (a[2] <= fy and b[2] >= fy) or (b[2] <= fy and a[2] >= fy) then
                local px = (a[2] == b[2]) and a[1] or (a[1] + (b[1] - a[1]) * (fy - a[2]) / (b[2] - a[2]))
                if a[2] == b[2] then
                    xa, xb = math.min(xa, a[1], b[1]), math.max(xb, a[1], b[1])
                else
                    xa, xb = math.min(xa, px), math.max(xb, px)
                end
            end
        end
        if xb >= xa then bb:paintRect(math.floor(xa + 0.5), fy, math.floor(xb - xa + 0.5) + 1, 1, color) end
    end
end

function Icono:paintTo(bb, x, y)
    local tam = self:getSize()
    self.dimen = Geom:new{ x = x, y = y, w = tam.w, h = tam.h }
    local l = self.lado
    local c = self.color or U.NEGRO
    local g = math.max(2, math.floor(l / 11))
    if self.tipo == "bateria" then
        -- Pila acostada: contorno, borne a la derecha y relleno según el nivel (0-100).
        local w, h = tam.w, math.floor(l * 0.62)
        local by = y + math.floor((l - h) / 2)
        local borne = math.max(2, math.floor(l * 0.12))
        local cuerpo = w - borne
        bb:paintRect(x, by, cuerpo, h, c)
        bb:paintRect(x + g, by + g, cuerpo - 2 * g, h - 2 * g, U.BLANCO)
        bb:paintRect(x + cuerpo, by + math.floor(h * 0.3), borne, h - 2 * math.floor(h * 0.3), c)
        local nivel = math.max(0, math.min(100, self.nivel or 0))
        local interior = cuerpo - 4 * g
        local lleno = math.floor(interior * nivel / 100 + 0.5)
        if nivel > 0 then lleno = math.max(lleno, g) end
        bb:paintRect(x + 2 * g, by + 2 * g, lleno, h - 4 * g, c)
    elseif self.tipo == "wifi" or self.tipo == "sin_wifi" then
        -- Tres arcos y un punto; sin wifi: los mismos en gris y una raya cruzada.
        local cx, cy = x + math.floor(l / 2), y + math.floor(l * 0.86)
        local col = self.tipo == "wifi" and c or U.GRIS_MEDIO
        for _, r in ipairs({ 0.3, 0.55, 0.8 }) do
            local radio = l * r
            local pasos = math.max(12, math.floor(radio * 2))
            for i = 0, pasos do
                local a = -math.pi * 0.75 + (math.pi * 0.5) * i / pasos
                local px = math.floor(cx + radio * math.cos(a) + 0.5)
                local py = math.floor(cy + radio * math.sin(a) + 0.5)
                bb:paintRect(px - math.floor(g / 2), py - math.floor(g / 2), g, g, col)
            end
        end
        local p = math.max(3, math.floor(g * 1.6))
        bb:paintRoundedRect(cx - math.floor(p / 2), cy - math.floor(p / 2), p, p, col, math.floor(p / 2))
        if self.tipo == "sin_wifi" then
            linea_gruesa(bb, x + g, y + g, x + l - g, y + l - g, g, c)
        end
    elseif self.tipo == "buscar" then
        local r = math.floor(l * 0.3)
        circulo(bb, x + math.floor(l * 0.42), y + math.floor(l * 0.42), r, g, c)
        linea_gruesa(bb, x + math.floor(l * 0.64), y + math.floor(l * 0.64), x + l - g, y + l - g, g, c)
    elseif self.tipo == "derecha" or self.tipo == "izquierda" or self.tipo == "abajo" then
        local m = math.floor(l / 2)
        local a = math.floor(l * 0.3)
        if self.tipo == "derecha" then
            linea_gruesa(bb, x + m - a / 2, y + m - a, x + m + a / 2, y + m, g, c)
            linea_gruesa(bb, x + m + a / 2, y + m, x + m - a / 2, y + m + a, g, c)
        elseif self.tipo == "izquierda" then
            linea_gruesa(bb, x + m + a / 2, y + m - a, x + m - a / 2, y + m, g, c)
            linea_gruesa(bb, x + m - a / 2, y + m, x + m + a / 2, y + m + a, g, c)
        else
            linea_gruesa(bb, x + m - a, y + m - a / 2, x + m, y + m + a / 2, g, c)
            linea_gruesa(bb, x + m, y + m + a / 2, x + m + a, y + m - a / 2, g, c)
        end
    elseif self.tipo == "play" then
        for fila = 0, l - 1 do
            local ancho = math.floor((1 - math.abs(fila - l / 2) / (l / 2)) * l * 0.8)
            bb:paintRect(x + math.floor(l * 0.15), y + fila, ancho, 1, c)
        end
    elseif self.tipo == "otro" then
        local r = math.floor(l * 0.38)
        circulo(bb, x + math.floor(l / 2), y + math.floor(l / 2), r, g, c)
        bb:paintRect(x + math.floor(l / 2), y, math.floor(l / 2), math.floor(l / 2), U.BLANCO)
        linea_gruesa(bb, x + math.floor(l / 2), y + math.floor(l / 2) - r, x + math.floor(l * 0.8), y + math.floor(l / 2) - r, g, c)
        linea_gruesa(bb, x + math.floor(l * 0.8), y + math.floor(l / 2) - r, x + math.floor(l * 0.8), y + math.floor(l * 0.4), g, c)
    elseif self.tipo == "enviar" then
        linea_gruesa(bb, x + g, y + l - g, x + l - g, y + g, g, c)
        bb:paintRect(x + math.floor(l * 0.4), y, l - math.floor(l * 0.4), g, c)
        bb:paintRect(x + l - g, y, g, l - math.floor(l * 0.4), c)
    elseif self.tipo == "cerrar" then
        linea_gruesa(bb, x + g, y + g, x + l - g, y + l - g, g, c)
        linea_gruesa(bb, x + l - g, y + g, x + g, y + l - g, g, c)
    elseif self.tipo == "hecho" then
        bb:paintRoundedRect(x, y, l, l, c, math.floor(l / 2))
        linea_gruesa(bb, x + math.floor(l * 0.28), y + math.floor(l * 0.52), x + math.floor(l * 0.44), y + math.floor(l * 0.68), g, U.BLANCO)
        linea_gruesa(bb, x + math.floor(l * 0.44), y + math.floor(l * 0.68), x + math.floor(l * 0.74), y + math.floor(l * 0.34), g, U.BLANCO)
    elseif self.tipo == "pendiente" then
        circulo(bb, x + math.floor(l / 2), y + math.floor(l / 2), math.floor(l / 2) - 1, g, c)
    elseif self.tipo == "dado" then
        bb:paintRoundedRect(x, y, l, l, c, math.floor(l / 5))
        bb:paintRoundedRect(x + g, y + g, l - 2 * g, l - 2 * g, U.BLANCO, math.floor(l / 5) - g)
        local p = math.max(3, math.floor(l / 8))
        for _, pos in ipairs({ { 0.3, 0.3 }, { 0.7, 0.3 }, { 0.5, 0.5 }, { 0.3, 0.7 }, { 0.7, 0.7 } }) do
            bb:paintRoundedRect(x + math.floor(l * pos[1]) - math.floor(p / 2), y + math.floor(l * pos[2]) - math.floor(p / 2), p, p, c, math.floor(p / 2))
        end
    elseif self.tipo == "menu" then
        -- Tres barras, como el botón de menú de KOReader.
        for i = 0, 2 do
            local fy = y + math.floor(l * (0.2 + i * 0.28))
            bb:paintRect(x, fy, l, g, c)
        end
    elseif self.tipo == "lista" then
        for i = 0, 2 do
            local fy = y + math.floor(l * (0.22 + i * 0.28))
            bb:paintRect(x, fy, g, g, c)
            bb:paintRect(x + math.floor(l * 0.28), fy, l - math.floor(l * 0.28), g, c)
        end
    elseif self.tipo == "mosaico" then
        local t = math.floor(l * 0.42)
        for _, pos in ipairs({ { 0, 0 }, { l - t, 0 }, { 0, l - t }, { l - t, l - t } }) do
            bb:paintRoundedRect(x + pos[1], y + pos[2], t, t, c, math.floor(t / 5))
            bb:paintRoundedRect(x + pos[1] + g, y + pos[2] + g, t - 2 * g, t - 2 * g, U.BLANCO, 0)
        end
    elseif self.tipo == "casa" then
        -- Casa con chimenea (como fi-br-house-chimney): trazo grueso; llena si está activa.
        local fx = self.fondo or U.BLANCO
        local G = math.max(3, math.floor(l / 9))
        local function X(f) return x + math.floor(l * f + 0.5) end
        local function Y(f) return y + math.floor(l * f + 0.5) end
        local techo = { { X(0.5), Y(0.06) }, { X(0.95), Y(0.47) }, { X(0.05), Y(0.47) } }
        if self.lleno then
            rellenar_poligono(bb, techo, c)
            bb:paintRect(X(0.68), Y(0.1), X(0.84) - X(0.68), Y(0.36) - Y(0.1), c)
            bb:paintRoundedRect(X(0.16), Y(0.4), X(0.84) - X(0.16), Y(0.94) - Y(0.4), c, math.floor(l / 10))
            bb:paintRoundedRect(X(0.4), Y(0.62), X(0.6) - X(0.4), Y(0.94) - Y(0.62), fx, math.floor(l / 12))
            bb:paintRect(X(0.4), Y(0.84), X(0.6) - X(0.4), Y(0.94) - Y(0.84), fx)
        else
            linea_gruesa(bb, X(0.07), Y(0.46), X(0.5), Y(0.07), G, c)
            linea_gruesa(bb, X(0.5), Y(0.07), X(0.93), Y(0.46), G, c)
            -- chimenea
            bb:paintRect(X(0.7), Y(0.1), G, Y(0.3) - Y(0.1), c)
            bb:paintRect(X(0.84) - G, Y(0.1), G, Y(0.38) - Y(0.1), c)
            bb:paintRect(X(0.7), Y(0.1), X(0.84) - X(0.7), G, c)
            -- cuerpo
            bb:paintRect(X(0.17), Y(0.42), G, Y(0.94) - Y(0.42), c)
            bb:paintRect(X(0.83) - G, Y(0.42), G, Y(0.94) - Y(0.42), c)
            bb:paintRoundedRect(X(0.17), Y(0.94) - G, X(0.83) - X(0.17), G, c, math.floor(G / 2))
            -- puerta
            bb:paintRect(X(0.4), Y(0.66), G, Y(0.94) - Y(0.66), c)
            bb:paintRect(X(0.6) - G, Y(0.66), G, Y(0.94) - Y(0.66), c)
            bb:paintRoundedRect(X(0.4), Y(0.64), X(0.6) - X(0.4), G, c, math.floor(G / 2))
        end
    elseif self.tipo == "libros" then
        -- Dos libros de pie y uno inclinado (como fi-rs-books): trazo fino y esquinas rectas.
        local fx = self.fondo or U.BLANCO
        local G = math.max(2, math.floor(l / 13))
        local function X(f) return x + math.floor(l * f + 0.5) end
        local function Y(f) return y + math.floor(l * f + 0.5) end
        local function libro_de_pie(x0, y0, x1, y1)
            if self.lleno then
                bb:paintRect(X(x0), Y(y0), X(x1) - X(x0), Y(y1) - Y(y0), c)
                local m = math.max(1, math.floor(G / 3))
                bb:paintRect(X(x0) + m, Y(y0 + 0.14), X(x1) - X(x0) - 2 * m, G, fx)
                bb:paintRect(X(x0) + m, Y(y1 - 0.16), X(x1) - X(x0) - 2 * m, G, fx)
            else
                bb:paintRect(X(x0), Y(y0), X(x1) - X(x0), Y(y1) - Y(y0), c)
                bb:paintRect(X(x0) + G, Y(y0) + G, X(x1) - X(x0) - 2 * G, Y(y1) - Y(y0) - 2 * G, fx)
                bb:paintRect(X(x0), Y(y0 + 0.14), X(x1) - X(x0), G, c)
                bb:paintRect(X(x0), Y(y1 - 0.16), X(x1) - X(x0), G, c)
            end
        end
        libro_de_pie(0.04, 0.08, 0.28, 0.94)
        libro_de_pie(0.32, 0.2, 0.54, 0.94)
        local inclinado = { { X(0.58), Y(0.9) }, { X(0.75), Y(0.97) }, { X(0.97), Y(0.32) }, { X(0.8), Y(0.25) } }
        if self.lleno then
            rellenar_poligono(bb, inclinado, c)
        else
            for n = 1, 4 do
                local a, b = inclinado[n], inclinado[n % 4 + 1]
                linea_gruesa(bb, a[1], a[2], b[1], b[2], G, c)
            end
        end
    elseif self.tipo == "prensa" then
        -- Periódico con la hoja de atrás asomando a la izquierda (como fi-rr-newspaper).
        local fx = self.fondo or U.BLANCO
        local G = math.max(2, math.floor(l / 12))
        local function X(f) return x + math.floor(l * f + 0.5) end
        local function Y(f) return y + math.floor(l * f + 0.5) end
        local r = math.floor(l / 7)
        -- Primero la hoja de atrás, luego la de delante encima (con un filo del fondo si va llena).
        if self.lleno then
            bb:paintRoundedRect(X(0.02), Y(0.3), X(0.3) - X(0.02), Y(0.9) - Y(0.3), c, r)
            bb:paintRoundedRect(X(0.2) - G, Y(0.1) - G, X(0.98) - X(0.2) + 2 * G, Y(0.9) - Y(0.1) + 2 * G, fx, r + G)
            bb:paintRoundedRect(X(0.2), Y(0.1), X(0.98) - X(0.2), Y(0.9) - Y(0.1), c, r)
        else
            bb:paintRoundedRect(X(0.02), Y(0.3), X(0.3) - X(0.02), Y(0.9) - Y(0.3), c, r)
            bb:paintRoundedRect(X(0.02) + G, Y(0.3) + G, X(0.3) - X(0.02) - 2 * G, Y(0.9) - Y(0.3) - 2 * G,
                fx, math.max(0, r - G))
            bb:paintRoundedRect(X(0.2), Y(0.1), X(0.98) - X(0.2), Y(0.9) - Y(0.1), c, r)
            bb:paintRoundedRect(X(0.2) + G, Y(0.1) + G, X(0.98) - X(0.2) - 2 * G, Y(0.9) - Y(0.1) - 2 * G,
                fx, math.max(0, r - G))
        end
        local tinta = self.lleno and fx or c
        bb:paintRoundedRect(X(0.35), Y(0.26), X(0.56) - X(0.35), Y(0.47) - Y(0.26), tinta, math.floor(G / 2))
        bb:paintRoundedRect(X(0.63), Y(0.28), X(0.84) - X(0.63), G, tinta, math.floor(G / 2))
        bb:paintRoundedRect(X(0.63), Y(0.43), X(0.84) - X(0.63), G, tinta, math.floor(G / 2))
        bb:paintRoundedRect(X(0.35), Y(0.6), X(0.84) - X(0.35), G, tinta, math.floor(G / 2))
        bb:paintRoundedRect(X(0.35), Y(0.74), X(0.84) - X(0.35), G, tinta, math.floor(G / 2))
    elseif self.tipo == "cita" then
        -- Comillas arriba a la izquierda y renglones (como fi-br-block-quote); trazo grueso.
        local G = math.max(3, math.floor(l / 9))
        local function X(f) return x + math.floor(l * f + 0.5) end
        local function Y(f) return y + math.floor(l * f + 0.5) end
        local d = math.floor(l * 0.2)
        for _, cx in ipairs({ 0.05, 0.31 }) do
            bb:paintRoundedRect(X(cx), Y(0.2), d, d, c, math.floor(d / 2))
            linea_gruesa(bb, X(cx) + math.floor(G / 2), Y(0.2) + math.floor(d / 2),
                X(cx) + math.floor(d * 0.75), Y(0.06), G, c)
        end
        local function renglon(x0, x1, fy)
            bb:paintRoundedRect(X(x0), Y(fy) - math.floor(G / 2), X(x1) - X(x0), G, c, math.floor(G / 2))
        end
        renglon(0.62, 0.96, 0.16)
        renglon(0.62, 0.96, 0.38)
        renglon(0.05, 0.96, 0.62)
        renglon(0.05, 0.96, 0.84)
    end
end

function U.icono(tipo, lado, color, nivel, lleno, fondo)
    return Icono:new{ tipo = tipo, lado = U.px(lado), color = color, nivel = nivel, lleno = lleno, fondo = fondo }
end

-- Botones -------------------------------------------------------------------

--- Botón en forma de píldora.
-- opciones: negro (bool), alto (px de diseño), ancho (px reales), icono, tam (texto)
function U.boton(texto, al_tocar, opciones)
    opciones = opciones or {}
    local negro = opciones.negro
    local fg = negro and U.BLANCO or U.NEGRO
    if opciones.invertido_sobre_negro then fg = U.NEGRO end
    local alto = U.px(opciones.alto or 84)
    local contenido = {}
    if opciones.icono then
        table.insert(contenido, U.icono(opciones.icono, opciones.lado_icono or 26, fg))
        if texto and texto ~= "" then table.insert(contenido, U.hueco_h(14)) end
    end
    if texto and texto ~= "" then
        table.insert(contenido, U.linea(texto, "sans_neg", opciones.tam or 32, { color = fg }))
    end
    local interior = U.fila(contenido)
    local ancho = opciones.ancho or (interior:getSize().w + 2 * U.px(opciones.relleno_h or 36) + 2 * U.px(3))
    local fondo = negro and U.NEGRO or U.BLANCO
    if opciones.invertido_sobre_negro then fondo = U.BLANCO end
    local c = U.caja({
        ancho = ancho, alto = alto, borde = U.px(3), radio = math.floor(alto / 2),
        fondo = fondo, color_borde = opciones.color_borde or (opciones.invertido_sobre_negro and U.BLANCO or U.NEGRO),
        alinear = "center", valinear = "center",
    }, interior)
    return U.tocable(c, al_tocar)
end

--- Botón redondo con ícono.
function U.circulo(icono, al_tocar, opciones)
    opciones = opciones or {}
    local lado = U.px(opciones.lado or 84)
    local c = U.caja({
        ancho = lado, alto = lado, borde = U.px(3), radio = math.floor(lado / 2),
        fondo = opciones.fondo or U.BLANCO, color_borde = opciones.color_borde,
        alinear = "center", valinear = "center",
    }, U.icono(icono, opciones.lado_icono or 34, opciones.color_icono))
    return U.tocable(c, al_tocar)
end

-- Portada: imagen real del caché de KOReader o portada tipográfica ----------

local ESTILOS = {
    { fondo = U.NEGRO, texto = U.BLANCO },
    { fondo = U.BLANCO, texto = U.NEGRO },
    { fondo = U.GRIS_MEDIO, texto = U.BLANCO },
    { fondo = U.GRIS_PORTADA, texto = U.NEGRO },
}

local function hash(s)
    local h = 0
    for i = 1, #(s or "") do h = (h * 31 + s:byte(i)) % 1000003 end
    return h
end

-- Lomos de libros en una repisa (al estilo de la vista de lomos de Bookshelf) -------

--- Pinta un TextWidget girado 90° (se lee de arriba abajo, con la parte alta de las
--- letras hacia la derecha) ocupando, ya girado, el rectángulo que empieza en x, y.
--- El simulador no tiene Blitbuffer.new: ahí solo se marca el punto.
function U.texto_vertical(bb, tw, x, y, fondo)
    if not Blitbuffer.new then
        bb:paintRect(x, y, 1, 1, tw.fgcolor or U.NEGRO)
        return
    end
    local s = tw:getSize()
    if s.w <= 0 or s.h <= 0 then return end
    local tmp = Blitbuffer.new(s.w, s.h, bb:getType())
    tmp:fill(fondo or U.BLANCO)
    tw:paintTo(tmp, 0, 0)
    local rot = tmp:rotatedCopy(270)
    bb:blitFrom(rot, x, y, 0, 0, rot:getWidth(), rot:getHeight())
    rot:free()
    tmp:free()
end

local TONOS_LOMO = { U.NEGRO, Blitbuffer.Color8(0x4A), Blitbuffer.Color8(0x26), Blitbuffer.Color8(0x66) }

local Lomo = Widget:extend{ libro = nil, ancho = 40, alto = 150, tono = nil }

function Lomo:init()
    local pad = U.px(10)
    local largo = self.alto - 2 * pad - U.px(10)
    self.titulo = U.linea(self.libro.titulo or "", "sans_neg", 12,
        { color = U.BLANCO, ancho_max = math.floor(largo * 0.66) })
    self.autor = U.linea(self.libro.autor or "", "sans", 9,
        { color = U.GRIS_CLARO, ancho_max = math.floor(largo * 0.30) })
end

function Lomo:getSize() return Geom:new{ w = self.ancho, h = self.alto } end

function Lomo:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.ancho, h = self.alto }
    local fondo = self.tono or U.NEGRO
    local b = U.px(2)
    bb:paintRect(x, y, self.ancho, self.alto, fondo)
    -- Canto de arriba: dos filetes claros, como en los lomos de tela.
    local f = U.px(2)
    bb:paintRect(x + b, y + U.px(7), self.ancho - 2 * b, f, U.GRIS_CLARO)
    bb:paintRect(x + b, y + U.px(12), self.ancho - 2 * b, f, U.GRIS_CLARO)
    bb:paintBorder(x, y, self.ancho, self.alto, b, U.NEGRO, 0)
    -- Título desde arriba y autor al pie, centrados a lo ancho.
    local st, sa = self.titulo:getSize(), self.autor:getSize()
    U.texto_vertical(bb, self.titulo, x + math.floor((self.ancho - st.h) / 2), y + U.px(20), fondo)
    U.texto_vertical(bb, self.autor, x + math.floor((self.ancho - sa.h) / 2),
        y + self.alto - U.px(10) - sa.w, fondo)
end

function Lomo:free()
    if self.titulo then self.titulo:free() end
    if self.autor then self.autor:free() end
end

--- Repisa con los lomos de pie (alineados abajo), tantos como quepan en `ancho_max`.
--- El grosor sale de las páginas si se conocen; la altura y el tono, del título.
--- al_tocar(libro) se llama al tocar un lomo. Devuelve el widget y cuántos caben.
function U.repisa(libros, ancho_max, alto_max, al_tocar)
    local sep = U.px(3)
    local fila = U.fila({}, "bottom")
    local usado, n = 0, 0
    for i, libro in ipairs(libros) do
        local h = hash(libro.ruta or libro.titulo or tostring(i))
        local grueso
        if libro.paginas and libro.paginas > 0 then
            grueso = math.max(30, math.min(52, 26 + math.floor(libro.paginas / 25)))
        else
            grueso = 34 + h % 11
        end
        local ancho = U.px(grueso)
        if usado + (n > 0 and sep or 0) + ancho > ancho_max then break end
        local alto = math.floor(alto_max * (0.84 + (h % 17) / 100))
        local lomo = Lomo:new{ libro = libro, ancho = ancho, alto = alto,
            tono = TONOS_LOMO[(h % #TONOS_LOMO) + 1] }
        if n > 0 then table.insert(fila, U.hueco_h_px(sep)) end
        table.insert(fila, al_tocar and U.tocable(lomo, function() al_tocar(libro) end) or lomo)
        usado = usado + (n > 0 and sep or 0) + ancho
        n = n + 1
    end
    if n == 0 then return nil, 0 end
    local tabla = U.px(6)
    return U.columna({
        U.caja({ alto = alto_max, valinear = "bottom" }, U.fila({ U.hueco_h_px(U.px(8)), fila }, "bottom")),
        U.rect(usado + 2 * U.px(8), tabla, U.NEGRO, U.px(2)),
    }), n
end

--- libro: { titulo, autor, ruta, portada_bb? }
-- ancho, alto: px reales. opciones: tam_titulo (px de diseño), sombra (px reales)
function U.portada(libro, ancho, alto, opciones)
    opciones = opciones or {}
    local borde = U.px(opciones.borde or 3)
    local radio = U.px(opciones.radio or 8)
    if libro.portada_bb then
        -- Cada portada dibuja una copia: si la imagen ya tiene el tamaño pedido, ImageWidget
        -- no la escala pero la marca para liberar, y al cerrar la vista liberaba la portada
        -- compartida del libro (se veía rota al volver al inicio o a la ficha).
        local img = ImageWidget:new{
            image = libro.portada_bb:copy(),
            image_disposable = true,
            width = ancho - 2 * borde,
            height = alto - 2 * borde,
            scale_factor = 0, -- ajusta conservando proporción
        }
        return U.caja({
            ancho = ancho, alto = alto, borde = borde, radio = radio, fondo = U.BLANCO,
            alinear = "center", valinear = "center", sombra = opciones.sombra or 0,
        }, img)
    end
    local estilo = ESTILOS[(hash(libro.ruta or libro.titulo) % #ESTILOS) + 1]
    if opciones.estilo then estilo = ESTILOS[opciones.estilo] end
    local rel = U.px(opciones.relleno or 16)
    local interior_w = ancho - 2 * borde - 2 * rel
    local tam = opciones.tam_titulo or 30
    local autor = U.linea(U.mayusculas(libro.autor or ""), "sans_neg", opciones.tam_autor or 16,
        { color = estilo.texto, ancho_max = interior_w })
    local titulo = U.parrafo(libro.titulo, "serif_neg", tam, interior_w,
        { color = estilo.texto, fondo = estilo.fondo, lineas_max = opciones.lineas_titulo or 4, interlineado = 0.05 })
    local libre = alto - 2 * borde - 2 * rel - autor:getSize().h - titulo:getSize().h
    local contenido = U.columna({ autor, U.hueco_v_px(math.max(0, libre)), titulo })
    return U.caja({
        ancho = ancho, alto = alto, borde = borde, radio = radio,
        fondo = estilo.fondo, color_borde = opciones.color_borde or U.NEGRO,
        relleno = rel, sombra = opciones.sombra or 0,
    }, contenido)
end

-- Barra de secciones inferior ----------------------------------------------

U.SECCIONES = {
    { id = "inicio", texto = "Inicio", icono = "casa" },
    { id = "libros", texto = "Libros", icono = "libros" },
    { id = "rss", texto = "Prensa", icono = "prensa" },
    { id = "notas", texto = "Notas", icono = "cita" },
}

--- Barra inferior discreta: solo íconos; la sección activa va dentro de una píldora negra
--- con el ícono lleno en blanco, y las demás en contorno gris. Sin marco alrededor.
function U.barra_secciones(ancho, activa, al_elegir)
    local alto = U.px(76)
    local pildora_w, pildora_h = U.px(150), U.px(68)
    local lado = 40
    local n = #U.SECCIONES
    local total = math.min(ancho, U.px(820))
    local g = U.fila({}, "center")
    local usado = 0
    for i, s in ipairs(U.SECCIONES) do
        local w = (i == n) and (total - usado) or math.floor(total / n)
        usado = usado + w
        local es_activa = (s.id == activa)
        local icono = es_activa
            and U.icono(s.icono, lado, U.BLANCO, nil, true, U.NEGRO)
            or U.icono(s.icono, lado, U.GRIS_MEDIO, nil, false, U.BLANCO)
        local dentro = es_activa
            and U.caja({ ancho = pildora_w, alto = pildora_h, fondo = U.NEGRO,
                radio = math.floor(pildora_h / 2), alinear = "center", valinear = "center" }, icono)
            or icono
        local celda = U.caja({ ancho = w, alto = alto, alinear = "center", valinear = "center" }, dentro)
        table.insert(g, U.tocable(celda, function() al_elegir(s.id) end))
    end
    return U.caja({ ancho = ancho, alto = alto, alinear = "center", valinear = "center" }, g)
end

-- Puntos de página ----------------------------------------------------------

function U.puntos(total, actual, texto)
    local hijos = {}
    for i = 1, total do
        local lado = U.px(18)
        if i == actual then
            table.insert(hijos, U.rect(lado, lado, U.NEGRO, math.floor(lado / 2)))
        else
            table.insert(hijos, U.rect(lado, lado, U.NEGRO, math.floor(lado / 2), U.px(3)))
        end
        table.insert(hijos, U.hueco_h(14))
    end
    if texto then
        table.insert(hijos, U.linea(texto, "sans_neg", 26))
    end
    -- Mismo alto con o sin texto, para que lo de debajo (la barra de íconos) no se mueva.
    local alto = U.linea("Ág", "sans_neg", 26):getSize().h
    return U.caja({ alto = alto, valinear = "center" }, U.fila(hijos, "center"))
end

local MAYUS = { ["á"] = "Á", ["é"] = "É", ["í"] = "Í", ["ó"] = "Ó", ["ú"] = "Ú", ["ü"] = "Ü", ["ñ"] = "Ñ",
    ["à"] = "À", ["è"] = "È", ["ò"] = "Ò", ["ç"] = "Ç", ["â"] = "Â", ["ê"] = "Ê", ["ô"] = "Ô" }

--- Mayúsculas que respetan tildes (string.upper solo cambia ASCII).
function U.mayusculas(texto)
    return (texto:upper():gsub("\xC3[\x80-\xBF]", MAYUS))
end

--- Etiqueta en mayúsculas (24 px, negrita).
function U.etiqueta(texto, color, tam)
    return U.linea(U.mayusculas(texto), "sans_neg", tam or 24, { color = color })
end

return U
