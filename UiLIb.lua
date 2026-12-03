--[[
    ╔══════════════════════════════════════════════════════════════╗
    ║  BondHub UI Library  v1.0.0                                  ║
    ║  Biblioteca de interface para executores Roblox (Luau)       ║
    ╚══════════════════════════════════════════════════════════════╝

    Uso:
        local Library = loadstring(<conteúdo deste arquivo>)()
        local Window  = Library:CreateWindow({ Title = "BondHub" })
        local Tab     = Window:AddTab("Principal", "settings")
        local Box     = Tab:AddLeftGroupbox("Exemplo")
        Box:AddToggle("MeuToggle", { Text = "Ativar", Default = false, Callback = function(v) end })

    Um exemplo completo de uso está comentado no final do arquivo.

    Observações:
      - Nenhuma função de rede (HttpGet/writefile) é utilizada.
      - Ícones: preencha Library.Icons["nome"] = "rbxassetid://ID" para usar seus
        próprios ícones. Sem ID configurado, "check", "x", "chevron", "search" e
        "plus" são desenhados com Frames (vetorial, sempre funcionam).
      - Assets externos usados (opcionais, falham em silêncio): sombra e som de clique.
        Ajuste em Library.ShadowAsset e Library.ClickSoundId.
]]

local env = (getgenv and getgenv()) or _G

-- Reexecução: remove a instância anterior antes de criar a nova
if env.BondHub and type(env.BondHub.Unload) == "function" then
    pcall(env.BondHub.Unload, env.BondHub)
end

--------------------------------------------------------------------------------
-- Serviços
--------------------------------------------------------------------------------
local cloneref = cloneref or function(o) return o end
local function Service(name) return cloneref(game:GetService(name)) end

local TweenService = Service("TweenService")
local UserInputService = Service("UserInputService")
local RunService = Service("RunService")
local Players = Service("Players")
local GuiService = Service("GuiService")
local TextService = Service("TextService")
local Stats = Service("Stats")

--------------------------------------------------------------------------------
-- Tabela principal e tema
--------------------------------------------------------------------------------
local Library = {
    Version = "1.0.0",
    Registry = setmetatable({}, { __mode = "k" }),
    Options = {},
    Connections = {},
    OpenPopups = {},
    KeyPickers = {},
    Windows = {},
    SoundEnabled = true,
    Unloaded = false,
    ToggleKey = Enum.KeyCode.RightControl,
    Layers = { Window = 1, Float = 10, Overlay = 50, Notify = 100, Cursor = 200 },
    Icons = {},
    ClickSoundId = "rbxassetid://6895079853",
    ShadowAsset = "rbxassetid://6014261993",
}

local Scheme = {
    Background = Color3.fromRGB(10, 10, 12),
    Main = Color3.fromRGB(25, 25, 25),          -- #191919
    Secondary = Color3.fromRGB(34, 34, 34),
    Tertiary = Color3.fromRGB(46, 46, 46),
    Outline = Color3.fromRGB(48, 48, 48),
    Accent = Color3.fromRGB(90, 123, 255),
    Text = Color3.fromRGB(255, 255, 255),
    Muted = Color3.fromRGB(150, 150, 160),
    Success = Color3.fromRGB(80, 200, 120),
    Error = Color3.fromRGB(235, 87, 87),
    Warning = Color3.fromRGB(240, 180, 70),
    Font = Enum.Font.GothamMedium,
    FontBold = Enum.Font.GothamBold,
}
Library.Scheme = Scheme

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------
local TI = {
    Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    Normal = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    Slow = TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Spring = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
    Out = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
}

local function Tween(inst, info, goal)
    local t = TweenService:Create(inst, info, goal)
    t:Play()
    return t
end

local function Lighten(c, amount)
    local h, s, v = c:ToHSV()
    return Color3.fromHSV(h, s, math.clamp(v + amount, 0, 1))
end

local function Viewport()
    local cam = workspace.CurrentCamera
    return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

local function Unscale(n)
    local s = Library._scale and Library._scale.Scale or 1
    if s <= 0 then s = 1 end
    return n / s
end

local function Safe(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, err = pcall(fn, ...)
    if not ok then warn("[BondHub] Erro em callback: " .. tostring(err)) end
end

local function Fire(obj, ...)
    Safe(obj.Callback, ...)
    for _, f in ipairs(obj._cb) do Safe(f, ...) end
end

local function Args(idx, opts)
    if type(idx) == "table" then
        opts = idx
        idx = nil
    end
    return idx, opts or {}
end

local function RegisterOption(idx, obj)
    if idx then Library.Options[idx] = obj end
end

local function Global(signal, fn)
    local c = signal:Connect(fn)
    table.insert(Library.Connections, c)
    return c
end

-- Registro de tema: Instance -> { Propriedade = chaveDoScheme | função }
local function Resolve(v)
    if type(v) == "function" then return v() end
    return Scheme[v]
end

local function Register(inst, map)
    local entry = Library.Registry[inst]
    if not entry then
        entry = {}
        Library.Registry[inst] = entry
    end
    for prop, v in pairs(map) do
        entry[prop] = v
        local val = Resolve(v)
        if val ~= nil then inst[prop] = val end
    end
end

local TextClasses = { TextLabel = true, TextButton = true, TextBox = true }
local SpecialProps = { Corner = true, Stroke = true, Theme = true, Parent = true }

-- Fábrica base: cria a instância, aplica UICorner/UIStroke e registra no tema
local function New(class, props)
    props = props or {}
    local inst = Instance.new(class)
    local theme = {}
    if props.Theme then
        for k, v in pairs(props.Theme) do theme[k] = v end
    end

    if inst:IsA("GuiObject") then inst.BorderSizePixel = 0 end
    if TextClasses[class] then
        inst.BackgroundTransparency = 1
        inst.TextSize = 13
        inst.Font = Scheme.Font
        if props.Font == nil and theme.Font == nil then theme.Font = "Font" end
        if props.TextColor3 == nil and theme.TextColor3 == nil then theme.TextColor3 = "Text" end
    end
    if class == "TextButton" then
        inst.AutoButtonColor = false
        inst.Text = ""
    elseif class == "TextBox" then
        inst.ClearTextOnFocus = false
    elseif class == "ImageLabel" or class == "ImageButton" then
        inst.BackgroundTransparency = 1
    elseif class == "ScrollingFrame" then
        inst.BackgroundTransparency = 1
        inst.ScrollBarThickness = 3
    end

    for k, v in pairs(props) do
        if not SpecialProps[k] then inst[k] = v end
    end

    if props.Corner ~= nil then
        local c = Instance.new("UICorner")
        c.CornerRadius = (typeof(props.Corner) == "UDim") and props.Corner or UDim.new(0, props.Corner)
        c.Parent = inst
    end

    local stroke
    if props.Stroke then
        local s = props.Stroke
        if type(s) ~= "table" then s = { Color = s } end
        stroke = Instance.new("UIStroke")
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        stroke.Thickness = s.Thickness or 1
        stroke.Transparency = s.Transparency or 0
        Register(stroke, { Color = s.Color or "Outline" })
        stroke.Parent = inst
    end

    Register(inst, theme)
    if props.Parent then inst.Parent = props.Parent end
    return inst, stroke
end

local function Pad(parent, l, t, r, b)
    local p = Instance.new("UIPadding")
    p.PaddingLeft = UDim.new(0, l or 0)
    p.PaddingTop = UDim.new(0, t or 0)
    p.PaddingRight = UDim.new(0, r or l or 0)
    p.PaddingBottom = UDim.new(0, b or t or 0)
    p.Parent = parent
    return p
end

local function List(parent, padding, fill, order)
    local l = Instance.new("UIListLayout")
    l.FillDirection = fill or Enum.FillDirection.Vertical
    l.SortOrder = order or Enum.SortOrder.LayoutOrder
    l.Padding = UDim.new(0, padding or 0)
    l.Parent = parent
    return l
end

local function AddShadow(parent, spread, transparency, offsetY)
    return New("ImageLabel", {
        Name = "Shadow",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, offsetY or 4),
        Size = UDim2.new(1, spread * 2, 1, spread * 2),
        Image = Library.ShadowAsset,
        ImageColor3 = Color3.new(0, 0, 0),
        ImageTransparency = transparency or 0.5,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = Rect.new(49, 49, 450, 450),
        ZIndex = 0,
        Parent = parent,
    })
end

