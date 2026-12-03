--[[
Pantalla completa de la Biblioteca. Guarda en qué vista estás, arma la vista,
maneja los gestos (deslizar a los lados para pasar página) y las acciones
comunes. Para salir al explorador de archivos está el botón ☰ de arriba a la derecha.
]]

local ButtonDialog = require("ui/widget/buttondialog")
local _ = require("gettext") -- textos de KOReader en el idioma que tengas puesto
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local Screen = Device.screen

local D = require("bib_datos")
local U = require("bib_ui")

local VISTAS = {
    inicio = require("bib_v_inicio"),
    libros = require("bib_v_libros").libros,
    filtro = require("bib_v_libros").filtro,
    libro = require("bib_v_libro").libro,
    notas = require("bib_v_libro").notas,
    sorpresa = require("bib_v_sorpresa"),
    diario = require("bib_v_diario"),
    rss = require("bib_v_rss"),
}

--- Vistas que no muestran la barra de estado de arriba.
local SIN_BARRA = { filtro = true }

local Pantalla = InputContainer:extend{
    name = "biblioteca_pantalla",
    covers_fullscreen = true,
    -- Tiene portadas: KOReader solo pinta las imágenes con tramado (dithering) si la
    -- ventana lo declara. Sin esto, al cambiar de vista el Kindle dibujaba la portada
    -- con la onda rápida de texto y salía con ruido hasta el siguiente refresco completo.
    dithered = true,
    ui = nil,
}

Pantalla.instancia = nil

function Pantalla:init()
    self.W = Screen:getWidth()
    self.H = Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.W, h = self.H }
    self.M = U.px(48)
    self.CW = self.W - 2 * self.M
    -- Arriba: margen, barra de estado (día, wifi, batería, hora) y aire hasta la vista.
    self.BARRA_T = U.px(10)
    self.BARRA_H = U.px(34)
    self.BARRA_AIRE = U.px(24)
    self.PAD_T = self.BARRA_T + self.BARRA_H + self.BARRA_AIRE
    self.PAD_T_SIN_BARRA = U.px(44)
    self.PAD_B = U.px(28)
    self.vista = self.vista or "inicio"
    self.est = {}          -- estado de cada vista: est.libros.pagina, etc.
    self.pila = {}         -- vistas anteriores para «volver»
    self._pedidas = {}     -- portadas ya pedidas al caché
    -- Al volver de una noticia, se abre en la misma vista (RSS, categoría y página).
    local volviendo = Pantalla.regreso ~= nil
    if Pantalla.regreso then
        local r = Pantalla.regreso
        Pantalla.regreso = nil
        self.vista = r.vista or self.vista
        self.est[self.vista] = r.estado or {}
        self.pila = r.pila or {}
    end
    self.ges_events = {
        DeslizarBib = { GestureRange:new{ ges = "swipe", range = function() return self.dimen end } },
    }
    if Device:hasKeys() then
        self.key_events = { CerrarBib = { { "Back" } } }
    end
    D.olvidar()
    Pantalla.instancia = self
    -- Frase del día nueva cada vez que se abre (al iniciar KOReader o al cerrar un libro),
    -- pero no al volver de una noticia del RSS.
    if not volviendo then pcall(function() require("bib_frases").siguiente() end) end
    self:construir()
    self:programar_reloj()
end

-- Construcción ------------------------------------------------------------------

function Pantalla:est_de(vista)
    self.est[vista] = self.est[vista] or {}
    return self.est[vista]
end

