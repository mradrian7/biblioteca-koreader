--[[
Biblioteca: pantalla de inicio propia para KOReader en el Kindle 11.

- Se abre al iniciar KOReader y al cerrar un libro (se puede desactivar).
- También desde el menú: Herramientas → Biblioteca, o con un gesto
  (acción «Biblioteca: abrir»).
- Para salir al explorador de archivos: botón ☰ arriba a la derecha → «Explorador de archivos».
- Al leer una noticia del RSS hay un botón «‹ RSS» arriba a la izquierda que
  vuelve a la lista, en la misma categoría y página.
- Bloqueo con PIN (bib_bloqueo.lua): se pone y se quita desde el menú ☰.
]]

local Dispatcher = require("dispatcher")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")

local Biblioteca = WidgetContainer:extend{
    name = "biblioteca",
    is_doc_only = false,
}

function Biblioteca:onDispatcherRegisterActions()
    Dispatcher:registerAction("biblioteca_abrir", {
        category = "none", event = "AbrirBiblioteca", title = "Biblioteca: abrir", general = true,
    })
end

function Biblioteca:init()
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
    local es_explorador = self.ui.document == nil
    local pantalla = package.loaded["bib_pantalla"]
    local regreso = type(pantalla) == "table" and pantalla.regreso
    if es_explorador and (G_reader_settings:nilOrTrue("biblioteca_al_iniciar") or regreso) then
        UIManager:nextTick(function() self:onAbrirBiblioteca() end)
    end
    -- Bloqueo con PIN: se pide una vez al abrir KOReader (después de abrir la Biblioteca,
    -- y queda encima de todo) y luego al despertar (onResume).
    local okb, Bloqueo = pcall(require, "bib_bloqueo")
    if okb and not Bloqueo.arranque_hecho then
        Bloqueo.arranque_hecho = true
        if Bloqueo.activo() then UIManager:nextTick(function() Bloqueo.bloquear() end) end
    end
end

--- Al despertar el Kindle: si hay PIN, se muestra el teclado antes de que se repinte la
--- pantalla (KOReader cierra el salvapantallas y repinta en el siguiente ciclo).
function Biblioteca:onResume()
    local ok, Bloqueo = pcall(require, "bib_bloqueo")
    if ok then
        local ok2, err = pcall(Bloqueo.bloquear)
        if not ok2 then logger.err("Biblioteca: no se pudo mostrar el bloqueo", err) end
    end
end

--- En el lector: si es una noticia del RSS, pone el botón «‹ RSS» arriba a la izquierda.
function Biblioteca:onReaderReady()
    local doc = self.ui and self.ui.document
    if not doc then return end
    local ok, Volver = pcall(require, "bib_volver")
    if not ok or not Volver.es_noticia(doc.file) then return end
    local ok2, err = pcall(Volver.instalar, self.ui, function()
        local okp, Pantalla = pcall(require, "bib_pantalla")
        if okp and not Pantalla.regreso then
            Pantalla.regreso = { vista = "rss", estado = { pagina = 1 } }
        end
        -- Cierra la noticia; al volver al explorador se abre la Biblioteca en el RSS.
        self.ui:onHome()
    end)
    if not ok2 then logger.warn("Biblioteca: no se pudo poner el botón «RSS»", err) end
end

function Biblioteca:onAbrirBiblioteca()
    local ok, Pantalla = pcall(require, "bib_pantalla")
    if not ok then
        logger.err("Biblioteca: no se pudo cargar", Pantalla)
        UIManager:show(InfoMessage:new{ text = "Biblioteca: no se pudo cargar el plugin.\n" .. tostring(Pantalla) })
        return true
    end
    if Pantalla.instancia then return true end
    local ok2, pantalla = pcall(Pantalla.new, Pantalla, { ui = self.ui })
    if not ok2 then
        logger.err("Biblioteca: error al abrir", pantalla)
        UIManager:show(InfoMessage:new{ text = "Biblioteca: error al abrir.\n" .. tostring(pantalla) })
        return true
    end
    UIManager:show(pantalla, "full")
    return true
end