local function MeasureText(text, size, width)
    local ok, res = pcall(function()
        return TextService:GetTextSize(text, size, Scheme.Font, Vector2.new(width, 10000)).Y
    end)
    if ok and res then return res end
    return math.ceil((#text * size * 0.55) / math.max(width, 1)) * (size + 2)
end

--------------------------------------------------------------------------------
-- ScreenGui, camadas e som
--------------------------------------------------------------------------------
local function ProtectGui(gui)
    if type(protectgui) == "function" then
        pcall(protectgui, gui)
    elseif syn and type(syn.protect_gui) == "function" then
        pcall(syn.protect_gui, gui)
    end
end

local function AttachGui(gui)
    if type(gethui) == "function" then
        local ok, res = pcall(gethui)
        if ok and res then
            local ok2 = pcall(function() gui.Parent = res end)
            if ok2 and gui.Parent then return end
        end
    end
    local ok = pcall(function() gui.Parent = Service("CoreGui") end)
    if ok and gui.Parent then return end
    local lp = Players.LocalPlayer
    if lp then gui.Parent = lp:WaitForChild("PlayerGui", 10) end
end

local Gui = Instance.new("ScreenGui")
do
    local name = "BH"
    for _ = 1, 8 do name = name .. string.char(math.random(97, 122)) end
    Gui.Name = name
end
Gui.ResetOnSpawn = false
Gui.IgnoreGuiInset = true
Gui.DisplayOrder = 9999
Gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ProtectGui(Gui)
AttachGui(Gui)
Library.Gui = Gui

local Layers = {}
for name, z in pairs(Library.Layers) do
    Layers[name] = New("Frame", {
        Name = "Layer_" .. name,
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        ZIndex = z,
        Parent = Gui,
    })
end
Library.LayerFrames = Layers

local ClickSound = Instance.new("Sound")
ClickSound.Name = "Click"
ClickSound.SoundId = Library.ClickSoundId
ClickSound.Volume = 0.35
ClickSound.Parent = Gui

local function PlayClick()
    if not Library.SoundEnabled then return end
    pcall(function()
        if ClickSound.SoundId ~= Library.ClickSoundId then ClickSound.SoundId = Library.ClickSoundId end
        ClickSound.TimePosition = 0
        ClickSound:Play()
    end)
end
Library.PlayClick = PlayClick

--------------------------------------------------------------------------------
-- Entrada: ponteiro, drag e visibilidade
--------------------------------------------------------------------------------
local function PointerPos(input)
    if input.UserInputType == Enum.UserInputType.Touch then
        return Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
    end
    return UserInputService:GetMouseLocation()
end

local function PointInside(gui, pos)
    if not gui or not gui.Parent then return false end
    local ap, as = gui.AbsolutePosition, gui.AbsoluteSize
    return pos.X >= ap.X and pos.X <= ap.X + as.X and pos.Y >= ap.Y and pos.Y <= ap.Y + as.Y
end

local function IsShown(inst)
    local p = inst
    while p and p ~= Gui do
        if p:IsA("GuiObject") and not p.Visible then return false end
        p = p.Parent
    end
    return p == Gui
end

local function SameInput(a, b)
    if b.UserInputType == Enum.UserInputType.Touch then return a == b end
    return a.UserInputType == b.UserInputType
end

-- Drag genérico: onStart(input), onMove(input, posInicial), onEnd()
local function BindDrag(handle, onStart, onMove, onEnd, lockScroll)
    handle.InputBegan:Connect(function(input)
        local t = input.UserInputType
        if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
        if onStart and onStart(input) == false then return end

        local scroller
        if lockScroll then
            scroller = handle:FindFirstAncestorWhichIsA("ScrollingFrame")
            if scroller then scroller.ScrollingEnabled = false end
        end

        local startPos = input.Position
        local moveConn, endConn
        local function stop()
            if moveConn then moveConn:Disconnect() end
            if endConn then endConn:Disconnect() end
            if scroller and scroller.Parent then scroller.ScrollingEnabled = true end
            if onEnd then onEnd() end
        end
        moveConn = UserInputService.InputChanged:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseMovement
                or (i.UserInputType == Enum.UserInputType.Touch and i == input) then
                onMove(i, startPos)
            end
        end)
        endConn = UserInputService.InputEnded:Connect(function(i)
            if SameInput(i, input) then stop() end
        end)
    end)
end

--------------------------------------------------------------------------------
-- Ícones (desenhados com Frames; podem ser substituídos via Library.Icons)
--------------------------------------------------------------------------------
local function Thick(s) return math.max(2, math.floor(s / 7 + 0.5)) end

local function Bar(parent, cx, cy, len, rot, t, colorKey)
    return New("Frame", {
        Name = "Bar",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(cx, cy),
        Size = UDim2.fromOffset(math.floor(len + 0.5), t),
        Rotation = rot,
        Corner = UDim.new(1, 0),
        Theme = { BackgroundColor3 = colorKey },
        Parent = parent,
    })
end

local Drawn = {}
Drawn.x = function(h, s, k)
    local t = Thick(s)
    Bar(h, 0.5, 0.5, s * 0.95, 45, t, k)
    Bar(h, 0.5, 0.5, s * 0.95, -45, t, k)
end
Drawn.check = function(h, s, k)
    local t = Thick(s)
    Bar(h, 0.265, 0.665, s * 0.354 + 1, 45, t, k)
    Bar(h, 0.625, 0.52, s * 0.716 + 1, -49, t, k)
end
Drawn.chevron = function(h, s, k)
    local t = Thick(s)
    Bar(h, 0.325, 0.525, s * 0.495 + 1, 45, t, k)
    Bar(h, 0.675, 0.525, s * 0.495 + 1, -45, t, k)
end
Drawn.plus = function(h, s, k)
    local t = Thick(s)
    Bar(h, 0.5, 0.5, s * 0.8, 0, t, k)
    Bar(h, 0.5, 0.5, s * 0.8, 90, t, k)
end
Drawn.search = function(h, s, k)
    local t = Thick(s)
    New("Frame", {
        Name = "Lens",
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(math.floor(s * 0.62), math.floor(s * 0.62)),
        Corner = UDim.new(1, 0),
        Stroke = { Color = k, Thickness = math.max(1, t - 0.5) },
        Parent = h,
    })
    Bar(h, 0.8, 0.8, s * 0.36, 45, t, k)
end

local function MakeIcon(parent, icon, s, colorKey, props)
    local asset
    if type(icon) == "number" then
        asset = "rbxassetid://" .. icon
    elseif type(icon) == "string" then
        if icon:sub(1, 13) == "rbxassetid://" then
            asset = icon
        else
            local v = Library.Icons[icon]
            if type(v) == "number" then
                asset = "rbxassetid://" .. v
            elseif type(v) == "string" and v ~= "" then
                asset = v
            end
        end
    end

    local holder
    if asset then
        holder = New("ImageLabel", {
            Name = "Icon",
            Image = asset,
            ScaleType = Enum.ScaleType.Fit,
            Size = UDim2.fromOffset(s, s),
            Theme = { ImageColor3 = colorKey },
        })
    else
        local drawer = type(icon) == "string" and Drawn[icon] or nil
        if not drawer then return nil end
        holder = New("Frame", {
            Name = "Icon",
            BackgroundTransparency = 1,
            Size = UDim2.fromOffset(s, s),
        })
        drawer(holder, s, colorKey)
    end
    props = props or {}
    props.Parent = props.Parent or parent
    for k, v in pairs(props) do holder[k] = v end
    return holder
end

local function TintIcon(holder, color, info)
    if not holder then return end
    info = info or TI.Fast
    if holder:IsA("ImageLabel") then
        Tween(holder, info, { ImageColor3 = color })
        return
    end
    for _, d in ipairs(holder:GetDescendants()) do
        if d:IsA("UIStroke") then
            Tween(d, info, { Color = color })
        elseif d:IsA("Frame") and d.BackgroundTransparency < 1 then
            Tween(d, info, { BackgroundColor3 = color })
        end
    end
end

--------------------------------------------------------------------------------
-- Hover (clareia o fundo, sem alterar tamanho)
--------------------------------------------------------------------------------
local function MakeHover(inst, key, amount)
    local state = { Hovered = false }
    local function color()
        local c = Scheme[key]
        if state.Hovered then return Lighten(c, amount or 0.05) end
        return c
    end
    Register(inst, { BackgroundColor3 = color })
    inst.MouseEnter:Connect(function()
        state.Hovered = true
        Tween(inst, TI.Fast, { BackgroundColor3 = color() })
    end)
    inst.MouseLeave:Connect(function()
        state.Hovered = false
        Tween(inst, TI.Fast, { BackgroundColor3 = color() })
    end)
    return state
end

--------------------------------------------------------------------------------
-- Popups (Dropdown / ColorPicker)
--------------------------------------------------------------------------------
function Library:ClosePopups(except)
    local list = {}
    for p in pairs(Library.OpenPopups) do list[#list + 1] = p end
    for _, p in ipairs(list) do
        if p ~= except then p:Close() end
    end
end

local function CreatePopup(width)
    local popup = { Width = width, Height = 0, IsOpen = false, Up = false, Align = "Left" }
    local holder = New("Frame", {
        Name = "Popup",
        BackgroundTransparency = 1,
        Visible = false,
        Size = UDim2.fromOffset(width, 0),
        Parent = Layers.Overlay,
    })
    AddShadow(holder, 16, 0.55, 4)
    local inner = New("Frame", {
        Name = "Inner",
        Size = UDim2.fromScale(1, 1),
        ClipsDescendants = true,
        Corner = 6,
        Stroke = "Outline",
        Theme = { BackgroundColor3 = "Secondary" },
        Parent = holder,
    })
    popup.Holder, popup.Inner = holder, inner

    function popup:_Place()
        local a = self.Anchor
        if not a then return end
        local ap, as = a.AbsolutePosition, a.AbsoluteSize
        local vp = Viewport()
        local x = ap.X
        if self.Align == "Right" then x = ap.X + as.X - self.Width end
        x = math.clamp(x, 6, math.max(6, vp.X - self.Width - 6))
        if self.Up then
            holder.AnchorPoint = Vector2.new(0, 1)
            holder.Position = UDim2.fromOffset(x, ap.Y - 4)
        else
            holder.AnchorPoint = Vector2.new(0, 0)
            holder.Position = UDim2.fromOffset(x, ap.Y + as.Y + 4)
        end
    end

    function popup:Open(anchor, height, opts)
        opts = opts or {}
        Library:ClosePopups(self)
        self.Anchor = anchor
        self.Align = opts.Align or "Left"
        self.Width = opts.Width or self.Width
        local vp = Viewport()
        local ap, as = anchor.AbsolutePosition, anchor.AbsoluteSize
        local below = vp.Y - (ap.Y + as.Y) - 10
        local above = ap.Y - 10
        self.Up = below < height and above > below
        self.Height = math.max(40, math.min(height, self.Up and above or below))
        self.IsOpen = true
        Library.OpenPopups[self] = true
        holder.Size = UDim2.fromOffset(self.Width, 0)
        self:_Place()
        holder.Visible = true
        Tween(holder, TI.Normal, { Size = UDim2.fromOffset(self.Width, self.Height) })
        if self._conn then self._conn:Disconnect() end
        self._conn = RunService.RenderStepped:Connect(function()
            if not self.Anchor or not IsShown(self.Anchor) then
                self:Close()
                return
            end
            self:_Place()
        end)
        if self.OnOpen then Safe(self.OnOpen) end
    end

    function popup:Close()
        if not self.IsOpen then return end
        self.IsOpen = false
        Library.OpenPopups[self] = nil
        if self._conn then
            self._conn:Disconnect()
            self._conn = nil
        end
        Tween(holder, TI.Fast, { Size = UDim2.fromOffset(self.Width, 0) })
        task.delay(0.14, function()
            if not self.IsOpen and holder.Parent then holder.Visible = false end
        end)
        if self.OnClose then Safe(self.OnClose) end
    end

    function popup:Destroy()
        self:Close()
        holder:Destroy()
    end

    return popup
end

--------------------------------------------------------------------------------
-- KeyPicker e ColorPicker (usados standalone e como addons de Toggle/Label)
--------------------------------------------------------------------------------
local function KeyName(k)
    if not k or k == Enum.KeyCode.Unknown then return "Nenhuma" end
    return k.Name
end

local function BuildKeyPicker(right, idx, opts, toggleObj)
    local kp = {
        Type = "KeyPicker",
        Value = opts.Default or Enum.KeyCode.Unknown,
        Mode = opts.Mode or (toggleObj and "Toggle" or "Press"),
        Callback = opts.Callback,
        Pressed = opts.Pressed,
        Picking = false,
        _cb = {},
    }
    if type(kp.Value) == "string" then
        local ok, k = pcall(function() return Enum.KeyCode[kp.Value] end)
        kp.Value = (ok and k) or Enum.KeyCode.Unknown
    end

    local btn, stroke = New("TextButton", {
        Name = "KeyPicker",
        LayoutOrder = 10,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.fromOffset(0, 20),
        Text = KeyName(kp.Value),
        TextSize = 12,
        Corner = 4,
        Stroke = "Outline",
        Theme = {
            BackgroundColor3 = "Secondary",
            TextColor3 = function() return kp.Picking and Scheme.Accent or Scheme.Muted end,
        },
        Parent = right,
    })
    Pad(btn, 8, 0, 8, 0)
    local limit = Instance.new("UISizeConstraint")
    limit.MinSize = Vector2.new(40, 20)
    limit.Parent = btn
    Register(stroke, { Color = function() return kp.Picking and Scheme.Accent or Scheme.Outline end })
    MakeHover(btn, "Secondary", 0.04)
    kp.Button = btn

    local function Visual()
        btn.Text = kp.Picking and "..." or KeyName(kp.Value)
        Tween(btn, TI.Fast, { TextColor3 = kp.Picking and Scheme.Accent or Scheme.Muted })
        Tween(stroke, TI.Fast, { Color = kp.Picking and Scheme.Accent or Scheme.Outline })
    end

    function kp:SetValue(key, silent)
        self.Value = key or Enum.KeyCode.Unknown
        Visual()
        if not silent then Fire(self, self.Value) end
    end
    function kp:OnChanged(fn) table.insert(self._cb, fn) end
    function kp:GetValue() return self.Value end
    function kp:_StopPicking()
        if not self.Picking then return end
        self.Picking = false
        Visual()
    end
    function kp:_Press(began)
        if toggleObj then
            if self.Mode == "Hold" then
                toggleObj:SetValue(began)
            elseif began then
                toggleObj:SetValue(not toggleObj.Value)
            end
        end
        if began then Safe(self.Pressed, self.Value) end
    end
    function kp:Destroy()
        for i, v in ipairs(Library.KeyPickers) do
            if v == self then
                table.remove(Library.KeyPickers, i)
                break
            end
        end
        btn:Destroy()
    end

    btn.MouseButton1Click:Connect(function()
        PlayClick()
        if kp.Picking then
            kp:_StopPicking()
            return
        end
        for _, other in ipairs(Library.KeyPickers) do other:_StopPicking() end
        kp.Picking = true
        Visual()
    end)

    table.insert(Library.KeyPickers, kp)
    RegisterOption(idx, kp)
    return kp
end

local function BuildColorPicker(right, idx, opts)
    local cp = { Type = "ColorPicker", Callback = opts.Callback, _cb = {} }
    local h, s, v = (opts.Default or Color3.fromRGB(255, 255, 255)):ToHSV()
    cp.Value = Color3.fromHSV(h, s, v)

    local swatch = New("TextButton", {
        Name = "ColorPicker",
        LayoutOrder = 5,
        Size = UDim2.fromOffset(26, 16),
        BackgroundTransparency = 0,
        BackgroundColor3 = cp.Value,
        Corner = 4,
        Stroke = "Outline",
        Parent = right,
    })
    cp.Button = swatch

    local popup, svBase, svCursor, hueCursor, rBox, gBox, bBox, hexBox

    local function Sync(silent)
        cp.Value = Color3.fromHSV(h, s, v)
        swatch.BackgroundColor3 = cp.Value
        if popup then
            svBase.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
            svCursor.Position = UDim2.fromScale(s, 1 - v)
            hueCursor.Position = UDim2.fromScale(h, 0.5)
            local c = cp.Value
            local r, g, b = math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)
            if not rBox:IsFocused() then rBox.Text = tostring(r) end
            if not gBox:IsFocused() then gBox.Text = tostring(g) end
            if not bBox:IsFocused() then bBox.Text = tostring(b) end
            if not hexBox:IsFocused() then hexBox.Text = string.format("#%02X%02X%02X", r, g, b) end
        end
        if not silent then Fire(cp, cp.Value) end
    end

    local function SetFromColor(c)
        local nh, ns, nv = c:ToHSV()
        if ns > 0 and nv > 0 then h = nh end
        s, v = ns, nv
    end

    local function Build()
        popup = CreatePopup(214)
        local inner = popup.Inner

        svBase = New("Frame", {
            Name = "SV",
            Position = UDim2.fromOffset(10, 10),
            Size = UDim2.fromOffset(194, 104),
            BackgroundColor3 = Color3.fromHSV(h, 1, 1),
            Corner = 4,
            Parent = inner,
        })
        local white = New("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(1, 1, 1),
            Corner = 4,
            Parent = svBase,
        })
        local g1 = Instance.new("UIGradient")
        g1.Transparency = NumberSequence.new(0, 1)
        g1.Parent = white
        local black = New("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(0, 0, 0),
            Corner = 4,
            Parent = svBase,
        })
        local g2 = Instance.new("UIGradient")
        g2.Rotation = 90
        g2.Transparency = NumberSequence.new(1, 0)
        g2.Parent = black

        svCursor = New("Frame", {
            Name = "Cursor",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(10, 10),
            BackgroundTransparency = 1,
            Corner = UDim.new(1, 0),
            Stroke = { Color = "Text", Thickness = 2 },
            Parent = svBase,
        })
        local svHit = New("TextButton", { Size = UDim2.fromScale(1, 1), Parent = svBase })

        local hueBar = New("Frame", {
            Name = "Hue",
            Position = UDim2.fromOffset(10, 122),
            Size = UDim2.fromOffset(194, 12),
            BackgroundColor3 = Color3.new(1, 1, 1),
            Corner = 6,
            Parent = inner,
        })
        local keys = {}
        for i = 0, 6 do
            keys[#keys + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6, 1, 1))
        end
        local g3 = Instance.new("UIGradient")
        g3.Color = ColorSequence.new(keys)
        g3.Parent = hueBar
        hueCursor = New("Frame", {
            Name = "Cursor",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(4, 18),
            BackgroundColor3 = Color3.new(1, 1, 1),
            Corner = 2,
            Stroke = { Color = "Background", Thickness = 1 },
            Parent = hueBar,
        })
        local hueHit = New("TextButton", { Size = UDim2.fromScale(1, 1), Parent = hueBar })

        local function MakeBox(x, w, placeholder)
            local f = New("Frame", {
                Position = UDim2.fromOffset(x, 144),
                Size = UDim2.fromOffset(w, 22),
                Corner = 4,
                Stroke = "Outline",
                Theme = { BackgroundColor3 = "Tertiary" },
                Parent = inner,
            })
            local tb = New("TextBox", {
                Size = UDim2.fromScale(1, 1),
                Text = "",
                PlaceholderText = placeholder,
                TextSize = 12,
                ClipsDescendants = true,
                Theme = { PlaceholderColor3 = "Muted" },
                Parent = f,
            })
            return tb
        end
        rBox = MakeBox(10, 40, "R")
        gBox = MakeBox(54, 40, "G")
        bBox = MakeBox(98, 40, "B")
        hexBox = MakeBox(142, 62, "#HEX")

        local function FromRGB()
            local r, g, b = tonumber(rBox.Text), tonumber(gBox.Text), tonumber(bBox.Text)
            if r and g and b then
                SetFromColor(Color3.fromRGB(math.clamp(r, 0, 255), math.clamp(g, 0, 255), math.clamp(b, 0, 255)))
            end
            Sync()
        end
        rBox.FocusLost:Connect(FromRGB)
        gBox.FocusLost:Connect(FromRGB)
        bBox.FocusLost:Connect(FromRGB)
        hexBox.FocusLost:Connect(function()
            local hex = hexBox.Text:gsub("#", "")
            if #hex == 6 and tonumber(hex, 16) then
                local n = tonumber(hex, 16)
                SetFromColor(Color3.fromRGB(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256))
            end
            Sync()
        end)

        local function UpdateSV(input)
            local pos = PointerPos(input)
            local ap, as = svBase.AbsolutePosition, svBase.AbsoluteSize
            s = math.clamp((pos.X - ap.X) / math.max(as.X, 1), 0, 1)
            v = 1 - math.clamp((pos.Y - ap.Y) / math.max(as.Y, 1), 0, 1)
            Sync()
        end
        local function UpdateHue(input)
            local pos = PointerPos(input)
            local ap, as = hueBar.AbsolutePosition, hueBar.AbsoluteSize
            h = math.clamp((pos.X - ap.X) / math.max(as.X, 1), 0, 1)
            Sync()
        end
        BindDrag(svHit, UpdateSV, UpdateSV)
        BindDrag(hueHit, UpdateHue, UpdateHue)
        Sync(true)
    end

    function cp:SetValue(color, silent)
        SetFromColor(color)
        Sync(silent)
    end
    function cp:OnChanged(fn) table.insert(self._cb, fn) end
    function cp:GetValue() return self.Value end
    function cp:Destroy()
        if popup then popup:Destroy() end
        swatch:Destroy()
    end

    swatch.MouseButton1Click:Connect(function()
        PlayClick()
        if not popup then Build() end
        if popup.IsOpen then
            popup:Close()
        else
            popup:Open(swatch, 176, { Width = 214, Align = "Right" })
        end
    end)

    RegisterOption(idx, cp)
    return cp
end

--------------------------------------------------------------------------------
-- Container: API de elementos (Groupbox e Sub-abas de Tabbox)
--------------------------------------------------------------------------------
local Container = {}
Container.__index = Container

function Container:_Row(height, text, opts)
    opts = opts or {}
    self._order = (self._order or 0) + 1
    local row = New("Frame", {
        Name = "Row",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, height),
        LayoutOrder = self._order,
        Parent = self.Container,
    })
    local hit
    if opts.Hit then
        hit = New("TextButton", { Name = "Hit", Size = UDim2.fromScale(1, 1), Parent = row })
    end
    local topH = opts.TopHeight or height
    local label
    if not opts.NoLabel then
        label = New("TextLabel", {
            Name = "Label",
            Text = text or "",
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Size = UDim2.new(1, 0, 0, topH),
            Parent = row,
        })
        if text and self.Tab then table.insert(self.Tab._search, tostring(text):lower()) end
    end
    local right = New("Frame", {
        Name = "Right",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0, topH / 2),
        Size = UDim2.fromOffset(0, 20),
        AutomaticSize = Enum.AutomaticSize.X,
        Parent = row,
    })
    local layout = List(right, 6, Enum.FillDirection.Horizontal)
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    if label then
        right:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
            local w = right.AbsoluteSize.X
            label.Size = UDim2.new(1, w > 0 and -(w + 8) or 0, 0, topH)
        end)
    end
    return row, right, label, hit