function Pantalla:construir()
    if self[1] then
        self[1]:free()
        self[1] = nil
    end
    self._sin_portada = {}
    -- Sin barra de estado, el contenido sube al margen de antes (44 px) y gana ese alto.
    local sin_barra = SIN_BARRA[self.vista]
    self.PAD_T = sin_barra and self.PAD_T_SIN_BARRA or (self.BARRA_T + self.BARRA_H + self.BARRA_AIRE)
    local vista = VISTAS[self.vista] or VISTAS.inicio
    local ok, contenido = pcall(vista.construir, self, self:est_de(self.vista))
    if not ok then
        logger.err("Biblioteca: error al construir la vista", self.vista, contenido)
        contenido = U.columna({
            U.parrafo("No se pudo mostrar esta pantalla.", "serif_neg", 44, self.CW),
            U.hueco_v(20),
            U.parrafo(tostring(contenido), "sans", 26, self.CW, { color = U.GRIS_TEXTO }),
            U.hueco_v(30),
            U.boton("Volver al inicio", function() self:ir("inicio") end, { negro = true }),
        })
    end
    if sin_barra then
        self._barra = nil
        self[1] = U.caja({
            ancho = self.W, alto = self.H, fondo = U.BLANCO,
            relleno = { self.PAD_T, self.M, self.PAD_B, self.M },
        }, contenido)
    else
        self._barra = U.caja({ ancho = self.CW, alto = self.BARRA_H, fondo = U.BLANCO, valinear = "center" },
            self:contenido_barra())
        self[1] = U.caja({
            ancho = self.W, alto = self.H, fondo = U.BLANCO,
            relleno = { self.BARRA_T, self.M, self.PAD_B, self.M },
        }, U.columna({ self._barra, U.hueco_v_px(self.BARRA_AIRE), contenido }))
    end
    self:pedir_portadas()
end

-- Barra de estado (arriba, en todas las vistas) -------------------------------------

--- El día a la izquierda; a la derecha, leyendo de derecha a izquierda: hora, batería y wifi
--- (en pantalla queda «wifi · batería · hora», con la hora pegada al borde derecho).
function Pantalla:contenido_barra()
    local ahora = os.time()
    local tam = 24
    local der = {}
    local function sep() if #der > 0 then table.insert(der, U.hueco_h(22)) end end
    local wifi = D.wifi()
    if wifi then
        table.insert(der, U.icono(wifi == "apagado" and "sin_wifi" or "wifi", 26,
            wifi == "encendido" and U.GRIS_TEXTO or nil))
    end
    local nivel = D.nivel_bateria()
    if nivel then
        sep()
        table.insert(der, U.icono("bateria", 22, nil, nivel))
        table.insert(der, U.hueco_h(8))
        table.insert(der, U.linea(nivel .. " %", "sans", tam))
    end
    sep()
    table.insert(der, U.linea(D.hora(ahora), "sans", tam))
    return U.extremos(U.linea(D.fecha_larga(ahora, true), "sans", tam), U.fila(der, "center"), self.CW, "center")
end

--- Vuelve a pintar solo la barra (cada minuto y al cambiar el wifi).
function Pantalla:actualizar_barra()
    local barra = self._barra
    if not barra or Pantalla.instancia ~= self then return end
    if barra[1] and barra[1].free then barra[1]:free() end
    barra[1] = self:contenido_barra()
    UIManager:setDirty(self, function() return "ui", barra.dimen end)
end

--- Reloj: actualiza la barra al empezar cada minuto mientras la pantalla está abierta.
function Pantalla:programar_reloj()
    if self._reloj and UIManager.unschedule then UIManager:unschedule(self._reloj) end
    self._reloj = function()
        if Pantalla.instancia ~= self then return end
        self:actualizar_barra()
        UIManager:scheduleIn(60 - os.date("*t").sec + 1, self._reloj)
    end
    UIManager:scheduleIn(60 - os.date("*t").sec + 1, self._reloj)
end

function Pantalla:onNetworkConnected() self:actualizar_barra() end
function Pantalla:onNetworkDisconnected() self:actualizar_barra() end

