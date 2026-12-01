--[[
Botón «‹ RSS» dentro del lector, solo en las noticias de News downloader.

No es una ventana encima del lector (eso bloquearía los toques al libro):
se dibuja como módulo de la vista del lector, igual que la barra inferior de
KOReader, y tiene su propia zona de toque, que gana a pasar página, abrir los
menús y la esquina superior izquierda solo dentro del botón.
]]

local Geom = require("ui/geometry")
local Widget = require("ui/widget/widget")
local Screen = require("device").screen
local U = require("bib_ui")

local M = {}

M.ID = "biblioteca_volver_rss"

local Capa = Widget:extend{ boton = nil, bx = 0, by = 0 }

function Capa:getSize() return Geom:new{ w = 0, h = 0 } end

function Capa:paintTo(bb, x, y)
    self.boton:paintTo(bb, x + self.bx, y + self.by)
end

--- ¿Es una noticia de News downloader?
function M.es_noticia(ruta)
    if type(ruta) ~= "string" then return false end
    local ok, D = pcall(require, "bib_datos")
    if not ok then return false end
    local carpeta = D.rss_carpeta()
    return carpeta ~= "" and ruta:sub(1, #carpeta) == carpeta
end

--- Pone el botón en el lector. `al_tocar` se llama al tocarlo.
function M.instalar(ui, al_tocar)
    if not (ui and ui.view and ui.view.registerViewModule and ui.registerTouchZones) then return false end
    local boton = U.boton("RSS", nil, { icono = "izquierda", lado_icono = 22, alto = 56, tam = 24, relleno_h = 20 })
    local bx, by = U.px(16), U.px(16)
    local tam = boton:getSize()
    local W, H = Screen:getWidth(), Screen:getHeight()
    local m = U.px(8) -- un poco de margen para acertar con el dedo
    ui:registerTouchZones({ {
        id = M.ID,
        ges = "tap",
        screen_zone = {
            ratio_x = math.max(0, bx - m) / W, ratio_y = math.max(0, by - m) / H,
            ratio_w = (tam.w + 2 * m) / W, ratio_h = (tam.h + 2 * m) / H,
        },
        overrides = {
            "readerhighlight_tap", "readerlink_tap", "tap_forward", "tap_backward",
            "readermenu_tap", "readermenu_ext_tap", "readerconfigmenu_tap", "readerconfigmenu_ext_tap",
            "readerfooter_tap", "tap_top_left_corner",
        },
        handler = function()
            al_tocar()
            return true
        end,
    } })
    ui.view:registerViewModule(M.ID, Capa:new{ boton = boton, bx = bx, by = by })
    return true
end

return M