end

local function FinishObject(obj, row, opts)
    obj.Row = row
    if opts and opts.Tooltip then obj.TooltipHandle = Library:AddTooltip(row, opts.Tooltip) end
    function obj:SetTooltip(text)
        if self.TooltipHandle then
            self.TooltipHandle:SetText(text)
        else
            self.TooltipHandle = Library:AddTooltip(row, text)
        end
    end
    function obj:SetVisible(v) row.Visible = v and true or false end
    function obj:OnChanged(fn) table.insert(self._cb, fn) end
    function obj:GetValue() return self.Value end
    if not obj.Destroy then
        function obj:Destroy() row:Destroy() end
    end
    return obj
end

local function AttachAddons(obj, right)
    function obj:AddKeyPicker(kidx, kopts)
        kidx, kopts = Args(kidx, kopts)
        return BuildKeyPicker(right, kidx, kopts, obj)
    end
    function obj:AddColorPicker(cidx, copts)
        cidx, copts = Args(cidx, copts)
        return BuildColorPicker(right, cidx, copts)
    end
end

-- Label ---------------------------------------------------------------------
function Container:AddLabel(text, wrap)
    local obj = { Type = "Label", Value = text, _cb = {} }
    if wrap then
        self._order = (self._order or 0) + 1
        local row = New("Frame", {
            Name = "Row",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 18),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = self._order,
            Parent = self.Container,
        })
        local label = New("TextLabel", {
            Text = text,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            Size = UDim2.new(1, 0, 0, 18),
            AutomaticSize = Enum.AutomaticSize.Y,
            Theme = { TextColor3 = "Muted" },
            Parent = row,
        })
        if self.Tab then table.insert(self.Tab._search, tostring(text):lower()) end
        function obj:SetText(t) label.Text = t self.Value = t end
        return FinishObject(obj, row)
    end
    local row, right, label = self:_Row(22, text)
    function obj:SetText(t) label.Text = t self.Value = t end
    AttachAddons(obj, right)
    return FinishObject(obj, row)
end

-- Divider -------------------------------------------------------------------
function Container:AddDivider()
    self._order = (self._order or 0) + 1
    local row = New("Frame", {
        Name = "Divider",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 9),
        LayoutOrder = self._order,
        Parent = self.Container,
    })
    New("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromScale(0, 0.5),
        Size = UDim2.new(1, 0, 0, 1),
        Theme = { BackgroundColor3 = "Outline" },
        Parent = row,
    })
    return FinishObject({ Type = "Divider", _cb = {} }, row)
end

-- Toggle --------------------------------------------------------------------
function Container:AddToggle(idx, opts)
    idx, opts = Args(idx, opts)
    local obj = { Type = "Toggle", Value = opts.Default == true, Callback = opts.Callback, _cb = {}, _watch = {} }
    local row, right, _, hit = self:_Row(26, opts.Text or idx or "Toggle", { Hit = true })

    local hovered = false
    local function trackColor()
        if obj.Value then return hovered and Lighten(Scheme.Accent, 0.06) or Scheme.Accent end
        return hovered and Lighten(Scheme.Tertiary, 0.05) or Scheme.Tertiary
    end
    local function knobColor()
        return obj.Value and Color3.new(1, 1, 1) or Color3.fromRGB(170, 170, 178)
    end

    local track = New("Frame", {
        Name = "Track",
        LayoutOrder = 100,
        Size = UDim2.fromOffset(36, 18),
        Corner = UDim.new(1, 0),
        Theme = { BackgroundColor3 = trackColor },
        Parent = right,
    })
    local knob = New("Frame", {
        Name = "Knob",
        AnchorPoint = Vector2.new(0, 0.5),
        Size = UDim2.fromOffset(12, 12),
        Position = obj.Value and UDim2.new(1, -15, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
        Corner = UDim.new(1, 0),
        Theme = { BackgroundColor3 = knobColor },
        Parent = track,
    })

    local function Apply(animate)
        local pos = obj.Value and UDim2.new(1, -15, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
        if animate then
            Tween(knob, TI.Spring, { Position = pos })
            Tween(knob, TI.Normal, { BackgroundColor3 = knobColor() })
            Tween(track, TI.Normal, { BackgroundColor3 = trackColor() })
        else
            knob.Position = pos
            knob.BackgroundColor3 = knobColor()
            track.BackgroundColor3 = trackColor()
        end
    end

    function obj:SetValue(v, silent)
        v = v and true or false
        if v == self.Value then return end
        self.Value = v
        Apply(true)
        for _, w in ipairs(self._watch) do Safe(w, v) end
        if not silent then Fire(self, v) end
    end

    hit.MouseEnter:Connect(function()
        hovered = true
        Tween(track, TI.Fast, { BackgroundColor3 = trackColor() })
    end)
    hit.MouseLeave:Connect(function()
        hovered = false
        Tween(track, TI.Fast, { BackgroundColor3 = trackColor() })
    end)
    hit.MouseButton1Click:Connect(function()
        PlayClick()
        obj:SetValue(not obj.Value)
    end)

    AttachAddons(obj, right)
    RegisterOption(idx, obj)
    return FinishObject(obj, row, opts)
end

-- Button --------------------------------------------------------------------
function Container:AddButton(idx, opts)
    idx, opts = Args(idx, opts)
    if type(idx) == "string" and not opts.Text then opts.Text = idx end
    local obj = { Type = "Button", _cb = {} }
    local row = self:_Row(30, nil, { NoLabel = true })
    local btn, stroke = New("TextButton", {
        Name = "Button",
        Size = UDim2.fromScale(1, 1),
        Text = opts.Text or "Botão",
        BackgroundTransparency = 0,
        Corner = 5,
        Stroke = "Outline",
        Parent = row,
    })
    MakeHover(btn, "Secondary", 0.05)
    if self.Tab then table.insert(self.Tab._search, tostring(opts.Text or ""):lower()) end

    if opts.Icon then
        MakeIcon(btn, opts.Icon, 14, "Text", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 10, 0.5, 0),
        })
    end

    btn.MouseButton1Click:Connect(function()
        PlayClick()
        Tween(stroke, TI.Fast, { Color = Scheme.Accent })
        task.delay(0.16, function()
            if stroke.Parent then Tween(stroke, TI.Normal, { Color = Scheme.Outline }) end
        end)
        Safe(opts.Callback)
        for _, f in ipairs(obj._cb) do Safe(f) end
    end)

    function obj:SetText(t) btn.Text = t end
    RegisterOption(type(idx) == "string" and idx or nil, obj)
    return FinishObject(obj, row, opts)
end