--- Apila los widgets de arriba, rellena el hueco y apila los de abajo,
-- para ocupar exactamente el alto de la pantalla.
--- Pone `arriba` desde arriba y `abajo` pegado al fondo (la barra de íconos queda siempre
--- en el mismo sitio). Si no cabe todo, quita piezas del final de `arriba` en vez de empujar
--- la barra hacia abajo, y lo avisa en el registro.
function Pantalla:componer(arriba, abajo)
    local alto_util = self.H - self.PAD_T - self.PAD_B
    local fijo = 0
    for _, w in ipairs(abajo or {}) do fijo = fijo + w:getSize().h end
    local usado = fijo
    for _, w in ipairs(arriba) do usado = usado + w:getSize().h end
    if alto_util - usado < 0 then
        logger.warn("Biblioteca: la vista", self.vista, "se pasa de alto por", usado - alto_util, "px")
        while #arriba > 1 and usado > alto_util do
            local w = table.remove(arriba)
            usado = usado - w:getSize().h
            if w.free then w:free() end
        end
    end
    local hijos = {}
    for _, w in ipairs(arriba) do table.insert(hijos, w) end
    table.insert(hijos, U.hueco_v_px(math.max(0, alto_util - usado)))
    for _, w in ipairs(abajo or {}) do table.insert(hijos, w) end
    return U.columna(hijos)
end

function Pantalla:refrescar(tipo)
    UIManager:setDirty(self, function() return tipo or "ui", self.dimen, true end)
end

function Pantalla:reconstruir(tipo)
    self:construir()
    self:refrescar(tipo or "ui")
end

function Pantalla:onShow()
    self:refrescar("full")
end

-- Portadas: si faltan en el caché de KOReader, se piden en segundo plano ---------

function Pantalla:anotar_sin_portada(libro)
    if not self._pedidas[libro.ruta] then table.insert(self._sin_portada, libro) end
end

function Pantalla:pedir_portadas()
    local faltan = self._sin_portada or {}
    if #faltan == 0 then return end
    for _, l in ipairs(faltan) do self._pedidas[l.ruta] = true end
    if not D.extraer_portadas(faltan, U.px(400), U.px(600)) then return end
    local intentos = 0
    local function comprobar()
        if Pantalla.instancia ~= self then return end
        intentos = intentos + 1
        if D.extrayendo() and intentos < 40 then
            UIManager:scheduleIn(2, comprobar)
            return
        end
        for _, l in ipairs(faltan) do l._extra = nil; l.portada_bb = nil end
        self:reconstruir("ui")
    end
    UIManager:scheduleIn(2, comprobar)
end

-- Navegación ----------------------------------------------------------------------

function Pantalla:ir(vista, params, sin_apilar)
    if not sin_apilar and self.vista ~= vista then
        table.insert(self.pila, self.vista)
        if #self.pila > 20 then table.remove(self.pila, 1) end
    end
    if vista == "inicio" or vista == "libros" or vista == "diario" or vista == "rss" or vista == "notas" then
        self.pila = {} -- las secciones de la barra inferior no se apilan
    end
    if params then
        local e = self:est_de(vista)
        for k, v in pairs(params) do e[k] = v end
    end
    self.vista = vista
    self:reconstruir("flashui")
end

function Pantalla:volver()
    local anterior = table.remove(self.pila) or "inicio"
    self:ir(anterior, nil, true)
end

function Pantalla:pagina(delta)
    local vista = VISTAS[self.vista]
    if not vista or not vista.paginas then return end
    local e = self:est_de(self.vista)
    local total = vista.paginas(self, e)
    local nueva = math.max(1, math.min(total, (e.pagina or 1) + delta))
    if nueva ~= (e.pagina or 1) then
        e.pagina = nueva
        self:reconstruir("ui")
    end
end

function Pantalla:onDeslizarBib(_, ges)
    if not ges then return end
    local dir = ges.direction
    if dir == "west" then
        self:pagina(1)
    elseif dir == "east" then
        self:pagina(-1)
    end
    return true
end

function Pantalla:onCerrarBib()
    self:salir()
    return true
end

-- Acciones ----------------------------------------------------------------------------

function Pantalla:salir()
    UIManager:close(self, "flashui")
end