function Biblioteca:addToMainMenu(menu_items)
    menu_items.biblioteca = {
        text = "Biblioteca",
        sorting_hint = "tools",
        sub_item_table = {
            {
                text = "Abrir la Biblioteca",
                callback = function() self:onAbrirBiblioteca() end,
            },
            {
                text = "Abrir al iniciar KOReader y al cerrar un libro",
                checked_func = function() return G_reader_settings:nilOrTrue("biblioteca_al_iniciar") end,
                callback = function()
                    G_reader_settings:flipNilOrTrue("biblioteca_al_iniciar")
                end,
            },
            {
                text_func = function()
                    local n = require("bib_datos").nombre()
                    return "Nombre en el saludo: " .. (n ~= "" and n or "ninguno")
                end,
                keep_menu_open = true,
                callback = function(touchmenu_instance)
                    local InputDialog = require("ui/widget/inputdialog")
                    local dialogo
                    dialogo = InputDialog:new{
                        title = "Nombre en el saludo (vacío = sin nombre)",
                        input = require("bib_datos").nombre(),
                        buttons = { {
                            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialogo) end },
                            { text = "Guardar", is_enter_default = true, callback = function()
                                local n = dialogo:getInputText():gsub("^%s+", ""):gsub("%s+$", "")
                                G_reader_settings:saveSetting("biblioteca_nombre", n)
                                UIManager:close(dialogo)
                                if touchmenu_instance then touchmenu_instance:updateItems() end
                            end },
                        } },
                    }
                    UIManager:show(dialogo)
                    dialogo:onShowKeyboard()
                end,
            },
            {
                text_func = function()
                    return "Carpeta de libros: " .. require("bib_datos").raiz()
                end,
                keep_menu_open = true,
                callback = function(touchmenu_instance)
                    local PathChooser = require("ui/widget/pathchooser")
                    UIManager:show(PathChooser:new{
                        select_file = false,
                        show_files = false,
                        path = require("bib_datos").raiz(),
                        onConfirm = function(ruta)
                            G_reader_settings:saveSetting("biblioteca_raiz", ruta)
                            if touchmenu_instance then touchmenu_instance:updateItems() end
                        end,
                    })
                end,
            },
            {
                text_func = function()
                    return "Archivo del periódico: " .. require("bib_datos").ruta_periodico()
                end,
                keep_menu_open = true,
                callback = function(touchmenu_instance)
                    local InputDialog = require("ui/widget/inputdialog")
                    local dialogo
                    dialogo = InputDialog:new{
                        title = "Archivo JSON del periódico",
                        input = require("bib_datos").ruta_periodico(),
                        buttons = { {
                            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialogo) end },
                            { text = "Guardar", is_enter_default = true, callback = function()
                                local ruta = dialogo:getInputText():gsub("^%s+", ""):gsub("%s+$", "")
                                if ruta ~= "" then G_reader_settings:saveSetting("biblioteca_periodico", ruta) end
                                UIManager:close(dialogo)
                                if touchmenu_instance then touchmenu_instance:updateItems() end
                            end },
                        } },
                    }
                    UIManager:show(dialogo)
                    dialogo:onShowKeyboard()
                end,
            },
            {
                text_func = function()
                    local d = require("bib_datos").rss_dias()
                    if d == 0 then return "RSS: guardar las noticias siempre" end
                    return "RSS: borrar noticias de más de " .. d .. (d == 1 and " día" or " días")
                end,
                sub_item_table_func = function()
                    local items = {}
                    for _, d in ipairs({ 1, 2, 3, 7, 14, 0 }) do
                        table.insert(items, {
                            text = d == 0 and "Nunca (guardarlas siempre)" or (d .. (d == 1 and " día" or " días")),
                            checked_func = function() return require("bib_datos").rss_dias() == d end,
                            callback = function() G_reader_settings:saveSetting("biblioteca_rss_dias", d) end,
                        })
                    end
                    return items
                end,
            },
            {
                text_func = function()
                    return require("bib_notion").configurado() and "Notion: conectado" or "Notion: sin conectar"
                end,
                sub_item_table_func = function()
                    local Notion = require("bib_notion")
                    return {
                        { text = "Conectar o cambiar token y base", callback = function() Notion.configurar() end },
                        { text = "Desconectar Notion", enabled_func = function() return Notion.configurado() end,
                          callback = function()
                              Notion.olvidar_conexion()
                              UIManager:show(InfoMessage:new{ text = "Notion desconectado.", timeout = 2 })
                          end },
                    }
                end,
            },
        },
    }
end

return Biblioteca