-- Slider --------------------------------------------------------------------
function Container:AddSlider(idx, opts)
    idx, opts = Args(idx, opts)
    local min, max = opts.Min or 0, opts.Max or 100
    local decimals = opts.Rounding or 0
    local suffix = opts.Suffix or ""
    local obj = { Type = "Slider", Min = min, Max = max, Callback = opts.Callback, _cb = {} }
    obj.Value = math.clamp(opts.Default or min, min, max)

    local row, right = self:_Row(42, opts.Text or idx or "Slider", { TopHeight = 18 })
    local valueLbl = New("TextLabel", {
        Name = "Value",
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.fromOffset(0, 18),
        TextXAlignment = Enum.TextXAlignment.Right,
        TextSize = 12,
        Theme = { TextColor3 = "Muted" },
        Parent = right,
    })
    local track = New("Frame", {
        Name = "Track",
        Position = UDim2.fromOffset(0, 28),
        Size = UDim2.new(1, 0, 0, 6),
        Corner = UDim.new(1, 0),
        Theme = { BackgroundColor3 = "Tertiary" },
        Parent = row,
    })
    local fill = New("Frame", {
        Name = "Fill",
        Size = UDim2.fromScale(0, 1),
        Corner = UDim.new(1, 0),
        Theme = { BackgroundColor3 = "Accent" },
        Parent = track,
    })
    local knob = New("Frame", {
        Name = "Knob",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(1, 0.5),
        Size = UDim2.fromOffset(12, 12),
        BackgroundColor3 = Color3.new(1, 1, 1),
        Corner = UDim.new(1, 0),
        Parent = fill,
    })
    local hit = New("TextButton", {
        Name = "Hit",
        Position = UDim2.fromOffset(0, 20),
        Size = UDim2.new(1, 0, 0, 22),
        Parent = row,
    })

    local function Round(x)
        local m = 10 ^ decimals
        return math.floor(x * m + 0.5) / m
    end
    local function Display(x)
        return string.format("%." .. decimals .. "f", x) .. suffix
    end

    function obj:SetValue(x, silent)
        x = math.clamp(Round(tonumber(x) or min), min, max)
        local changed = x ~= self.Value
        self.Value = x
        local pct = (max == min) and 0 or (x - min) / (max - min)
        Tween(fill, TweenInfo.new(0.06, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(pct, 1) })
        valueLbl.Text = Display(x)
        if changed and not silent then Fire(self, x) end
    end

    local function UpdateFrom(input)
        local pos = PointerPos(input)
        local pct = math.clamp((pos.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
        obj:SetValue(min + (max - min) * pct)
    end
    BindDrag(hit, function(input)
        Tween(knob, TI.Fast, { Size = UDim2.fromOffset(15, 15) })
        UpdateFrom(input)
    end, UpdateFrom, function()
        Tween(knob, TI.Fast, { Size = UDim2.fromOffset(12, 12) })
    end, true)

    -- estado inicial (sem callback)
    local pct0 = (max == min) and 0 or (obj.Value - min) / (max - min)
    fill.Size = UDim2.fromScale(pct0, 1)
    valueLbl.Text = Display(obj.Value)

    RegisterOption(idx, obj)
    return FinishObject(obj, row, opts)
end

-- Dropdown ------------------------------------------------------------------
function Container:AddDropdown(idx, opts)
    idx, opts = Args(idx, opts)
    local obj = {
        Type = "Dropdown",
        Values = opts.Values or {},
        Multi = opts.Multi == true,
        Callback = opts.Callback,
        _cb = {},
    }
    local maxVisible = opts.MaxVisible or 6
    local placeholder = opts.Placeholder or "Selecione..."

    if obj.Multi then
        obj.Value = {}
        local d = opts.Default
        if type(d) == "table" then
            for k, val in pairs(d) do
                if type(k) == "number" then obj.Value[val] = true else obj.Value[k] = val and true or nil end
            end
        end
    else
        local d = opts.Default
        if type(d) == "number" then d = obj.Values[d] end
        obj.Value = d
    end

    local row = self:_Row(50, opts.Text or idx or "Dropdown", { TopHeight = 18 })
    local box = New("TextButton", {
        Name = "Box",
        Position = UDim2.fromOffset(0, 22),
        Size = UDim2.new(1, 0, 0, 26),
        BackgroundTransparency = 0,
        Corner = 5,
        Stroke = "Outline",
        Parent = row,
    })
    MakeHover(box, "Secondary", 0.04)
    local valueLbl = New("TextLabel", {
        Name = "Value",
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(1, -34, 1, 0),
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = box,
    })
    local chevron = MakeIcon(box, "chevron", 12, "Muted", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
    })

    local popup = CreatePopup(100)
    local list = New("ScrollingFrame", {
        Name = "List",
        Size = UDim2.fromScale(1, 1),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ElasticBehavior = Enum.ElasticBehavior.Never,
        Theme = { ScrollBarImageColor3 = "Accent" },
        Parent = popup.Inner,
    })
    Pad(list, 4, 4, 4, 4)
    List(list, 2)

    local items = {}
    local function IsSelected(val)
        if obj.Multi then return obj.Value[val] == true end
        return obj.Value == val
    end
    local function DisplayText()
        if obj.Multi then
            local names = {}
            for _, val in ipairs(obj.Values) do
                if obj.Value[val] then names[#names + 1] = tostring(val) end
            end
            return #names > 0 and table.concat(names, ", ") or "Nenhum"
        end
        return obj.Value ~= nil and tostring(obj.Value) or placeholder
    end
    local function RefreshItems()
        valueLbl.Text = DisplayText()
        for _, it in ipairs(items) do
            local sel = IsSelected(it.Val)
            it.Check.Visible = sel
            Tween(it.Btn, TI.Fast, { TextColor3 = sel and Scheme.Accent or Scheme.Text })
        end
    end

    local function Select(val)
        if obj.Multi then
            obj.Value[val] = (not obj.Value[val]) and true or nil
            RefreshItems()
            Fire(obj, obj.Value)
        else
            obj:SetValue(val)
            popup:Close()
        end
    end

    local function Rebuild()
        for _, it in ipairs(items) do it.Btn:Destroy() end
        items = {}
        for i, val in ipairs(obj.Values) do
            local btn = New("TextButton", {
                Name = "Item",
                LayoutOrder = i,
                Size = UDim2.new(1, 0, 0, 24),
                Text = tostring(val),
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                BackgroundTransparency = 1,
                Corner = 4,
                Theme = { BackgroundColor3 = "Tertiary" },
                Parent = list,
            })
            Pad(btn, 8, 0, 26, 0)
            Register(btn, { TextColor3 = function() return IsSelected(val) and Scheme.Accent or Scheme.Text end })
            local check = MakeIcon(btn, "check", 12, "Accent", {
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, 18, 0.5, 0),
            })
            btn.MouseEnter:Connect(function() Tween(btn, TI.Fast, { BackgroundTransparency = 0.4 }) end)
            btn.MouseLeave:Connect(function() Tween(btn, TI.Fast, { BackgroundTransparency = 1 }) end)
            btn.MouseButton1Click:Connect(function()
                PlayClick()
                Select(val)
            end)
            items[#items + 1] = { Btn = btn, Check = check, Val = val }
        end
        RefreshItems()
    end

    function obj:SetValue(val, silent)
        if self.Multi then
            local set = {}
            if type(val) == "table" then
                for k, x in pairs(val) do
                    if type(k) == "number" then set[x] = true else set[k] = x and true or nil end
                end
            end
            self.Value = set
        else
            if type(val) == "number" then val = self.Values[val] end
            self.Value = val
        end
        RefreshItems()
        if not silent then Fire(self, self.Value) end
    end
    function obj:SetValues(values)
        self.Values = values or {}
        if self.Multi then
            local keep = {}
            for _, v in ipairs(self.Values) do
                if self.Value[v] then keep[v] = true end
            end
            self.Value = keep
        else
            local found = false
            for _, v in ipairs(self.Values) do
                if v == self.Value then found = true end
            end
            if not found then self.Value = nil end
        end
        Rebuild()
    end
    function obj:Destroy()
        popup:Destroy()
        row:Destroy()
    end

    popup.OnClose = function()
        Tween(chevron, TI.Normal, { Rotation = 0 })
    end
    box.MouseButton1Click:Connect(function()
        PlayClick()
        if popup.IsOpen then
            popup:Close()
            return
        end
        local n = #obj.Values
        local h = n == 0 and 32 or (math.min(n, maxVisible) * 24 + (math.min(n, maxVisible) - 1) * 2 + 8)
        popup:Open(box, h, { Width = box.AbsoluteSize.X, Align = "Left" })
        Tween(chevron, TI.Normal, { Rotation = 180 })
    end)

    Rebuild()
    RegisterOption(idx, obj)
    return FinishObject(obj, row, opts)
end

-- Input ---------------------------------------------------------------------
function Container:AddInput(idx, opts)
    idx, opts = Args(idx, opts)
    local obj = { Type = "Input", Value = opts.Default or "", Callback = opts.Callback, _cb = {} }
    local row = self:_Row(50, opts.Text or idx or "Input", { TopHeight = 18 })
    local box, stroke = New("Frame", {
        Name = "Box",
        Position = UDim2.fromOffset(0, 22),
        Size = UDim2.new(1, 0, 0, 26),
        Corner = 5,
        Stroke = "Outline",
        Theme = { BackgroundColor3 = "Secondary" },
        Parent = row,
    })
    local focused = false
    Register(stroke, { Color = function() return focused and Scheme.Accent or Scheme.Outline end })

    local tb = New("TextBox", {
        Name = "TextBox",
        Size = UDim2.fromScale(1, 1),
        Text = obj.Value,
        PlaceholderText = opts.Placeholder or "",
        TextXAlignment = Enum.TextXAlignment.Left,
        ClipsDescendants = true,
        Theme = { PlaceholderColor3 = "Muted" },
        Parent = box,
    })
    Pad(tb, 10, 0, 10, 0)
    if opts.MaxLength then tb.MaxVisibleGraphemes = -1 end

    tb.Focused:Connect(function()
        focused = true
        Tween(stroke, TI.Fast, { Color = Scheme.Accent })
    end)
    tb.FocusLost:Connect(function(enter)
        focused = false
        Tween(stroke, TI.Normal, { Color = Scheme.Outline })
        obj.Value = tb.Text
        if not opts.Finished or enter then Fire(obj, tb.Text, enter) end
    end)
    if opts.Numeric then
        tb:GetPropertyChangedSignal("Text"):Connect(function()
            local clean = (tb.Text:gsub("[^%d%.%-]", ""))
            if clean ~= tb.Text then tb.Text = clean end
        end)
    end
    if opts.MaxLength then
        tb:GetPropertyChangedSignal("Text"):Connect(function()
            if #tb.Text > opts.MaxLength then tb.Text = tb.Text:sub(1, opts.MaxLength) end
        end)
    end

    function obj:SetValue(text, silent)
        self.Value = tostring(text or "")
        tb.Text = self.Value
        if not silent then Fire(self, self.Value) end
    end

    RegisterOption(idx, obj)
    return FinishObject(obj, row, opts)
end

-- KeyPicker / ColorPicker standalone ----------------------------------------
function Container:AddKeyPicker(idx, opts)
    idx, opts = Args(idx, opts)
    local row, right = self:_Row(26, opts.Text or idx or "Tecla de atalho")
    local kp = BuildKeyPicker(right, idx, opts, nil)
    return FinishObject(kp, row, opts)
end

function Container:AddColorPicker(idx, opts)
    idx, opts = Args(idx, opts)
    local row, right = self:_Row(26, opts.Text or idx or "Cor")
    local cp = BuildColorPicker(right, idx, opts)
    return FinishObject(cp, row, opts)
end

--------------------------------------------------------------------------------
-- Boxes: Groupbox e Tabbox
--------------------------------------------------------------------------------
-- Dependency Box ------------------------------------------------------------
-- Caixa invisível por padrão; aparece (fade + scale) quando todas as
-- dependências estão satisfeitas. Aceita Toggles ou pares { Toggle, valorEsperado }.
function Container:AddDependencyBox()
    self._order = (self._order or 0) + 1
    local wrapper = New("Frame", {
        Name = "DependencyBox",
        BackgroundTransparency = 1,
        Visible = false,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = self._order,
        Parent = self.Container,
    })
    -- CanvasGroup (para o fade) com folga lateral de 8px, assim o knob do
    -- slider e os contornos não são cortados pelo clip do grupo
    local group = New("CanvasGroup", {
        Name = "Group",
        BackgroundTransparency = 1,
        GroupTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.fromScale(0.5, 0),
        Size = UDim2.new(1, 16, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Parent = wrapper,
    })
    Pad(group, 8, 0, 8, 0)
    List(group, 8)
    local scale = Instance.new("UIScale")
    scale.Scale = 0.96
    scale.Parent = group

    local dep = setmetatable({
        Container = group,
        Tab = self.Tab,
        Wrapper = wrapper,
        Shown = false,
        Dependencies = {},
        _order = 0,
        _gen = 0,
    }, Container)

    local token = 0
    local function Present(v, instant)
        if dep.Shown == v and not instant then return end
        dep.Shown = v
        token = token + 1
        local my = token
        if v then
            wrapper.Visible = true
            if instant then
                group.GroupTransparency = 0
                scale.Scale = 1
            else
                Tween(group, TI.Normal, { GroupTransparency = 0 })
                Tween(scale, TI.Slow, { Scale = 1 })
            end
        else
            if instant then
                group.GroupTransparency = 1
                scale.Scale = 0.96
                wrapper.Visible = false
            else
                Tween(group, TI.Fast, { GroupTransparency = 1 })
                Tween(scale, TI.Fast, { Scale = 0.96 })
                task.delay(0.16, function()
                    if token == my and not dep.Shown then wrapper.Visible = false end
                end)
            end
        end
    end

    function dep:SetupDependencies(deps)
        self.Dependencies = deps or {}
        self._gen = self._gen + 1
        local gen = self._gen

        local function Evaluate(instant)
            if self._gen ~= gen then return end
            local ok = true
            for _, d in ipairs(self.Dependencies) do
                local obj, want = d, true
                if d.Type == nil and d[1] ~= nil then
                    obj = d[1]
                    if d[2] ~= nil then want = d[2] end
                end
                if obj.Value ~= want then ok = false end
            end
            Present(ok, instant)
        end

        for _, d in ipairs(self.Dependencies) do
            local obj = (d.Type == nil and d[1] ~= nil) and d[1] or d
            if obj._watch then
                table.insert(obj._watch, function() Evaluate(false) end)
            elseif obj.OnChanged then
                obj:OnChanged(function() Evaluate(false) end)
            end
        end
        Evaluate(true)
        return self
    end

    function dep:Destroy() wrapper:Destroy() end
    return dep
end

local function CreateBoxWrapper(column, order)
    local wrapper = New("Frame", {
        Name = "BoxWrapper",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 40),
        LayoutOrder = order,
        Parent = column,
    })
    AddShadow(wrapper, 14, 0.6, 3)
    local box = New("Frame", {
        Name = "Box",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Corner = 6,
        Stroke = "Outline",
        Theme = { BackgroundColor3 = "Main" },
        Parent = wrapper,
    })
    List(box, 0)
    local function Update()
        wrapper.Size = UDim2.new(1, 0, 0, math.ceil(Unscale(box.AbsoluteSize.Y)))
    end
    box:GetPropertyChangedSignal("AbsoluteSize"):Connect(Update)
    task.defer(Update)
    return wrapper, box
end

local function CreateBody(parent, order)
    local body = New("Frame", {
        Name = "Body",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        ClipsDescendants = true,
        LayoutOrder = order,
        Parent = parent,
    })
    Pad(body, 12, 6, 12, 12)
    local layout = List(body, 8)
    return body, layout
end

local Tab = {}
Tab.__index = Tab

function Tab:_NextOrder()
    self._n = (self._n or 0) + 1
    return self._n
end

function Tab:_AddGroupbox(column, name, icon)
    local wrapper, box = CreateBoxWrapper(column, self:_NextOrder())
    table.insert(self._search, tostring(name):lower())

    local header = New("Frame", {
        Name = "Header",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = 1,
        Parent = box,
    })
    local ix = 12
    if icon then
        local ic = MakeIcon(header, icon, 14, "Accent", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 12, 0.5, 0),
        })
        if ic then ix = 32 end
    end
    local title = New("TextLabel", {
        Name = "Title",
        Text = name,
        Font = Scheme.FontBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(ix, 0),
        Size = UDim2.new(1, -(ix + 34), 1, 0),
        Parent = header,
    })
    local chevron = MakeIcon(header, "chevron", 12, "Muted", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(1, -18, 0.5, 0),
    })
    local headBtn = New("TextButton", { Name = "Toggle", Size = UDim2.fromScale(1, 1), Parent = header })
    New("Frame", {
        Name = "Line",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 1),
        Theme = { BackgroundColor3 = "Outline" },
        Parent = header,
    })

    local body, bodyLayout = CreateBody(box, 2)
    local gb = setmetatable({ Container = body, Tab = self, Wrapper = wrapper, _order = 0, Collapsed = false }, Container)

    local token = 0
    function gb:SetCollapsed(c)
        c = c and true or false
        if c == self.Collapsed then return end
        self.Collapsed = c
        token = token + 1
        local my = token
        if c then
            local h = Unscale(body.AbsoluteSize.Y)
            body.AutomaticSize = Enum.AutomaticSize.None
            body.Size = UDim2.new(1, 0, 0, h)
            Tween(body, TI.Normal, { Size = UDim2.new(1, 0, 0, 0) })
            Tween(chevron, TI.Normal, { Rotation = -90 })
        else
            local full = Unscale(bodyLayout.AbsoluteContentSize.Y) + 18
            local tw = Tween(body, TI.Normal, { Size = UDim2.new(1, 0, 0, full) })
            Tween(chevron, TI.Normal, { Rotation = 0 })
            tw.Completed:Connect(function()
                if token == my and not self.Collapsed then
                    body.AutomaticSize = Enum.AutomaticSize.Y
                    body.Size = UDim2.new(1, 0, 0, 0)
                end
            end)
        end
    end
    function gb:SetTitle(t) title.Text = t end
    local tabRef = self
    local window = self.Window
    local floating, shell, floatConn, floatRecord = false, nil, nil, nil
    local grab = Vector2.new(20, 16)
    local suppressClick, dragged = false, false
    local startPointer, lastPointer = Vector2.zero, Vector2.zero
    local boxStroke = box:FindFirstChildOfClass("UIStroke")
    gb._visible = true

    -- Botão de encaixe (aparece só quando a groupbox está flutuando)
    local dockBtn = New("TextButton", {
        Name = "Dock",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(1, -44, 0.5, 0),
        Size = UDim2.fromOffset(22, 22),
        BackgroundTransparency = 1,
        Visible = false,
        Corner = 5,
        Theme = { BackgroundColor3 = "Tertiary" },
        Parent = header,
    })
    local dockIcon = MakeIcon(dockBtn, "x", 10, "Muted", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
    })
    dockBtn.MouseEnter:Connect(function()
        Tween(dockBtn, TI.Fast, { BackgroundTransparency = 0.3 })
        TintIcon(dockIcon, Scheme.Text)
    end)
    dockBtn.MouseLeave:Connect(function()
        Tween(dockBtn, TI.Fast, { BackgroundTransparency = 1 })
        TintIcon(dockIcon, Scheme.Muted)
    end)

    local function SetDockHint(on)
        if boxStroke then
            Tween(boxStroke, TI.Fast, { Color = on and Scheme.Accent or Scheme.Outline })
        end
    end

    function gb:IsFloating() return floating end

    function gb:SetVisible(v)
        v = v and true or false
        self._visible = v
        if floating and shell then
            shell.Visible = v and window.Visible
        else
            wrapper.Visible = v
        end
        tabRef:UpdateColumnSizes()
    end

    function gb:PopOut(pointer)
        if floating then return end
        floating = true
        local ap, abs = box.AbsolutePosition, box.AbsoluteSize
        local w = math.clamp(math.floor(Unscale(abs.X)), 220, 420)
        local h = math.ceil(Unscale(abs.Y))
        grab = Vector2.new(math.clamp(pointer.X - ap.X, 14, w - 14), math.clamp(pointer.Y - ap.Y, 8, 26))
        Library._floatZ = (Library._floatZ or 1) + 1
        shell = New("Frame", {
            Name = "FloatingGroupbox",
            BackgroundTransparency = 1,
            Size = UDim2.fromOffset(w, h),
            Position = UDim2.fromOffset(pointer.X - grab.X, pointer.Y - grab.Y),
            ZIndex = Library._floatZ,
            Visible = window.Visible,
            Parent = Layers.Float,
        })
        AddShadow(shell, 18, 0.45, 6)
        box.Parent = shell
        wrapper.Visible = false
        dockBtn.Visible = true
        title.Size = UDim2.new(1, -(ix + 60), 1, 0)
        floatConn = box:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
            if shell then
                shell.Size = UDim2.fromOffset(shell.Size.X.Offset, math.ceil(Unscale(box.AbsoluteSize.Y)))
            end
        end)
        floatRecord = { Shell = shell, Gb = gb }
        table.insert(window._floats, floatRecord)
        Library:ClosePopups()
        tabRef:UpdateColumnSizes()
    end

    function gb:Dock()
        if not floating then return end
        floating = false
        if floatConn then
            floatConn:Disconnect()
            floatConn = nil
        end
        box.Parent = wrapper
        wrapper.Visible = gb._visible
        if shell then
            shell:Destroy()
            shell = nil
        end
        for i, r in ipairs(window._floats) do
            if r == floatRecord then
                table.remove(window._floats, i)
                break
            end
        end
        floatRecord = nil
        dockBtn.Visible = false
        title.Size = UDim2.new(1, -(ix + 34), 1, 0)
        SetDockHint(false)
        Library:ClosePopups()
        tabRef:UpdateColumnSizes()
    end

    function gb:Destroy()
        if floating then self:Dock() end
        wrapper:Destroy()
        tabRef:UpdateColumnSizes()
    end

    dockBtn.MouseButton1Click:Connect(function()
        PlayClick()
        gb:Dock()
    end)

    -- Arrastar o header: sair da janela vira float; soltar sobre a janela encaixa de volta
    BindDrag(headBtn, function(input)
        suppressClick, dragged = false, false
        startPointer = PointerPos(input)
        lastPointer = startPointer
        if floating and shell then
            Library._floatZ = (Library._floatZ or 1) + 1
            shell.ZIndex = Library._floatZ
        end
    end, function(input)
        local pt = PointerPos(input)
        lastPointer = pt
        local dist = (pt - startPointer).Magnitude
        if dist >= 6 then
            dragged = true
            suppressClick = true
        end
        if not floating then
            if dist < 14 then return end
            gb:PopOut(pt)
        end
        if not shell then return end
        local vp = Viewport()
        local w = shell.Size.X.Offset
        shell.Position = UDim2.fromOffset(
            math.clamp(pt.X - grab.X, 60 - w, vp.X - 60),
            math.clamp(pt.Y - grab.Y, 0, vp.Y - 40)
        )
        SetDockHint(window.Visible and PointInside(window.Holder, pt))
    end, function()
        if floating and dragged and window.Visible and PointInside(window.Holder, lastPointer) then
            gb:Dock()
        else
            SetDockHint(false)
        end
    end, true)

    headBtn.MouseButton1Click:Connect(function()
        if suppressClick then
            suppressClick = false
            return
        end
        PlayClick()
        gb:SetCollapsed(not gb.Collapsed)
    end)
    self:UpdateColumnSizes()
    return gb