--- Botón ☰ (como el de KOReader): abre un menú para salir al explorador de
--- archivos, ver el historial, abrir el menú de KOReader o cerrar KOReader.
function Pantalla:boton_menu()
    return U.circulo("menu", function() self:mostrar_menu() end, { lado_icono = 32 })
end

function Pantalla:mostrar_menu()
    local ui = self.ui
    local function llamar(f, ...)
        local ok, err = pcall(f, ...)
        if not ok then
            logger.warn("Biblioteca: acción del menú falló", err)
            self:mensaje("No se pudo hacer en esta versión de KOReader.")
        end
    end
    local opciones = {
        { texto = "Explorador de archivos", accion = function() self:salir() end },
    }
    local wifi = D.wifi()
    if wifi then
        local en_avion = wifi == "apagado"
        table.insert(opciones, {
            texto = en_avion and "Quitar modo avión (encender wifi)" or "Poner modo avión (apagar wifi)",
            accion = function() self:modo_avion(not en_avion) end,
        })
    end
    local okb, Bloqueo = pcall(require, "bib_bloqueo")
    if okb then
        if Bloqueo.activo() then
            table.insert(opciones, { texto = "Cambiar PIN", accion = function() self:cambiar_pin() end })
            table.insert(opciones, { texto = "Quitar bloqueo con PIN", accion = function() self:quitar_pin() end })
        else
            table.insert(opciones, { texto = "Poner bloqueo con PIN", accion = function() self:poner_pin() end })
        end
    end
    table.insert(opciones, { texto = "Meta de libros del año", accion = function() self:elegir_meta() end })
    if ui and ui.history and ui.history.onShowHist then
        table.insert(opciones, { texto = "Historial", accion = function() llamar(ui.history.onShowHist, ui.history) end })
    end
    if ui and ui.menu and ui.menu.onShowMenu then
        table.insert(opciones, { texto = "Menú de KOReader", accion = function() llamar(ui.menu.onShowMenu, ui.menu) end })
    end
    if ui and ui.menu and ui.menu.exitOrRestart then
        table.insert(opciones, { texto = "Cerrar KOReader", accion = function()
            self:salir()
            llamar(ui.menu.exitOrRestart, ui.menu)
        end })
    end
    self:elegir("Biblioteca", opciones)
end

--- Meta de libros del año (se ve en «Tu lectura»).
function Pantalla:elegir_meta()
    local actual = D.meta_anual()
    local opciones = {}
    for _, n in ipairs({ 6, 12, 24, 36, 52 }) do
        table.insert(opciones, { texto = n .. " libros", marcada = (actual == n), accion = function()
            D.poner_meta_anual(n)
            self:reconstruir("ui")
        end })
    end
    if actual then
        table.insert(opciones, { texto = "Quitar la meta", accion = function()
            D.poner_meta_anual(nil)
            self:reconstruir("ui")
        end })
    end
    self:elegir("Meta de libros en " .. os.date("%Y"), opciones)
end

-- Bloqueo con PIN (bib_bloqueo) ---------------------------------------------------------

function Pantalla:poner_pin(texto_hecho)
    local Bloqueo = require("bib_bloqueo")
    Bloqueo.mostrar({ modo = "nuevo", al_acertar = function(pin)
        if Bloqueo.guardar(pin) then
            self:mensaje(texto_hecho or "Bloqueo con PIN activado. Te lo pedirá al abrir KOReader y al despertar el Kindle.", 4)
        end
    end })
end

function Pantalla:cambiar_pin()
    local Bloqueo = require("bib_bloqueo")
    Bloqueo.mostrar({ modo = "verificar", al_acertar = function()
        self:poner_pin("PIN cambiado.")
    end })
end

function Pantalla:quitar_pin()
    local Bloqueo = require("bib_bloqueo")
    Bloqueo.mostrar({ modo = "verificar", al_acertar = function()
        Bloqueo.quitar()
        self:mensaje("Bloqueo con PIN desactivado.", 3)
    end })