end

function Tab:_AddTabbox(column)
    local wrapper, box = CreateBoxWrapper(column, self:_NextOrder())
    local header = New("Frame", {
        Name = "Header",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = 1,
        Parent = box,
    })
    local btnRow = New("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Parent = header,
    })
    List(btnRow, 0, Enum.FillDirection.Horizontal)
    New("Frame", {
        Name = "Line",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 1),
        Theme = { BackgroundColor3 = "Outline" },
        Parent = header,
    })

    local tabbox = { Tabs = {}, Active = nil, Wrapper = wrapper }
    local tab = self

    local function Select(t)
        if tabbox.Active == t then return end
        Library:ClosePopups()
        if tabbox.Active then
            local p = tabbox.Active
            p.Body.Visible = false
            p.Active = false
            Tween(p.Button, TI.Fast, { TextColor3 = Scheme.Muted })
            Tween(p.Underline, TI.Fast, { Size = UDim2.new(0, 0, 0, 2) })
        end
        tabbox.Active = t
        t.Active = true
        t.Body.Visible = true
        Tween(t.Button, TI.Fast, { TextColor3 = Scheme.Text })
        Tween(t.Underline, TI.Spring, { Size = UDim2.new(1, -16, 0, 2) })
    end

    function tabbox:AddTab(name)
        table.insert(tab._search, tostring(name):lower())
        local t = { Active = false }
        t.Button = New("TextButton", {
            Name = "TabBtn",
            Text = name,
            Font = Scheme.FontBold,
            Size = UDim2.new(1, 0, 1, 0),
            Parent = btnRow,
        })
        Register(t.Button, { TextColor3 = function() return t.Active and Scheme.Text or Scheme.Muted end })
        t.Underline = New("Frame", {
            Name = "Underline",
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.new(0.5, 0, 1, 0),
            Size = UDim2.new(0, 0, 0, 2),
            Corner = UDim.new(1, 0),
            Theme = { BackgroundColor3 = "Accent" },
            Parent = t.Button,
        })
        t.Body = CreateBody(box, 2)
        t.Body.Visible = false
        t.Container = setmetatable({ Container = t.Body, Tab = tab, _order = 0 }, Container)

        table.insert(self.Tabs, t)
        for _, other in ipairs(self.Tabs) do
            other.Button.Size = UDim2.new(1 / #self.Tabs, 0, 1, 0)
        end
        t.Button.MouseButton1Click:Connect(function()
            PlayClick()
            Select(t)
        end)
        if #self.Tabs == 1 then Select(t) end
        return t.Container
    end
    function tabbox:SetVisible(v)
        wrapper.Visible = v and true or false
        tab:UpdateColumnSizes()
    end
    function tabbox:Destroy()
        wrapper:Destroy()
        tab:UpdateColumnSizes()
    end
    self:UpdateColumnSizes()
    return tabbox
end

function Tab:AddLeftGroupbox(name, icon) return self:_AddGroupbox(self.Left, name, icon) end
function Tab:AddRightGroupbox(name, icon) return self:_AddGroupbox(self.Right, name, icon) end
function Tab:AddLeftTabbox() return self:_AddTabbox(self.Left) end
function Tab:AddRightTabbox() return self:_AddTabbox(self.Right) end

--------------------------------------------------------------------------------
-- Notificações
--------------------------------------------------------------------------------
local NotifyHolder = New("Frame", {
    Name = "Notifications",
    BackgroundTransparency = 1,
    AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -16, 1, -16),
    Size = UDim2.new(0, 300, 1, -32),
    Parent = Layers.Notify,
})
do
    local l = List(NotifyHolder, 8)
    l.VerticalAlignment = Enum.VerticalAlignment.Bottom
    l.HorizontalAlignment = Enum.HorizontalAlignment.Right
end

local NotifyTypes = {
    Success = { Color = "Success", Title = "Sucesso", Icon = "check" },
    Error = { Color = "Error", Title = "Erro", Icon = "x" },
    Warning = { Color = "Warning", Title = "Aviso", Glyph = "!" },
    Info = { Color = "Accent", Title = "Informação", Glyph = "i" },
}
local NotifyCount = 0

function Library:Notify(a, b, c)
    local opts
    if type(a) == "table" then opts = a else opts = { Description = a, Time = b, Type = c } end
    local kind = NotifyTypes[opts.Type or "Info"] or NotifyTypes.Info
    local duration = tonumber(opts.Time) or 4
    local W = math.min(300, Viewport().X - 32)
    NotifyHolder.Size = UDim2.new(0, W, 1, -32)

    local title = opts.Title or kind.Title
    local desc = tostring(opts.Description or "")
    local textW = W - 58
    local H = 44
    local descH = 0
    if desc ~= "" then
        descH = MeasureText(desc, 12, textW)
        H = math.max(52, 32 + descH + 14)
    end

    NotifyCount = NotifyCount + 1
    local wrapper = New("Frame", {
        Name = "Notification",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, H),
        LayoutOrder = NotifyCount,
        Parent = NotifyHolder,
    })
    local slide = New("Frame", {
        Name = "Slide",
        BackgroundTransparency = 1,
        Position = UDim2.new(1, 60, 0, 0),
        Size = UDim2.fromScale(1, 1),
        Parent = wrapper,
    })
    AddShadow(slide, 18, 0.5, 5)
    local card = New("Frame", {
        Name = "Card",
        Size = UDim2.fromScale(1, 1),
        ClipsDescendants = true,
        Corner = 8,
        Stroke = "Outline",
        Theme = { BackgroundColor3 = "Main" },
        Parent = slide,
    })

    local badge = New("Frame", {
        Name = "Badge",
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.fromOffset(12, 10),
        Size = UDim2.fromOffset(24, 24),
        BackgroundTransparency = 0.82,
        Corner = UDim.new(1, 0),
        Theme = { BackgroundColor3 = kind.Color },
        Parent = card,
    })
    if kind.Icon then
        MakeIcon(badge, kind.Icon, 12, kind.Color, {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
        })
    else
        New("TextLabel", {
            Text = kind.Glyph,
            Font = Scheme.FontBold,
            TextSize = 14,
            Size = UDim2.fromScale(1, 1),
            Theme = { TextColor3 = kind.Color },
            Parent = badge,
        })
    end
    New("TextLabel", {
        Name = "Title",
        Text = title,
        Font = Scheme.FontBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(46, 10),
        Size = UDim2.new(1, -58, 0, 24),
        Parent = card,
    })
    if desc ~= "" then
        New("TextLabel", {
            Name = "Description",
            Text = desc,
            TextSize = 12,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            Position = UDim2.fromOffset(46, 32),
            Size = UDim2.new(1, -58, 0, descH),
            Theme = { TextColor3 = "Muted" },
            Parent = card,
        })
    end

    New("Frame", {
        Name = "BarTrack",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 3),
        Theme = { BackgroundColor3 = "Tertiary" },
        Parent = card,
    })
    local barFill = New("Frame", {
        Name = "BarFill",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 3),
        Theme = { BackgroundColor3 = kind.Color },
        Parent = card,
    })
    local closeBtn = New("TextButton", { Name = "Dismiss", Size = UDim2.fromScale(1, 1), Parent = card })

    local dismissed = false
    local handle = {}
    local function Dismiss()
        if dismissed then return end
        dismissed = true
        local t = Tween(slide, TI.Out, { Position = UDim2.new(1, 60, 0, 0) })
        t.Completed:Connect(function()
            local t2 = Tween(wrapper, TI.Fast, { Size = UDim2.new(1, 0, 0, 0) })
            t2.Completed:Connect(function() wrapper:Destroy() end)
        end)
    end
    handle.Dismiss = Dismiss
    closeBtn.MouseButton1Click:Connect(Dismiss)

    Tween(slide, TI.Slow, { Position = UDim2.new(0, 0, 0, 0) })
    Tween(barFill, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 0, 3) })
    task.delay(duration + 0.1, Dismiss)
    return handle
end

--------------------------------------------------------------------------------
-- Diálogo modal (fecha ao clicar fora, salvo Persistent = true)
--------------------------------------------------------------------------------
function Library:Dialog(opts)
    opts = opts or {}
    Library:ClosePopups()
    local dim = New("TextButton", {
        Name = "Dialog",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 1,
        Parent = Layers.Overlay,
    })
    local W = math.min(340, Viewport().X - 32)
    local desc = tostring(opts.Description or "")
    local descH = desc ~= "" and MeasureText(desc, 13, W - 40) or 0
    local H = 20 + 20 + 8 + descH + 20 + 32 + 18

    local holder = New("Frame", {
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(W, H),
        Parent = dim,
    })
    local scale = Instance.new("UIScale")
    scale.Scale = 0.92
    scale.Parent = holder
    AddShadow(holder, 26, 0.45, 8)
    local card = New("Frame", {
        Size = UDim2.fromScale(1, 1),
        Active = true,
        Corner = 8,
        Stroke = "Outline",
        Theme = { BackgroundColor3 = "Main" },
        Parent = holder,
    })
    New("TextLabel", {
        Text = opts.Title or "Aviso",
        Font = Scheme.FontBold,
        TextSize = 15,
        TextXAlignment = Enum.TextXAlignment.Left,
        Position = UDim2.fromOffset(20, 18),
        Size = UDim2.new(1, -40, 0, 20),
        Parent = card,
    })
    if desc ~= "" then
        New("TextLabel", {
            Text = desc,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            Position = UDim2.fromOffset(20, 46),
            Size = UDim2.new(1, -40, 0, descH),
            Theme = { TextColor3 = "Muted" },
            Parent = card,
        })
    end
    local btnRow = New("Frame", {
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -20, 1, -16),
        Size = UDim2.new(1, -40, 0, 32),
        Parent = card,
    })
    local bl = List(btnRow, 8, Enum.FillDirection.Horizontal)
    bl.HorizontalAlignment = Enum.HorizontalAlignment.Right

    local closed = false
    local function Close()
        if closed then return end
        closed = true
        Tween(scale, TI.Out, { Scale = 0.92 })
        local t = Tween(dim, TI.Out, { BackgroundTransparency = 1 })
        t.Completed:Connect(function() dim:Destroy() end)
    end

    local buttons = opts.Buttons or { { Text = "OK", Primary = true } }
    for i, def in ipairs(buttons) do
        local b = New("TextButton", {
            LayoutOrder = i,
            Size = UDim2.fromOffset(math.max(76, #(def.Text or "") * 8 + 28), 32),
            Text = def.Text or "OK",
            BackgroundTransparency = 0,
            Corner = 5,
            Stroke = def.Primary and "Accent" or "Outline",
            Parent = btnRow,
        })
        MakeHover(b, def.Primary and "Accent" or "Secondary", 0.06)
        b.MouseButton1Click:Connect(function()
            PlayClick()
            Safe(def.Callback)
            Close()
        end)
    end

    dim.MouseButton1Click:Connect(function()
        if not opts.Persistent then Close() end
    end)
    Tween(dim, TI.Normal, { BackgroundTransparency = 0.45 })
    Tween(scale, TI.Spring, { Scale = 1 })
    return { Close = Close }
end

--------------------------------------------------------------------------------
-- Cursor customizado (opcional, camada Cursor = 200)
--------------------------------------------------------------------------------
local CursorDot = New("Frame", {
    Name = "Cursor",
    Visible = false,
    AnchorPoint = Vector2.new(0.5, 0.5),
    Size = UDim2.fromOffset(10, 10),
    BackgroundTransparency = 0.2,
    Corner = UDim.new(1, 0),
    Stroke = { Color = "Text", Thickness = 1 },
    Theme = { BackgroundColor3 = "Accent" },
    Parent = Layers.Cursor,
})
local cursorEnabled = false
local origMouseIcon = UserInputService.MouseIconEnabled
local cursorConn

local function UpdateCursor()
    local anyVisible = false
    for _, w in ipairs(Library.Windows) do
        if w.Visible then anyVisible = true end
    end
    local active = cursorEnabled and anyVisible and not UserInputService.TouchEnabled
    CursorDot.Visible = active
    if active then
        UserInputService.MouseIconEnabled = false
        if not cursorConn then
            cursorConn = RunService.RenderStepped:Connect(function()
                local p = UserInputService:GetMouseLocation()
                CursorDot.Position = UDim2.fromOffset(p.X, p.Y)
            end)
        end
    else
        UserInputService.MouseIconEnabled = origMouseIcon
        if cursorConn then
            cursorConn:Disconnect()
            cursorConn = nil
        end
    end
end

function Library:SetCustomCursor(enabled)
    cursorEnabled = enabled and true or false
    UpdateCursor()
end

--------------------------------------------------------------------------------
-- Janela
--------------------------------------------------------------------------------
-- Tooltips: (1) ancorado ao lado de um alvo (usado pela sidebar, via
-- ShowTooltip/HideTooltip) e (2) seguindo o mouse (Library:AddTooltip).
local TooltipFrame = New("Frame", {
    Name = "Tooltip",
    Visible = false,
    BackgroundTransparency = 1,
    Size = UDim2.fromOffset(100, 26),
    Parent = Layers.Cursor,
})
AddShadow(TooltipFrame, 12, 0.5, 3)
local TooltipBox = New("Frame", {
    Name = "Box",
    Size = UDim2.fromScale(1, 1),
    Corner = 5,
    Stroke = "Outline",
    Theme = { BackgroundColor3 = "Background" },
    Parent = TooltipFrame,
})
local TooltipLabel = New("TextLabel", {
    Position = UDim2.fromOffset(8, 0),
    Size = UDim2.new(1, -16, 1, 0),
    TextSize = 12,
    TextWrapped = true,
    TextXAlignment = Enum.TextXAlignment.Left,
    Theme = { TextColor3 = "Muted" },
    Parent = TooltipBox,
})

local tipPollShown = false

local function SizeTooltip(text)
    text = tostring(text)
    TooltipLabel.Text = text
    local ok, v = pcall(function()
        return TextService:GetTextSize(text, 12, Scheme.Font, Vector2.new(224, 1000))
    end)
    local tw, th = 100, 14
    if ok and v then tw, th = v.X, v.Y end
    TooltipFrame.Size = UDim2.fromOffset(math.ceil(tw) + 18, math.ceil(th) + 12)
end

local function ShowTooltip(target, text)
    tipPollShown = false
    SizeTooltip(text)
    local ap, as = target.AbsolutePosition, target.AbsoluteSize
    TooltipFrame.AnchorPoint = Vector2.new(0, 0.5)
    TooltipFrame.Position = UDim2.fromOffset(ap.X + as.X + 8, ap.Y + as.Y / 2)
    TooltipFrame.Visible = true
end

local function HideTooltip()
    TooltipFrame.Visible = false
    tipPollShown = false
end

local TipTargets = setmetatable({}, { __mode = "k" })
local tipCurrent, tipHover = nil, 0

local function Hoverable(inst, m)
    if not PointInside(inst, m) then return false end
    local p = inst
    while p and p ~= Gui do
        if p:IsA("GuiObject") then
            if not p.Visible then return false end
            if p ~= inst and (p.ClipsDescendants or p:IsA("ScrollingFrame") or p:IsA("CanvasGroup"))
                and not PointInside(p, m) then
                return false
            end
        end
        p = p.Parent
    end
    return p == Gui
end

local function PlaceTooltip(m)
    local vp = Viewport()
    local w, h = TooltipFrame.Size.X.Offset, TooltipFrame.Size.Y.Offset
    local x = math.max(6, math.min(m.X + 14, vp.X - w - 6))
    local y = m.Y + 20
    if y + h > vp.Y - 6 then y = m.Y - h - 10 end
    TooltipFrame.Position = UDim2.fromOffset(x, math.max(6, y))
end

-- Library:AddTooltip(instância, texto) -> { SetText, Destroy }
function Library:AddTooltip(inst, text)
    local entry = { Text = text }
    TipTargets[inst] = entry
    local handle = {}
    function handle:SetText(t) entry.Text = t end
    function handle:Destroy() TipTargets[inst] = nil end
    return handle
end

-- Detecção por posição do mouse (não depende de MouseEnter/Leave, que falha
-- quando um filho "Active" cobre o alvo). Uma única conexão para todos.
Global(RunService.RenderStepped, function(dt)
    if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then return end
    if next(TipTargets) == nil and not tipPollShown then return end
    local m = UserInputService:GetMouseLocation()

    local blocked = Layers.Overlay:FindFirstChild("Dialog") ~= nil
    if not blocked then
        for pop in pairs(Library.OpenPopups) do
            if PointInside(pop.Holder, m) then blocked = true end
        end
    end

    local found, foundArea
    if not blocked then
        for inst, entry in pairs(TipTargets) do
            if entry.Text and entry.Text ~= "" and Hoverable(inst, m) then
                local sz = inst.AbsoluteSize
                local area = sz.X * sz.Y
                if not foundArea or area < foundArea then -- o alvo mais interno vence
                    found, foundArea = entry, area
                end
            end
        end
    end

    if found ~= tipCurrent then
        tipCurrent, tipHover = found, 0
        if tipPollShown then HideTooltip() end
    end
    if found then
        tipHover = tipHover + dt
        if tipHover >= 0.35 then
            if not tipPollShown then
                tipPollShown = true
                SizeTooltip(found.Text)
                TooltipFrame.AnchorPoint = Vector2.new(0, 0)
                TooltipFrame.Visible = true
            elseif TooltipLabel.Text ~= tostring(found.Text) then
                SizeTooltip(found.Text)
            end
            PlaceTooltip(m)
        end
    end
end)

local Window = {}
Window.__index = Window

function Window:SetVisible(v)
    v = v and true or false
    if self.Visible == v then return end
    self.Visible = v
    Library:ClosePopups()
    HideTooltip()
    for _, f in ipairs(self._floats) do
        f.Shell.Visible = v and f.Gb._visible
    end
    self._token = (self._token or 0) + 1
    local token = self._token
    if v then
        self.Holder.Visible = true
        Tween(self.Scale, TI.Slow, { Scale = 1 })
        Tween(self.Main, TI.Normal, { GroupTransparency = 0 })
        Tween(self.Shadow, TI.Normal, { ImageTransparency = 0.45 })
        Tween(self.BorderStroke, TI.Normal, { Transparency = 0 })
    else
        Tween(self.Scale, TI.Out, { Scale = 0.94 })
        Tween(self.Main, TI.Out, { GroupTransparency = 1 })
        Tween(self.Shadow, TI.Out, { ImageTransparency = 1 })
        Tween(self.BorderStroke, TI.Out, { Transparency = 1 })
        task.delay(0.22, function()
            if self._token == token and not self.Visible and self.Holder.Parent then
                self.Holder.Visible = false
            end
        end)
    end
    UpdateCursor()
end

function Window:Toggle() self:SetVisible(not self.Visible) end

function Window:Clamp()
    local vp = Viewport()
    local size = Vector2.new(
        math.clamp(self.Size.X, math.min(self.MinSize.X, vp.X - 12), math.max(vp.X - 12, 100)),
        math.clamp(self.Size.Y, math.min(self.MinSize.Y, vp.Y - 12), math.max(vp.Y - 12, 100))
    )
    self.Size = size
    self.Holder.Size = UDim2.fromOffset(size.X, size.Y)
    local pos = self.Holder.Position
    local hx, hy = size.X / 2, size.Y / 2
    local x = math.clamp(pos.X.Offset, 60 - hx, vp.X - 60 + hx)
    local y = math.clamp(pos.Y.Offset, hy, math.max(hy, vp.Y - 40 + hy))
    self.Holder.Position = UDim2.fromOffset(x, y)
end

function Window:SelectTab(tab)
    if self.ActiveTab == tab then return end
    Library:ClosePopups()
    local prev = self.ActiveTab
    if prev then
        prev.Active = false
        prev.Page.Visible = false
        prev:_Visual()
    end
    self.ActiveTab = tab
    tab.Active = true
    tab.Page.Position = UDim2.fromOffset(0, 60)
    tab.Page.Visible = true
    Tween(tab.Page, TI.Slow, { Position = UDim2.fromOffset(0, 50) })
    tab:_Visual()
end

function Window:AddTab(name, icon)
    local window = self
    local tab = setmetatable({ Name = name, Active = false, Window = self, _search = { tostring(name):lower() } }, Tab)

    local btn = New("TextButton", {
        Name = "Tab_" .. tostring(name),
        LayoutOrder = #self.Tabs + 1,
        Size = UDim2.new(1, 0, 0, 44),
        Text = "",
        BackgroundTransparency = 1,
        Corner = 6,
        Theme = { BackgroundColor3 = "Tertiary" },
        Parent = self._tabList,
    })
    local bar = New("Frame", {
        Name = "Bar",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(3, 0),
        Corner = UDim.new(1, 0),
        Theme = { BackgroundColor3 = "Accent" },
        Parent = btn,
    })

    local function iconColor() return tab.Active and Scheme.Text or Scheme.Muted end
    local ic = icon and MakeIcon(btn, icon, 24, iconColor, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
    }) or nil
    local glyph
    if not ic then
        -- Sem ícone válido: mostra a inicial do nome para a aba não ficar invisível
        glyph = New("TextLabel", {
            Name = "Glyph",
            Text = string.upper(string.sub(tostring(name), 1, 1)),
            Font = Scheme.FontBold,
            TextSize = 16,
            Size = UDim2.fromScale(1, 1),
            Theme = { TextColor3 = iconColor },
            Parent = btn,
        })
    end
    tab.Button, tab.Bar, tab.Icon, tab.Glyph = btn, bar, ic, glyph

    local hovered = false
    function tab:_Visual()
        local active = self.Active
        Tween(btn, TI.Normal, { BackgroundTransparency = active and 0.8 or (hovered and 0.9 or 1) })
        Tween(bar, active and TI.Spring or TI.Fast, { Size = UDim2.fromOffset(3, active and 18 or 0) })
        local color = active and Color3.new(1, 1, 1) or Color3.fromRGB(150, 150, 160)
        TintIcon(ic, color)
        if glyph then Tween(glyph, TI.Normal, { TextColor3 = color }) end
    end
    btn.MouseEnter:Connect(function()
        hovered = true
        if not tab.Active then Tween(btn, TI.Fast, { BackgroundTransparency = 0.9 }) end
        ShowTooltip(btn, name)
    end)
    btn.MouseLeave:Connect(function()
        hovered = false
        if not tab.Active then Tween(btn, TI.Fast, { BackgroundTransparency = 1 }) end
        HideTooltip()
    end)
    btn.MouseButton1Click:Connect(function()
        PlayClick()
        window:SelectTab(tab)
    end)

    -- Página (ScrollingFrame com duas colunas)
    local page = New("ScrollingFrame", {
        Name = "Page_" .. tostring(name),
        Visible = false,
        Position = UDim2.fromOffset(0, 50),
        Size = UDim2.new(1, 0, 1, -50),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ElasticBehavior = Enum.ElasticBehavior.Never,
        Theme = { ScrollBarImageColor3 = "Accent" },
        Parent = self._content,
    })
    -- Margens explícitas (12px laterais/topo, 16px base) em vez de UIPadding
    local pageLayout = List(page, 0)
    pageLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    New("Frame", {
        Name = "TopSpacer",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 12),
        LayoutOrder = 0,
        Parent = page,
    })
    local columns = New("Frame", {
        Name = "Columns",
        BackgroundTransparency = 1,
        LayoutOrder = 1,
        Size = UDim2.new(1, -24, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Parent = page,
    })
    New("Frame", {
        Name = "BottomSpacer",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 16),
        LayoutOrder = 2,
        Parent = page,
    })
    local colLayout = List(columns, 12, Enum.FillDirection.Horizontal)
    colLayout.VerticalAlignment = Enum.VerticalAlignment.Top

    local function MakeColumn(order)
        local col = New("Frame", {
            Name = "Column",
            BackgroundTransparency = 1,
            LayoutOrder = order,
            Size = UDim2.new(0.5, -6, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Parent = columns,
        })
        List(col, 12)
        return col
    end
    tab.Left, tab.Right = MakeColumn(1), MakeColumn(2)
    tab.Page = page

    -- Layout responsivo: colunas vazias são escondidas, a outra ocupa 100%;
    -- com as duas preenchidas dividem 50/50; em página estreita empilham.
    local function CountVisible(col)
        local n = 0
        for _, c in ipairs(col:GetChildren()) do
            if c:IsA("GuiObject") and c.Visible then n = n + 1 end
        end
        return n
    end
    function tab:UpdateColumnSizes()
        local l, r = CountVisible(self.Left), CountVisible(self.Right)
        local narrow = Unscale(page.AbsoluteSize.X) < 440
        colLayout.FillDirection = narrow and Enum.FillDirection.Vertical or Enum.FillDirection.Horizontal
        self.Left.Visible = l > 0 or r == 0
        self.Right.Visible = r > 0
        local sz
        if narrow or l == 0 or r == 0 then
            sz = UDim2.new(1, 0, 0, 0)
        else
            sz = UDim2.new(0.5, -6, 0, 0)
        end
        self.Left.Size = sz
        self.Right.Size = sz
    end
    page:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() tab:UpdateColumnSizes() end)
    task.defer(function() tab:UpdateColumnSizes() end)

    table.insert(self.Tabs, tab)
    if #self.Tabs == 1 then self:SelectTab(tab) end
    return tab