end

--- Modo avión: en KOReader es apagar el wifi (y que no se vuelva a encender solo).
function Pantalla:modo_avion(activar)
    local NetworkMgr = require("ui/network/manager")
    local function listo()
        UIManager:nextTick(function() self:actualizar_barra() end)
    end
    local ok, err
    if activar then
        ok, err = pcall(NetworkMgr.toggleWifiOff, NetworkMgr, listo, true)
    else
        ok, err = pcall(NetworkMgr.toggleWifiOn, NetworkMgr, listo, false, true)
    end
    if not ok then
        logger.warn("Biblioteca: no se pudo cambiar el modo avión", err)
        self:mensaje("No se pudo cambiar el wifi en esta versión de KOReader.")
    end
    listo()
end

function Pantalla:abrir_libro(libro)
    if not libro then return end
    if libro.regresar then
        local pila = {}
        for i, v in ipairs(self.pila) do pila[i] = v end
        Pantalla.regreso = { vista = self.vista, estado = self:est_de(self.vista), pila = pila }
    end
    local ReaderUI = require("apps/reader/readerui")
    -- KOReader avisa con «ShowingReader» y esta pantalla se cierra sola.
    ReaderUI:showReader(libro.ruta)
end

--- Menú de pulsación larga sobre un libro: el mismo de KOReader en el historial
--- (estado, restablecer, colecciones, borrar, quitar del historial, carpeta,
--- información, portada, descripción y los botones que añaden otros plugins,
--- como «Ignore cover» de la vista de portadas). Cada botón se arma con las
--- funciones de KOReader; si alguna no existe en esta versión, se omite.
function Pantalla:menu_libro(libro)
    if not libro then return end
    local file = libro.ruta
    local yo = self
    local dialogo
    local function gen(f, ...)
        local ok, boton = pcall(f, ...)
        if ok and type(boton) == "table" then return boton end
        logger.warn("Biblioteca: botón omitido", boton)
    end
    local function fila(...)
        local r = {}
        for i = 1, select("#", ...) do
            local b = select(i, ...)
            if b then table.insert(r, b) end
        end
        return #r > 0 and r or nil
    end
    local function cerrar() UIManager:close(dialogo) end
    local function cerrar_y_actualizar()
        UIManager:close(dialogo)
        D.olvidar()
        yo:reconstruir("ui")
    end
    local function cerrar_y_salir()
        UIManager:close(dialogo)
        yo:salir()
    end

    local okfm, filemanagerutil = pcall(require, "apps/filemanager/filemanagerutil")
    if not okfm then
        self:mensaje("Esta versión de KOReader no tiene el menú de libros.")
        return
    end
    local okbl, BookList = pcall(require, "ui/widget/booklist")
    local FileManager = require("apps/filemanager/filemanager")
    local fm = FileManager.instance or self.ui
    local ReaderUI = require("apps/reader/readerui")
    local abierto_ahora = ReaderUI.instance and ReaderUI.instance.document
        and ReaderUI.instance.document.file == file or false

    -- Ajustes del libro (si ya se abrió) y datos para información/portada.
    local abierto, ds_o_archivo = false, file
    if okbl and BookList.hasBookBeenOpened then
        abierto = BookList.hasBookBeenOpened(file)
        if abierto then ds_o_archivo = BookList.getDocSettings(file) end
    else
        local DocSettings = require("docsettings")
        if DocSettings:hasSidecarFile(file) then
            abierto, ds_o_archivo = true, DocSettings:open(file)
        end
    end
    local props
    if fm and fm.coverbrowser and fm.coverbrowser.getBookInfo then
        local ok, p = pcall(fm.coverbrowser.getBookInfo, fm.coverbrowser, file)
        if ok then props = p end
    end
    if not props and abierto and fm and fm.bookinfo and fm.bookinfo.extendProps then
        local ok, p = pcall(fm.bookinfo.extendProps, ds_o_archivo:readSetting("doc_props") or {}, file)
        if ok and p then props = p; props.has_cover = true end
    end

    local botones = {}
    -- genStatusButtonsRow ya devuelve la fila entera (Reading / On hold / Finished).
    local estado = gen(filemanagerutil.genStatusButtonsRow, ds_o_archivo, cerrar_y_actualizar)
    if estado then
        table.insert(botones, estado)
        table.insert(botones, {})
    end
    local coleccion = fm and fm.collections and fm.collections.genAddToCollectionButton
        and gen(fm.collections.genAddToCollectionButton, fm.collections, file, cerrar, function() end, false)
    table.insert(botones, fila(gen(filemanagerutil.genResetSettingsButton, ds_o_archivo, cerrar_y_actualizar, abierto_ahora), coleccion))
    table.insert(botones, fila(
        {
            text = _("Delete"),
            enabled = not abierto_ahora,
            callback = function()
                FileManager:showDeleteFileDialog(file, cerrar_y_actualizar)
            end,
        },
        {
            text = _("Remove from history"),
            enabled = not abierto_ahora and require("readhistory"):getIndexByFile(file) ~= nil,
            callback = function()
                require("readhistory"):removeItemByPath(file)
                cerrar_y_actualizar()
            end,
        }))
    if abierto and fm and fm.collections and fm.collections.genExportHighlightsButton then
        local notas = ds_o_archivo:readSetting("annotations")
        if notas and #notas > 0 then
            table.insert(botones, fila(
                gen(fm.collections.genExportHighlightsButton, fm.collections, { [file] = true }, cerrar),
                gen(fm.collections.genBookmarkBrowserButton, fm.collections, { [file] = true }, cerrar)))
        end
    end
    table.insert(botones, fila(
        gen(filemanagerutil.genShowFolderButton, file, cerrar_y_salir, false),
        gen(filemanagerutil.genBookInformationButton, ds_o_archivo, props, cerrar, false)))
    table.insert(botones, fila(
        gen(filemanagerutil.genBookCoverButton, file, props, cerrar, false),
        gen(filemanagerutil.genBookDescriptionButton, file, props, cerrar, false)))
    -- Botones que añaden otros plugins (p. ej. «Ignore cover», «Refresh cached book information»).
    local extra = fm and fm.file_dialog_added_buttons
    if extra then
        for _, f in ipairs(extra) do
            local ok, r = pcall(f, file, true, props)
            if ok and type(r) == "table" then
                -- Al tocar, cerrar también este menú y refrescar la pantalla.
                for _, b in ipairs(r) do
                    local cb = b.callback
                    if cb then
                        b.callback = function()
                            local ok2, err = pcall(cb)
                            if not ok2 then logger.warn("Biblioteca: botón de otro plugin falló", err) end
                            UIManager:close(dialogo)
                            D.olvidar()
                            yo:reconstruir("ui")
                        end
                    end
                end
                table.insert(botones, r)
            end
        end
    end
    local limpios = {}
    for _, b in ipairs(botones) do if b then table.insert(limpios, b) end end
    dialogo = ButtonDialog:new{
        title = file:match("([^/]+)$"),
        title_align = "center",
        buttons = limpios,
    }
    UIManager:show(dialogo)