end

function Window:SetTitle(t) self.TitleText = t end

function Window:Destroy()
    for i, w in ipairs(Library.Windows) do
        if w == self then
            table.remove(Library.Windows, i)
            break
        end
    end
    if self._statsConn then self._statsConn:Disconnect() end
    for _, f in ipairs(self._floats) do f.Shell:Destroy() end
    self._floats = {}
    if self._mobileButton then self._mobileButton:Destroy() end
    self.Holder:Destroy()
    UpdateCursor()
end

function Library:CreateWindow(opts)
    opts = opts or {}
    local vp = Viewport()
    local small = vp.X < 700
    local sidebarW = opts.SidebarWidth or 56

    local size = opts.Size or Vector2.new(640, 440)
    if typeof(size) == "UDim2" then size = Vector2.new(size.X.Offset, size.Y.Offset) end
    size = Vector2.new(math.min(size.X, vp.X - 24), math.min(size.Y, vp.Y - 24))

    local window = setmetatable({
        TitleText = opts.Title or "BondHub",
        _floats = {},
        Tabs = {},
        Visible = false,
        Size = size,
        MinSize = Vector2.new(math.min(460, vp.X - 24), math.min(320, vp.Y - 24)),
    }, Window)

    if opts.ToggleKey then Library.ToggleKey = opts.ToggleKey end

    local holder = New("Frame", {
        Name = "Window",
        Visible = false,
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(vp.X / 2, vp.Y / 2),
        Size = UDim2.fromOffset(size.X, size.Y),
        Parent = Layers.Window,
    })
    local scale = Instance.new("UIScale")
    scale.Scale = 0.94
    scale.Parent = holder
    Library._scale = scale

    local shadow = AddShadow(holder, 30, 0.45, 8)
    shadow.ImageTransparency = 1

    local main = New("CanvasGroup", {
        Name = "Main",
        Size = UDim2.fromScale(1, 1),
        GroupTransparency = 1,
        Corner = 8,
        Theme = { BackgroundColor3 = "Background" },
        Parent = holder,
    })
    local border, borderStroke = New("Frame", {
        Name = "Border",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Corner = 8,
        Stroke = "Outline",
        Parent = holder,
    })
    borderStroke.Transparency = 1

    window.Holder, window.Scale, window.Shadow, window.Main = holder, scale, shadow, main
    window.BorderStroke = borderStroke

    -- Sidebar de ícones (altura total da janela)
    local sidebar = New("Frame", {
        Name = "Sidebar",
        Size = UDim2.new(0, sidebarW, 1, 0),
        Theme = { BackgroundColor3 = "Main" },
        Parent = main,
    })
    New("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 1, 1, 0),
        Theme = { BackgroundColor3 = "Outline" },
        Parent = sidebar,
    })
    local sidebarDrag = New("TextButton", {
        Name = "DragArea",
        Size = UDim2.new(1, 0, 0, 50),
        Parent = sidebar,
    })
    local logo = New("Frame", {
        Name = "Logo",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, 25),
        Size = UDim2.fromOffset(28, 28),
        Corner = 8,
        Theme = { BackgroundColor3 = "Accent" },
        Parent = sidebar,
    })
    -- Letra de reserva: só aparece enquanto nenhuma imagem de logo estiver definida
    local logoFallback = New("TextLabel", {
        Name = "LogoFallback",
        Text = "B",
        Font = Scheme.FontBold,
        TextSize = 15,
        Size = UDim2.fromScale(1, 1),
        TextColor3 = Color3.new(1, 1, 1),
        Parent = logo,
    })
    local logoImage = New("ImageLabel", {
        Name = "LogoImage",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, -6, 1, -6),
        ScaleType = Enum.ScaleType.Fit,
        Image = "",
        Parent = logo,
    })

    local tabList = New("ScrollingFrame", {
        Name = "Tabs",
        Position = UDim2.fromOffset(0, 56),
        Size = UDim2.new(1, 0, 1, -56),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 0,
        ElasticBehavior = Enum.ElasticBehavior.Never,
        Parent = sidebar,
    })
    Pad(tabList, 6, 2, 6, 8)
    List(tabList, 4)
    window._tabList = tabList

    -- Área de conteúdo (páginas começam em y = 50, abaixo da topbar)
    local content = New("Frame", {
        Name = "Content",
        Position = UDim2.fromOffset(sidebarW, 0),
        Size = UDim2.new(1, -sidebarW, 1, 0),
        ClipsDescendants = true,
        Theme = { BackgroundColor3 = "Background" },
        Parent = main,
    })
    window._content = content

    -- Topbar: pesquisa centralizada, cards de FPS/PING e botão de fechar
    local titleBar = New("Frame", {
        Name = "TitleBar",
        Position = UDim2.fromOffset(sidebarW, 0),
        Size = UDim2.new(1, -sidebarW, 0, 50),
        Theme = { BackgroundColor3 = "Main" },
        Parent = main,
    })
    New("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 1),
        Theme = { BackgroundColor3 = "Outline" },
        Parent = titleBar,
    })

    local searchBox = New("Frame", {
        Name = "Search",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(0.3, 0, 0, 30),
        Corner = 8,
        Stroke = "Outline",
        Theme = { BackgroundColor3 = "Secondary" },
        Parent = titleBar,
    })
    local searchLimit = Instance.new("UISizeConstraint")
    searchLimit.MinSize = Vector2.new(130, 30)
    searchLimit.MaxSize = Vector2.new(320, 30)
    searchLimit.Parent = searchBox
    MakeIcon(searchBox, "search", 14, "Muted", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 10, 0.5, 0),
    })
    local searchInput = New("TextBox", {
        Name = "Input",
        Position = UDim2.fromOffset(32, 0),
        Size = UDim2.new(1, -38, 1, 0),
        Text = "",
        PlaceholderText = "Pesquisar...",
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClipsDescendants = true,
        Theme = { PlaceholderColor3 = "Muted" },
        Parent = searchBox,
    })
    local searchStroke = searchBox:FindFirstChildOfClass("UIStroke")
    searchInput.Focused:Connect(function() Tween(searchStroke, TI.Fast, { Color = Scheme.Accent }) end)
    searchInput.FocusLost:Connect(function() Tween(searchStroke, TI.Normal, { Color = Scheme.Outline }) end)

    searchInput:GetPropertyChangedSignal("Text"):Connect(function()
        local q = searchInput.Text:lower()
        for _, tab in ipairs(window.Tabs) do
            local match = q == ""
            if not match then
                for _, str in ipairs(tab._search) do
                    if str:find(q, 1, true) then
                        match = true
                        break
                    end
                end
            end
            tab.Button.Visible = match
        end
    end)

    -- Cards de estatísticas
    local statsHolder = New("Frame", {
        Name = "Stats",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -44, 0.5, 0),
        Size = UDim2.fromOffset(130, 34),
        Parent = titleBar,
    })
    List(statsHolder, 6, Enum.FillDirection.Horizontal)

    local function StatCard(caption, order)
        local card = New("Frame", {
            Name = "Card_" .. caption,
            LayoutOrder = order,
            Size = UDim2.fromOffset(62, 34),
            Corner = 6,
            Stroke = "Outline",
            Theme = { BackgroundColor3 = "Secondary" },
            Parent = statsHolder,
        })
        local value = New("TextLabel", {
            Name = "Value",
            Text = "--",
            Font = Scheme.FontBold,
            TextSize = 13,
            Position = UDim2.fromOffset(0, 3),
            Size = UDim2.new(1, 0, 0, 16),
            Parent = card,
        })
        New("TextLabel", {
            Name = "Caption",
            Text = caption,
            TextSize = 10,
            Position = UDim2.fromOffset(0, 19),
            Size = UDim2.new(1, 0, 0, 11),
            Theme = { TextColor3 = "Muted" },
            Parent = card,
        })
        return value
    end
    local fpsValue = StatCard("FPS", 1)
    local pingValue = StatCard("PING", 2)

    -- Em janelas estreitas os cards somem para não colidir com a pesquisa
    local function UpdateTopbar()
        statsHolder.Visible = Unscale(titleBar.AbsoluteSize.X) >= 540
    end
    titleBar:GetPropertyChangedSignal("AbsoluteSize"):Connect(UpdateTopbar)
    task.defer(UpdateTopbar)

    -- Atualiza FPS/PING a cada 0.5s (somente com a janela visível)
    do
        local acc, frames = 0, 0
        window._statsConn = Global(RunService.RenderStepped, function(dt)
            if not window.Visible then return end
            acc = acc + dt
            frames = frames + 1
            if acc < 0.5 then return end
            local okF, fps = pcall(function() return workspace:GetRealPhysicsFPS() end)
            if not (okF and type(fps) == "number") then fps = frames / acc end
            fpsValue.Text = tostring(math.floor(fps + 0.5))
            local okP, ping = pcall(function()
                return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
            end)
            pingValue.Text = (okP and type(ping) == "number") and (math.floor(ping + 0.5) .. "ms") or "--"
            acc, frames = 0, 0
        end)
    end

    local closeBtn = New("TextButton", {
        Name = "Close",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.fromOffset(28, 28),
        BackgroundTransparency = 1,
        Corner = 6,
        Theme = { BackgroundColor3 = "Error" },
        Parent = titleBar,
    })
    local closeIcon = MakeIcon(closeBtn, "x", 12, "Muted", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
    })
    closeBtn.MouseEnter:Connect(function()
        Tween(closeBtn, TI.Fast, { BackgroundTransparency = 0.15 })
        TintIcon(closeIcon, Color3.new(1, 1, 1))
    end)
    closeBtn.MouseLeave:Connect(function()
        Tween(closeBtn, TI.Fast, { BackgroundTransparency = 1 })
        TintIcon(closeIcon, Scheme.Muted)
    end)
    closeBtn.MouseButton1Click:Connect(function()
        PlayClick()
        window:SetVisible(false)
    end)

    -- Alça de redimensionamento (canto inferior direito)
    local grip = New("TextButton", {
        Name = "Grip",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.fromScale(1, 1),
        Size = UDim2.fromOffset(20, 20),
        ZIndex = 5,
        Parent = main,
    })
    local g1 = Bar(grip, 0.62, 0.62, 12, -45, 2, "Muted")
    local g2 = Bar(grip, 0.8, 0.8, 6, -45, 2, "Muted")
    g1.ZIndex, g2.ZIndex = 6, 6

    do
        local startSize, startPos
        BindDrag(grip, function()
            startSize = window.Size
            startPos = holder.Position
        end, function(input, startInput)
            local d = input.Position - startInput
            local vpNow = Viewport()
            local topLeft = Vector2.new(startPos.X.Offset - startSize.X / 2, startPos.Y.Offset - startSize.Y / 2)
            local maxW = math.max(window.MinSize.X, vpNow.X - topLeft.X - 6)
            local maxH = math.max(window.MinSize.Y, vpNow.Y - topLeft.Y - 6)
            local newSize = Vector2.new(
                math.clamp(startSize.X + d.X, window.MinSize.X, maxW),
                math.clamp(startSize.Y + d.Y, window.MinSize.Y, maxH)
            )
            window.Size = newSize
            holder.Size = UDim2.fromOffset(newSize.X, newSize.Y)
            holder.Position = UDim2.fromOffset(topLeft.X + newSize.X / 2, topLeft.Y + newSize.Y / 2)
        end, nil, true)
    end

    -- Arrastar pela topbar e pela área do logo
    for _, handle in ipairs({ titleBar, sidebarDrag }) do
        local startPos
        BindDrag(handle, function()
            startPos = holder.Position
        end, function(input, startInput)
            local d = input.Position - startInput
            local vpNow = Viewport()
            local hx, hy = window.Size.X / 2, window.Size.Y / 2
            local x = math.clamp(startPos.X.Offset + d.X, 60 - hx, vpNow.X - 60 + hx)
            local y = math.clamp(startPos.Y.Offset + d.Y, hy, math.max(hy, vpNow.Y - 40 + hy))
            holder.Position = UDim2.fromOffset(x, y)
        end)
    end

    -- Botão flutuante para dispositivos de toque (sem teclado)
    if opts.MobileButton ~= false and UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
        local fb = New("TextButton", {
            Name = "MobileToggle",
            Position = UDim2.fromOffset(14, 70),
            Size = UDim2.fromOffset(42, 42),
            Text = "B",
            Font = Scheme.FontBold,
            TextSize = 18,
            BackgroundTransparency = 0,
            Corner = UDim.new(1, 0),
            Stroke = "Outline",
            Theme = { BackgroundColor3 = "Accent" },
            Parent = Layers.Float,
        })
        AddShadow(fb, 10, 0.55, 3).Parent = fb
        local moved = 0
        local startPos
        BindDrag(fb, function()
            moved = 0
            startPos = fb.Position
        end, function(input, startInput)
            local d = input.Position - startInput
            moved = math.max(moved, d.Magnitude)
            if moved > 6 then
                local vpNow = Viewport()
                fb.Position = UDim2.fromOffset(
                    math.clamp(startPos.X.Offset + d.X, 0, vpNow.X - 42),
                    math.clamp(startPos.Y.Offset + d.Y, 0, vpNow.Y - 42)
                )
            end
        end, function()
            if moved <= 6 then
                PlayClick()
                window:Toggle()
            end
        end)
        window._mobileButton = fb
    end

    -- Troca a imagem do logo: número, "rbxassetid://ID" ou nil/"" para voltar à letra
    function window:SetLogo(ImageId)
        local img = ""
        if tonumber(ImageId) then
            img = "rbxassetid://" .. tostring(tonumber(ImageId))
        elseif type(ImageId) == "string" then
            img = ImageId
        end
        logoImage.Image = img
        logoFallback.Visible = (img == "")
    end
    if opts.Logo then window:SetLogo(opts.Logo) end

    table.insert(Library.Windows, window)
    window:SetVisible(true)
    return window