end

function Pantalla:ver_libro(libro)
    if not libro then return end
    self:ir("libro", { ruta = libro.ruta, pagina = 1 })
end

function Pantalla:buscar()
    local ui = self.ui
    if ui and ui.filesearcher then
        ui.filesearcher:onShowFileSearch()
    else
        self:mensaje("La búsqueda está en el explorador de archivos de KOReader.")
    end
end

function Pantalla:mensaje(texto, segundos)
    UIManager:show(InfoMessage:new{ text = texto, timeout = segundos })
end

--- Lista de opciones; cada opción = { texto, accion, marcada }
function Pantalla:elegir(titulo, opciones)
    local dialogo
    local filas = {}
    for _, o in ipairs(opciones) do
        table.insert(filas, { {
            text = (o.marcada and "● " or "") .. o.texto,
            callback = function()
                UIManager:close(dialogo)
                o.accion()
            end,
        } })
    end
    dialogo = ButtonDialog:new{ title = titulo, title_align = "center", buttons = filas }
    UIManager:show(dialogo)
end

-- Eventos de KOReader --------------------------------------------------------------

function Pantalla:onShowingReader()
    UIManager:close(self)
end

function Pantalla:onResume()
    D.olvidar()
    pcall(function() require("bib_frases").siguiente() end) -- frase nueva al despertar
    self:reconstruir("full")
    self:programar_reloj()
end

function Pantalla:onCloseWidget()
    if Pantalla.instancia == self then Pantalla.instancia = nil end
    if self._reloj and UIManager.unschedule then UIManager:unschedule(self._reloj) end
    self._reloj = nil
    if self[1] then self[1]:free() end
end

-- Piezas comunes de las vistas -----------------------------------------------------------

--- Título grande a la izquierda, subtítulo debajo y un widget a la derecha.
function Pantalla:cabecera(titulo, subtitulo, derecha)
    local der = derecha or U.fila({
        U.circulo("buscar", function() self:buscar() end), U.hueco_h(14), self:boton_menu(),
    })
    local ancho_txt = self.CW - der:getSize().w - U.px(20)
    local izq = { U.linea(titulo, "serif_neg", 56, { ancho_max = ancho_txt }) }
    if subtitulo then
        table.insert(izq, U.hueco_v(8))
        table.insert(izq, U.linea(subtitulo, "sans", 28, { color = U.GRIS_TEXTO, ancho_max = ancho_txt }))
    end
    return U.extremos(U.columna(izq), der, self.CW)
end

--- Fila de arriba de las pantallas secundarias: «‹ Volver» a la izquierda y,
--- a la derecha, los botones extra que se pasen y siempre el ☰.
function Pantalla:barra_volver(texto, extras)
    local der = {}
    for _, w in ipairs(extras or {}) do
        table.insert(der, w)
        table.insert(der, U.hueco_h(14))
    end
    table.insert(der, self:boton_menu())
    return U.extremos(self:boton_volver(texto or "Volver"), U.fila(der), self.CW)
end

--- «‹ Libros» para volver.
function Pantalla:boton_volver(texto)
    local fila = U.fila({ U.icono("izquierda", 32), U.hueco_h(10), U.linea(texto, "sans_neg", 32) })
    return U.tocable(U.caja({ alto = U.px(84), valinear = "center", relleno = { 0, 12, 0, 0 } }, fila),
        function() self:volver() end)
end

function Pantalla:nav(activa)
    return U.barra_secciones(self.CW, activa, function(id) self:ir(id) end)
end

function Pantalla:indicador(texto)
    return U.caja({ ancho = self.CW, alinear = "center" }, U.linea(texto, "sans_neg", 26))
end

--- Módulo con borde redondeado.
function Pantalla:modulo(ancho, alto, contenido, opciones)
    opciones = opciones or {}
    return U.caja({
        ancho = ancho, alto = alto, borde = U.px(3), radio = U.px(24),
        fondo = opciones.fondo or U.BLANCO, color_borde = opciones.color_borde,
        relleno = U.px(opciones.relleno or 28), valinear = opciones.valinear,
    }, contenido)
end

function Pantalla:linea(ancho, grosor)
    return U.rect(ancho, U.px(grosor or 3), U.NEGRO)
end

--- Doble línea del periódico.
function Pantalla:linea_doble(ancho)
    return U.columna({ U.rect(ancho, U.px(2)), U.hueco_v(3), U.rect(ancho, U.px(2)) })
end

--- Nombre corto del género para filas estrechas.
function Pantalla.genero_corto(g)
    if not g then return "" end
    local corto = g:match("^([^,]+)") or g
    corto = corto:gsub(" y .*$", "")
    return corto
end

return Pantalla