end

--------------------------------------------------------------------------------
-- Tema
--------------------------------------------------------------------------------
function Library:Refresh()
    for inst, map in pairs(Library.Registry) do
        if inst and inst:IsDescendantOf(Gui) then
            for prop, v in pairs(map) do
                local val = Resolve(v)
                if val ~= nil then pcall(function() inst[prop] = val end) end
            end
        else
            Library.Registry[inst] = nil
        end
    end
end

function Library:SetTheme(tbl)
    for k, v in pairs(tbl) do Scheme[k] = v end
    Library:Refresh()
end

function Library:SetAccent(color)
    Library:SetTheme({ Accent = color })
end

function Library:SetToggleKey(key) Library.ToggleKey = key end

function Library:ToggleAll()
    for _, w in ipairs(Library.Windows) do w:Toggle() end
end

--------------------------------------------------------------------------------
-- Entrada global (uma única conexão de cada tipo)
--------------------------------------------------------------------------------
Global(UserInputService.InputBegan, function(input, gameProcessed)
    local t = input.UserInputType

    -- Clique fora: fecha popups e cancela captura de tecla
    if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
        local pos = PointerPos(input)
        for _, kp in ipairs(Library.KeyPickers) do
            if kp.Picking and not PointInside(kp.Button, pos) then kp:_StopPicking() end
        end
        local list = {}
        for p in pairs(Library.OpenPopups) do list[#list + 1] = p end
        for _, p in ipairs(list) do
            if not PointInside(p.Holder, pos) and not (p.Anchor and PointInside(p.Anchor, pos)) then
                p:Close()
            end
        end
        return
    end

    if t ~= Enum.UserInputType.Keyboard then return end

    -- Captura de tecla para o KeyPicker
    for _, kp in ipairs(Library.KeyPickers) do
        if kp.Picking then
            kp:_StopPicking()
            if input.KeyCode == Enum.KeyCode.Escape then
                kp:SetValue(Enum.KeyCode.Unknown)
            else
                kp:SetValue(input.KeyCode)
            end
            return
        end
    end

    if gameProcessed or UserInputService:GetFocusedTextBox() then return end

    if input.KeyCode == Library.ToggleKey then
        Library:ToggleAll()
        return
    end

    for _, kp in ipairs(Library.KeyPickers) do
        if kp.Value ~= Enum.KeyCode.Unknown and kp.Value == input.KeyCode then
            kp:_Press(true)
        end
    end
end)

Global(UserInputService.InputEnded, function(input)
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    for _, kp in ipairs(Library.KeyPickers) do
        if kp.Mode == "Hold" and kp.Value ~= Enum.KeyCode.Unknown and kp.Value == input.KeyCode then
            kp:_Press(false)
        end
    end
end)

-- Responsividade: reajusta janelas quando a viewport muda
do
    local camConn
    local function HookCamera()
        if camConn then camConn:Disconnect() end
        local cam = workspace.CurrentCamera
        if not cam then return end
        camConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            for _, w in ipairs(Library.Windows) do w:Clamp() end
        end)
        table.insert(Library.Connections, camConn)
    end
    HookCamera()
    Global(workspace:GetPropertyChangedSignal("CurrentCamera"), HookCamera)
end

--------------------------------------------------------------------------------
-- Descarregar
--------------------------------------------------------------------------------
function Library:Unload()
    if Library.Unloaded then return end
    Library.Unloaded = true
    Library:ClosePopups()
    for _, c in ipairs(Library.Connections) do
        pcall(function() c:Disconnect() end)
    end
    if cursorConn then cursorConn:Disconnect() end
    pcall(function() UserInputService.MouseIconEnabled = origMouseIcon end)
    Library.Connections = {}
    Library.Windows = {}
    Library.KeyPickers = {}
    Library.OpenPopups = {}
    if Gui then Gui:Destroy() end
    if env.BondHub == Library then env.BondHub = nil end
end

env.BondHub = Library
return Library

