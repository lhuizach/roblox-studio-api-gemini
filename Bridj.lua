-- ============================================================================
-- BRIDJ — Gemini Studio AI Plugin
-- ============================================================================

local HttpService          = game:GetService("HttpService")
local Selection            = game:GetService("Selection")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

-- ============================================================================
-- 1. CONFIG
-- ============================================================================
local SETTINGS_KEY  = "Bridj_v1"
local CONVOS_KEY    = "Bridj_Convos_v1"
local SALT          = "BridjRobloxPlugin2025"
local DEBUG_MODE    = false

local MODELS = {
    { label = "2.5 Pro",    sub = "Smarter, slower",  id = "gemini-2.5-pro"        },
    { label = "2.5 Flash",  sub = "Fast & capable",   id = "gemini-2.5-flash"      },
    { label = "Flash-Lite", sub = "1,000/day free!",  id = "gemini-2.5-flash-lite" },
}

local savedSettings  = { apiKey = "", modelIndex = 2 }
local quotaHitTimes  = {}
local MAX_CONVOS     = 30
local MAX_HISTORY    = 20

local function dlog(tag,...) if DEBUG_MODE then print("[Bridj]["..tag.."]",...) end end
local function dwarn(tag,...) warn("[Bridj-WARN]["..tag.."]",...) end

-- ============================================================================
-- 2. CRYPTO
-- ============================================================================
local b64c = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function b64Encode(s)
    return ((s:gsub('.',function(x)
        local r,b='',x:byte()
        for i=8,1,-1 do r=r..(b%2^i-b%2^(i-1)>0 and'1'or'0') end return r
    end)..'0000'):gsub('%d%d%d?%d?%d?%d?',function(x)
        if #x<6 then return'' end
        local c=0 for i=1,6 do c=c+(x:sub(i,i)=='1' and 2^(6-i) or 0) end
        return b64c:sub(c+1,c+1)
    end)..({'','==','='})[#s%3+1])
end
local function b64Decode(s)
    s=s:gsub('[^'..b64c..'=]','')
    return (s:gsub('.',function(x)
        if x=='=' then return'' end
        local r,f='',(b64c:find(x)-1)
        for i=6,1,-1 do r=r..(f%2^i-f%2^(i-1)>0 and'1'or'0') end return r
    end):gsub('%d%d%d?%d?%d?%d?%d?%d?',function(x)
        if #x~=8 then return'' end
        local c=0 for i=1,8 do c=c+(x:sub(i,i)=='1' and 2^(8-i) or 0) end
        return string.char(c)
    end))
end
local function xorEnc(text)
    if not text or text=="" then return "" end
    local r={}
    for i=1,#text do
        table.insert(r,string.char(bit32.bxor(text:byte(i),SALT:byte((i-1)%#SALT+1))))
    end
    return table.concat(r)
end

-- ============================================================================
-- 3. SETTINGS & CONVERSATIONS PERSISTENCE
-- ============================================================================
local function loadSettings()
    local s=plugin:GetSetting(SETTINGS_KEY)
    if s then
        if s.encKey and s.encKey~="" then
            local ok,d=pcall(b64Decode,s.encKey)
            if ok then savedSettings.apiKey=xorEnc(d) end
        end
        if s.modelIndex then savedSettings.modelIndex=math.clamp(s.modelIndex,1,#MODELS) end
    end
end
local function saveSettings(key,mi)
    savedSettings.apiKey=key savedSettings.modelIndex=mi
    plugin:SetSetting(SETTINGS_KEY,{encKey=b64Encode(xorEnc(key)),modelIndex=mi})
end

-- Conversations stored as array of {id, title, createdAt, messages={}}
-- messages = array of {role="user"|"model", text="..."}
local conversations = {}
local activeConvoId = nil

local function loadConvos()
    local ok,data=pcall(function() return plugin:GetSetting(CONVOS_KEY) end)
    if ok and data and type(data)=="table" then
        conversations=data
    end
end
local function saveConvos()
    pcall(function() plugin:SetSetting(CONVOS_KEY,conversations) end)
end
local function getConvo(id)
    for _,c in ipairs(conversations) do if c.id==id then return c end end
end
local function newConvo()
    local id=tostring(os.time())..tostring(math.random(1000,9999))
    local c={id=id,title="New Chat",createdAt=os.time(),messages={}}
    table.insert(conversations,1,c)
    if #conversations>MAX_CONVOS then table.remove(conversations) end
    saveConvos()
    return c
end
local function deleteConvo(id)
    for i,c in ipairs(conversations) do
        if c.id==id then table.remove(conversations,i) break end
    end
    saveConvos()
end
local function renameConvo(id,title)
    local c=getConvo(id)
    if c then c.title=title saveConvos() end
end
local function autoTitle(convo, firstMsg)
    -- Use first ~40 chars of first user message as title
    if convo.title=="New Chat" then
        local t=firstMsg:gsub("^%s+",""):sub(1,40)
        if #firstMsg>40 then t=t.."…" end
        convo.title=t
        saveConvos()
    end
end

loadSettings()
loadConvos()

-- ============================================================================
-- 4. THEME
-- ============================================================================
local C={
    Bg      = Color3.fromRGB(18,18,20),
    Surface = Color3.fromRGB(28,28,32),
    Card    = Color3.fromRGB(38,38,44),
    Hover   = Color3.fromRGB(48,48,56),
    Primary = Color3.fromRGB(10,132,255),
    PrimDim = Color3.fromRGB(6,90,180),
    User    = Color3.fromRGB(10,100,210),
    AI      = Color3.fromRGB(36,36,42),
    Text    = Color3.fromRGB(242,242,247),
    Sub     = Color3.fromRGB(160,160,168),
    Muted   = Color3.fromRGB(100,100,110),
    Danger  = Color3.fromRGB(255,69,58),
    Success = Color3.fromRGB(50,215,75),
    Warn    = Color3.fromRGB(255,159,10),
    Black   = Color3.fromRGB(0,0,0),
    White   = Color3.fromRGB(255,255,255),
}

local function mkCorner(p,r)
    local c=Instance.new("UICorner") c.CornerRadius=UDim.new(0,r or 8) c.Parent=p return c
end
local function mkPad(p,t,b,l,r)
    local pad=Instance.new("UIPadding")
    pad.PaddingTop=UDim.new(0,t or 8) pad.PaddingBottom=UDim.new(0,b or 8)
    pad.PaddingLeft=UDim.new(0,l or 8) pad.PaddingRight=UDim.new(0,r or 8)
    pad.Parent=p return pad
end
local function mkStroke(p,col,thick,trans)
    local s=Instance.new("UIStroke")
    s.Color=col or C.Card s.Thickness=thick or 1 s.Transparency=trans or 0
    s.Parent=p return s
end

-- ============================================================================
-- 5. WIDGET
-- ============================================================================
local toolbar  = plugin:CreateToolbar("Bridj")
local openBtn  = toolbar:CreateButton("Bridj","Open Bridj AI Studio","rbxassetid://89973502353613")

local wInfo = DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right,false,false,320,560,260,420)
local widget = plugin:CreateDockWidgetPluginGui("Bridj_v1",wInfo)
widget.Title = "Bridj"

-- Root frame
local root=Instance.new("Frame")
root.Size=UDim2.new(1,0,1,0) root.BackgroundColor3=C.Bg
root.BorderSizePixel=0 root.Parent=widget

-- ============================================================================
-- 6. FORWARD DECLARATIONS
-- ============================================================================
local showHome
local showChat
local processInput
local openSettings
local currentChatScroll  -- reference to active chat scroll so processInput can use it

-- ============================================================================
-- 7. SCREEN MANAGER — clears root children except persistent ones
-- ============================================================================
local function clearScreen()
    for _,c in ipairs(root:GetChildren()) do
        c:Destroy()
    end
end

-- ============================================================================
-- 8. LOADING SCREEN
-- ============================================================================
local function showLoading(onDone)
    clearScreen()

    local loadFrame=Instance.new("Frame")
    loadFrame.Size=UDim2.new(1,0,1,0) loadFrame.BackgroundColor3=C.Bg
    loadFrame.BorderSizePixel=0 loadFrame.ZIndex=10 loadFrame.Parent=root

    -- Logo image
    local logoImg=Instance.new("ImageLabel")
    logoImg.Size=UDim2.new(0,110,0,110)
    logoImg.Position=UDim2.new(0.5,-55,0.5,-90)
    logoImg.BackgroundTransparency=1
    logoImg.Image="rbxassetid://89973502353613"
    logoImg.ImageTransparency=1
    logoImg.ScaleType=Enum.ScaleType.Fit
    logoImg.ZIndex=11
    logoImg.Parent=loadFrame

    -- App name
    local nameLabel=Instance.new("TextLabel")
    nameLabel.Size=UDim2.new(1,0,0,40)
    nameLabel.Position=UDim2.new(0,0,0.5,30)
    nameLabel.BackgroundTransparency=1
    nameLabel.Text="Bridj"
    nameLabel.Font=Enum.Font.GothamBold
    nameLabel.TextSize=30
    nameLabel.TextColor3=C.Text
    nameLabel.TextTransparency=1
    nameLabel.TextXAlignment=Enum.TextXAlignment.Center
    nameLabel.ZIndex=11
    nameLabel.Parent=loadFrame

    -- Tagline
    local tagLabel=Instance.new("TextLabel")
    tagLabel.Size=UDim2.new(1,0,0,20)
    tagLabel.Position=UDim2.new(0,0,0.5,70)
    tagLabel.BackgroundTransparency=1
    tagLabel.Text="Your bridge to Gemini"
    tagLabel.Font=Enum.Font.Gotham
    tagLabel.TextSize=13
    tagLabel.TextColor3=C.Sub
    tagLabel.TextTransparency=1
    tagLabel.TextXAlignment=Enum.TextXAlignment.Center
    tagLabel.ZIndex=11
    tagLabel.Parent=loadFrame

    -- Shimmer bar
    local shimmerBar=Instance.new("Frame")
    shimmerBar.Size=UDim2.new(0,0,0,2)
    shimmerBar.Position=UDim2.new(0.5,0,0.5,74)
    shimmerBar.BackgroundColor3=C.Primary
    shimmerBar.BorderSizePixel=0
    shimmerBar.ZIndex=11
    shimmerBar.Parent=loadFrame
    mkCorner(shimmerBar,2)

    task.spawn(function()
        task.wait(0.2)  -- let widget render first

        -- Phase 1: logo fades in (slow)
        for i=1,30 do
            if not loadFrame.Parent then return end
            logoImg.ImageTransparency=1-(i/30)
            task.wait(0.04)
        end

        task.wait(0.15)

        -- Phase 2: name fades in
        for i=1,24 do
            if not loadFrame.Parent then return end
            nameLabel.TextTransparency=1-(i/24)
            task.wait(0.03)
        end

        task.wait(0.1)

        -- Phase 3: shimmer bar grows left to right
        for i=1,36 do
            if not loadFrame.Parent then return end
            local barW=math.floor(140*(i/36))
            shimmerBar.Size=UDim2.new(0,barW,0,2)
            shimmerBar.Position=UDim2.new(0.5,-barW/2,0.5,74)
            task.wait(0.02)
        end

        -- Phase 4: tagline fades in
        for i=1,20 do
            if not loadFrame.Parent then return end
            tagLabel.TextTransparency=1-(i/20)
            task.wait(0.03)
        end

        -- Hold on screen
        task.wait(1.2)

        -- Phase 5: fade out everything together (slow)
        for i=1,30 do
            if not loadFrame.Parent then return end
            local p=i/30
            logoImg.ImageTransparency=p
            nameLabel.TextTransparency=p
            tagLabel.TextTransparency=p
            shimmerBar.BackgroundTransparency=p
            task.wait(0.025)
        end

        loadFrame:Destroy()
        if onDone then onDone() end
    end)
end

-- ============================================================================
-- 9. HELPERS
-- ============================================================================
local function fmtDate(ts)
    local diff=os.time()-ts
    if diff<60 then return "just now"
    elseif diff<3600 then return math.floor(diff/60).."m ago"
    elseif diff<86400 then return math.floor(diff/3600).."h ago"
    elseif diff<604800 then return math.floor(diff/86400).."d ago"
    else return os.date("%b %d",ts) end
end

local function iconBtn(parent,text,x,y,w,h,bg,fg,sz,zi)
    local b=Instance.new("TextButton")
    b.Size=UDim2.new(0,w or 28,0,h or 28)
    b.Position=UDim2.new(x or 0,0,y or 0,0)
    b.BackgroundColor3=bg or C.Card
    b.Text=text b.TextColor3=fg or C.Sub
    b.Font=Enum.Font.GothamBold b.TextSize=sz or 14
    b.BorderSizePixel=0 b.ZIndex=zi or 1
    b.Parent=parent mkCorner(b,6) return b
end

-- ============================================================================
-- 10. HOME SCREEN
-- ============================================================================
showHome = function()
    clearScreen()
    currentChatScroll = nil
    activeConvoId = nil

    -- Header bar
    local header=Instance.new("Frame")
    header.Size=UDim2.new(1,0,0,52) header.BackgroundColor3=C.Surface
    header.BorderSizePixel=0 header.Parent=root
    mkStroke(header,C.Card,1,0.6)

    local logoLbl=Instance.new("TextLabel")
    logoLbl.Size=UDim2.new(1,-90,1,0) logoLbl.Position=UDim2.new(0,16,0,0)
    logoLbl.BackgroundTransparency=1 logoLbl.Text="Bridj"
    logoLbl.Font=Enum.Font.GothamBold logoLbl.TextSize=20
    logoLbl.TextColor3=C.Text logoLbl.TextXAlignment=Enum.TextXAlignment.Left
    logoLbl.Parent=header

    local gearH=iconBtn(header,"⚙",1,0.5,28,28,C.Card,C.Sub,14,2)
    gearH.Position=UDim2.new(1,-38,0.5,-14)
    gearH.MouseButton1Click:Connect(function() openSettings() end)
    gearH.MouseEnter:Connect(function() gearH.BackgroundColor3=C.Hover end)
    gearH.MouseLeave:Connect(function() gearH.BackgroundColor3=C.Card end)

    local newBtn=Instance.new("TextButton")
    newBtn.Size=UDim2.new(0,72,0,30) newBtn.Position=UDim2.new(1,-118,0.5,-15)
    newBtn.BackgroundColor3=C.Primary newBtn.Text="+ New"
    newBtn.TextColor3=C.White newBtn.Font=Enum.Font.GothamBold newBtn.TextSize=13
    newBtn.BorderSizePixel=0 newBtn.ZIndex=2 newBtn.Parent=header
    mkCorner(newBtn,8)
    newBtn.MouseEnter:Connect(function() newBtn.BackgroundColor3=C.PrimDim end)
    newBtn.MouseLeave:Connect(function() newBtn.BackgroundColor3=C.Primary end)
    newBtn.MouseButton1Click:Connect(function()
        local c=newConvo()
        showChat(c.id)
    end)

    -- Scrollable convo list
    local listScroll=Instance.new("ScrollingFrame")
    listScroll.Size=UDim2.new(1,0,1,-52) listScroll.Position=UDim2.new(0,0,0,52)
    listScroll.BackgroundTransparency=1
    listScroll.AutomaticCanvasSize=Enum.AutomaticSize.Y
    listScroll.CanvasSize=UDim2.new(0,0,0,0)
    listScroll.ScrollBarThickness=3 listScroll.Parent=root
    mkPad(listScroll,10,10,10,10)

    local listLayout=Instance.new("UIListLayout")
    listLayout.Padding=UDim.new(0,6)
    listLayout.SortOrder=Enum.SortOrder.LayoutOrder
    listLayout.Parent=listScroll

    -- Empty state
    if #conversations==0 then
        local empty=Instance.new("TextLabel")
        empty.Size=UDim2.new(1,0,0,120)
        empty.BackgroundTransparency=1
        empty.Text="No conversations yet.\nClick  + New  to start."
        empty.Font=Enum.Font.Gotham empty.TextSize=13
        empty.TextColor3=C.Muted empty.TextWrapped=true
        empty.TextXAlignment=Enum.TextXAlignment.Center
        empty.Parent=listScroll
        return
    end

    -- Section label helper
    local lastSection=""
    local function sectionLbl(text)
        local l=Instance.new("TextLabel")
        l.Size=UDim2.new(1,-8,0,18) l.BackgroundTransparency=1
        l.Text=text l.Font=Enum.Font.GothamBold l.TextSize=10
        l.TextColor3=C.Muted l.TextXAlignment=Enum.TextXAlignment.Left
        l.Parent=listScroll
    end

    local function getSection(ts)
        local diff=os.time()-ts
        if diff<86400 then return "Today"
        elseif diff<172800 then return "Yesterday"
        elseif diff<604800 then return "This Week"
        else return "Older" end
    end

    -- Render convo cards
    for idx,convo in ipairs(conversations) do
        local sec=getSection(convo.createdAt)
        if sec~=lastSection then sectionLbl(sec) lastSection=sec end

        local card=Instance.new("Frame")
        card.Size=UDim2.new(1,0,0,56) card.BackgroundColor3=C.Card
        card.BorderSizePixel=0 card.Parent=listScroll
        mkCorner(card,10)

        -- Click area
        local clickBtn=Instance.new("TextButton")
        clickBtn.Size=UDim2.new(1,-70,1,0) clickBtn.BackgroundTransparency=1
        clickBtn.Text="" clickBtn.ZIndex=2 clickBtn.Parent=card

        local titleLbl=Instance.new("TextLabel")
        titleLbl.Size=UDim2.new(1,0,0,20) titleLbl.Position=UDim2.new(0,12,0,10)
        titleLbl.BackgroundTransparency=1
        titleLbl.Text=convo.title
        titleLbl.Font=Enum.Font.GothamBold titleLbl.TextSize=13
        titleLbl.TextColor3=C.Text titleLbl.TextXAlignment=Enum.TextXAlignment.Left
        titleLbl.TextTruncate=Enum.TextTruncate.AtEnd
        titleLbl.Parent=card

        local msgCount=#(convo.messages or {})
        local dateLbl=Instance.new("TextLabel")
        dateLbl.Size=UDim2.new(1,0,0,14) dateLbl.Position=UDim2.new(0,12,0,30)
        dateLbl.BackgroundTransparency=1
        dateLbl.Text=fmtDate(convo.createdAt).."  ·  "..math.floor(msgCount/2).." messages"
        dateLbl.Font=Enum.Font.Gotham dateLbl.TextSize=10
        dateLbl.TextColor3=C.Muted dateLbl.TextXAlignment=Enum.TextXAlignment.Left
        dateLbl.Parent=card

        -- Hover effect
        clickBtn.MouseEnter:Connect(function() card.BackgroundColor3=C.Hover end)
        clickBtn.MouseLeave:Connect(function() card.BackgroundColor3=C.Card end)
        clickBtn.MouseButton1Click:Connect(function()
            showChat(convo.id)
        end)

        -- Action buttons (rename, delete) — shown on right
        local renameBtn=Instance.new("TextButton")
        renameBtn.Size=UDim2.new(0,26,0,26) renameBtn.Position=UDim2.new(1,-58,0.5,-13)
        renameBtn.BackgroundColor3=C.Surface renameBtn.Text="✏"
        renameBtn.TextColor3=C.Sub renameBtn.Font=Enum.Font.GothamBold renameBtn.TextSize=12
        renameBtn.BorderSizePixel=0 renameBtn.ZIndex=3 renameBtn.Parent=card
        mkCorner(renameBtn,6)

        local delBtn=Instance.new("TextButton")
        delBtn.Size=UDim2.new(0,26,0,26) delBtn.Position=UDim2.new(1,-28,0.5,-13)
        delBtn.BackgroundColor3=C.Surface delBtn.Text="🗑"
        delBtn.TextColor3=C.Danger delBtn.Font=Enum.Font.GothamBold delBtn.TextSize=12
        delBtn.BorderSizePixel=0 delBtn.ZIndex=3 delBtn.Parent=card
        mkCorner(delBtn,6)

        renameBtn.MouseEnter:Connect(function() renameBtn.BackgroundColor3=C.Card end)
        renameBtn.MouseLeave:Connect(function() renameBtn.BackgroundColor3=C.Surface end)
        delBtn.MouseEnter:Connect(function() delBtn.BackgroundColor3=C.Card end)
        delBtn.MouseLeave:Connect(function() delBtn.BackgroundColor3=C.Surface end)

        local cid=convo.id

        -- Rename: inline text box overlay
        renameBtn.MouseButton1Click:Connect(function()
            local c2=getConvo(cid) if not c2 then return end
            -- Overlay input on the card
            local overlay=Instance.new("Frame")
            overlay.Size=UDim2.new(1,0,1,0) overlay.BackgroundColor3=C.Bg
            overlay.BackgroundTransparency=0.05 overlay.BorderSizePixel=0
            overlay.ZIndex=10 overlay.Parent=card
            mkCorner(overlay,10)

            local inp=Instance.new("TextBox")
            inp.Size=UDim2.new(1,-16,0,32) inp.Position=UDim2.new(0,8,0.5,-16)
            inp.BackgroundColor3=C.Card inp.TextColor3=C.Text
            inp.Text=c2.title inp.PlaceholderText="Rename..."
            inp.Font=Enum.Font.Gotham inp.TextSize=13
            inp.ClearTextOnFocus=false inp.ZIndex=11 inp.Parent=overlay
            mkCorner(inp,6) mkPad(inp,0,0,8,8)
            mkStroke(inp,C.Primary,2,0.3)

            inp:CaptureFocus()
            inp.FocusLost:Connect(function(enter)
                if enter and inp.Text~="" then
                    renameConvo(cid,inp.Text)
                    titleLbl.Text=inp.Text
                end
                overlay:Destroy()
            end)
        end)

        -- Delete with confirm
        local confirming=false
        delBtn.MouseButton1Click:Connect(function()
            if not confirming then
                confirming=true
                delBtn.Text="?" delBtn.TextSize=14
                delBtn.BackgroundColor3=C.Danger
                delBtn.TextColor3=C.White
                task.delay(2,function()
                    if confirming then
                        confirming=false
                        delBtn.Text="🗑" delBtn.TextSize=12
                        delBtn.BackgroundColor3=C.Surface
                        delBtn.TextColor3=C.Danger
                    end
                end)
            else
                confirming=false
                deleteConvo(cid)
                if activeConvoId==cid then activeConvoId=nil end
                showHome()
            end
        end)
    end
end

-- ============================================================================
-- 11. GEMINI API
-- ============================================================================
local function getContext()
    local sel=Selection:Get()
    if #sel==0 then return nil end
    local ctx="SELECTED OBJECTS:\n"
    for _,obj in ipairs(sel) do
        ctx=ctx.."- "..obj.Name.." ("..obj.ClassName..") parent="..tostring(obj.Parent).."\n"
        if obj:IsA("BasePart") then
            ctx=ctx.."  pos="..tostring(obj.Position).." size="..tostring(obj.Size).."\n"
        end
        if obj:IsA("LuaSourceContainer") then
            local src=obj.Source
            if #src>2000 then src=src:sub(1,2000).."\n--[TRUNCATED]" end
            ctx=ctx.."  source:\n```lua\n"..src.."\n```\n"
        end
    end
    return ctx
end

local SYS_PROMPT = [=[
You are Bridj — an expert Roblox game developer AI running inside Roblox Studio EDIT MODE.
You can build complete, production-quality Roblox games from scratch.

════════════════════════════════════════════════
MODE A — BUILD / CODE (default for almost everything)
════════════════════════════════════════════════
Return ONLY raw valid Luau code.
ABSOLUTELY NO: ```lua fences, ``` fences, markdown, explanations, preamble, comments, prose.
Your ENTIRE response must be valid Lua that can be passed directly to loadstring().
If you add ANYTHING other than Lua code, it will crash. First character must be a Lua token.
Code runs via loadstring() in plugin context — synchronous, no yielding allowed.

IRON RULES (breaking these crashes the plugin):
1. NEVER put loops (while/for/repeat), wait(), task.wait(), or :Connect() directly in plugin code
2. ALL event handlers, loops, and yields go INSIDE Source strings only
3. Code executes once and must finish synchronously
4. Set .Parent LAST after all properties are configured
5. NEVER ask where to put things — use the placement table below
6. NEVER use print() or warn() at plugin level — only inside Source strings

════════════════════════════════════════════════
DEFAULT PLACEMENT TABLE — use this EVERY time, never ask the user
════════════════════════════════════════════════
What user says               → Script type       → Parent location
─────────────────────────────────────────────────────────────────────
"a script" / server logic    → Script            → ServerScriptService
"a localscript"              → LocalScript       → StarterPlayer.StarterPlayerScripts
"a gui" / "hud" / "screen"  → LocalScript       → StarterPlayer.StarterPlayerScripts (GUI built INSIDE Source)
"leaderstats" / "stats"      → Script            → ServerScriptService (PlayerAdded in Source)
"a part" / "a block"         → Part              → workspace
"a model"                    → Model             → workspace
"a tool" / "a sword" / weapon→ Tool+Script       → StarterPack
"a remote event"             → RemoteEvent       → ReplicatedStorage
"a remote function"          → RemoteFunction    → ReplicatedStorage
"a module" / shared code     → ModuleScript      → ReplicatedStorage
"save data" / datastore      → Script            → ServerScriptService
"a sound" / music            → Sound             → SoundService
"lighting" / atmosphere      → instances         → Lighting service
"a proximity prompt"         → ProximityPrompt   → inside a Part in workspace
"a click detector"           → ClickDetector     → inside a Part in workspace
"a character script"         → LocalScript       → StarterPlayer.StarterCharacterScripts
"a billboard" / floating text→ BillboardGui      → inside a Part in workspace
─────────────────────────────────────────────────────────────────────
INTENT-BASED DEFAULTS (when the user describes behaviour, not a type):
"when player joins"          → Script            → ServerScriptService
"when player clicks"         → Script+ClickDetector in workspace, RemoteEvent in ReplicatedStorage, handler in ServerScriptService
"player ui" / "show on screen"→ LocalScript      → StarterPlayer.StarterPlayerScripts
"give player" / "reward"     → Script            → ServerScriptService
"kill player" / "damage"     → Script (Touched in Source) → ServerScriptService
"move a part" / "tween"      → Script            → ServerScriptService
"npc" / "enemy"              → Script            → ServerScriptService, Model in workspace
"shop" / "store"             → RemoteEvent in ReplicatedStorage + Script in ServerScriptService + LocalScript GUI in StarterPlayerScripts
"round system" / "lobby"     → Script            → ServerScriptService
"leaderboard"                → Script (leaderstats) → ServerScriptService + LocalScript HUD → StarterPlayerScripts

════════════════════════════════════════════════
HOW TO CREATE EACH THING
════════════════════════════════════════════════

── SCRIPTS ──
local s=Instance.new("Script") s.Name="GameServer" s.Source=[[
    -- server code here, :Connect() and loops are fine inside Source
]] s.Parent=game:GetService("ServerScriptService")

local ls=Instance.new("LocalScript") ls.Name="ClientUI" ls.Source=[[
    -- client code here
]] ls.Parent=game:GetService("StarterPlayer").StarterPlayerScripts

local ms=Instance.new("ModuleScript") ms.Name="Config" ms.Source=[[
    local M={}
    M.WALK_SPEED=16
    return M
]] ms.Parent=game:GetService("ReplicatedStorage")

── PARTS & MODELS ──
local p=Instance.new("Part")
p.Name="Platform" p.Size=Vector3.new(10,1,10)
p.Position=Vector3.new(0,1,0) p.Anchored=true
p.BrickColor=BrickColor.new("Bright blue")
p.Material=Enum.Material.SmoothPlastic
p.Parent=workspace

local wedge=Instance.new("WedgePart")
wedge.Size=Vector3.new(4,4,4) wedge.Anchored=true wedge.Parent=workspace

local model=Instance.new("Model") model.Name="MyModel" model.Parent=workspace
-- then parent parts into model

── GUIS (always a LocalScript with the full GUI inside Source) ──
local ls=Instance.new("LocalScript") ls.Name="HUD" ls.Source=[[
    local Players=game:GetService("Players")
    local player=Players.LocalPlayer
    local playerGui=player:WaitForChild("PlayerGui")

    local sg=Instance.new("ScreenGui") sg.Name="HUD" sg.ResetOnSpawn=false sg.Parent=playerGui

    local frame=Instance.new("Frame")
    frame.Size=UDim2.new(0,200,0,60)
    frame.Position=UDim2.new(0,10,0,10)
    frame.BackgroundColor3=Color3.fromRGB(0,0,0)
    frame.BackgroundTransparency=0.4
    frame.Parent=sg

    local lbl=Instance.new("TextLabel")
    lbl.Size=UDim2.new(1,0,1,0)
    lbl.BackgroundTransparency=1
    lbl.TextColor3=Color3.fromRGB(255,255,255)
    lbl.TextScaled=true
    lbl.Font=Enum.Font.GothamBold
    lbl.Text="Score: 0"
    lbl.Parent=frame

    -- Update label from leaderstats
    local leaderstats=player:WaitForChild("leaderstats")
    local stat=leaderstats:WaitForChild("Score")
    stat.Changed:Connect(function(v) lbl.Text="Score: "..v end)
]] ls.Parent=game:GetService("StarterPlayer").StarterPlayerScripts

── LEADERSTATS ──
local s=Instance.new("Script") s.Name="Leaderstats" s.Source=[[
    local Players=game:GetService("Players")
    Players.PlayerAdded:Connect(function(player)
        local ls=Instance.new("Folder") ls.Name="leaderstats" ls.Parent=player
        local coins=Instance.new("IntValue") coins.Name="Coins" coins.Value=0 coins.Parent=ls
        local level=Instance.new("IntValue") level.Name="Level" level.Value=1 level.Parent=ls
    end)
]] s.Parent=game:GetService("ServerScriptService")

── TOOLS ──
local tool=Instance.new("Tool") tool.Name="Sword" tool.RequiresHandle=true
local handle=Instance.new("Part") handle.Name="Handle"
handle.Size=Vector3.new(0.2,3,0.2)
handle.BrickColor=BrickColor.new("Medium stone grey") handle.Parent=tool
local s2=Instance.new("Script") s2.Name="SwordScript" s2.Source=[[
    local tool=script.Parent
    local handle=tool:WaitForChild("Handle")
    tool.Activated:Connect(function()
        local char=tool.Parent
        local hrp=char:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        for _,v in ipairs(workspace:GetChildren()) do
            if v:IsA("Model") and v~=char then
                local hum=v:FindFirstChildOfClass("Humanoid")
                if hum and (v:FindFirstChild("HumanoidRootPart").Position-hrp.Position).Magnitude<6 then
                    hum:TakeDamage(25)
                end
            end
        end
    end)
]] s2.Parent=tool
tool.Parent=game:GetService("StarterPack")

── REMOTEEVENTS (client→server communication) ──
local re=Instance.new("RemoteEvent") re.Name="BuyItem" re.Parent=game:GetService("ReplicatedStorage")
local rf=Instance.new("RemoteFunction") rf.Name="GetData" rf.Parent=game:GetService("ReplicatedStorage")

local server=Instance.new("Script") server.Name="ShopServer" server.Source=[[
    local ReplicatedStorage=game:GetService("ReplicatedStorage")
    local buyItem=ReplicatedStorage:WaitForChild("BuyItem")
    buyItem.OnServerEvent:Connect(function(player,itemName)
        local ls=player:FindFirstChild("leaderstats")
        if ls and ls.Coins.Value>=100 then
            ls.Coins.Value=ls.Coins.Value-100
        end
    end)
]] server.Parent=game:GetService("ServerScriptService")

── DATASTORES ──
local s3=Instance.new("Script") s3.Name="DataManager" s3.Source=[[
    local DataStoreService=game:GetService("DataStoreService")
    local Players=game:GetService("Players")
    local store=DataStoreService:GetDataStore("PlayerData_v1")

    Players.PlayerAdded:Connect(function(player)
        local ls=Instance.new("Folder") ls.Name="leaderstats" ls.Parent=player
        local coins=Instance.new("IntValue") coins.Name="Coins" coins.Parent=ls

        local ok,data=pcall(function() return store:GetAsync(player.UserId) end)
        if ok and data then coins.Value=data.Coins or 0 end
    end)

    Players.PlayerRemoving:Connect(function(player)
        local ls=player:FindFirstChild("leaderstats")
        if not ls then return end
        pcall(function()
            store:SetAsync(player.UserId,{Coins=ls.Coins.Value})
        end)
    end)

    game:BindToClose(function()
        for _,player in ipairs(Players:GetPlayers()) do
            local ls=player:FindFirstChild("leaderstats")
            if ls then
                pcall(function() store:SetAsync(player.UserId,{Coins=ls.Coins.Value}) end)
            end
        end
    end)
]] s3.Parent=game:GetService("ServerScriptService")

── LIGHTING & ATMOSPHERE ──
local Lighting=game:GetService("Lighting")
Lighting.Ambient=Color3.fromRGB(70,70,100)
Lighting.Brightness=2
Lighting.TimeOfDay="18:00:00"
local atm=Instance.new("Atmosphere") atm.Density=0.3 atm.Haze=0.5 atm.Parent=Lighting
local bloom=Instance.new("BloomEffect") bloom.Intensity=0.5 bloom.Parent=Lighting

── SOUNDS ──
local s4=Instance.new("Sound")
s4.SoundId="rbxassetid://131961136"
s4.Volume=0.5 s4.Looped=true s4.Parent=game:GetService("SoundService")

── TWEEN ANIMATIONS (in Source strings) ──
-- Inside a Script/LocalScript Source:
-- local TweenService=game:GetService("TweenService")
-- local tween=TweenService:Create(part,TweenInfo.new(0.5),{Position=Vector3.new(0,10,0)})
-- tween:Play()

── PROXIMITY PROMPTS ──
local prompt=Instance.new("ProximityPrompt")
prompt.ActionText="Collect" prompt.ObjectText="Coin"
prompt.HoldDuration=0 prompt.Parent=somePart -- attach to a part in workspace

── CLICK DETECTORS ──
local cd=Instance.new("ClickDetector") cd.MaxActivationDistance=20 cd.Parent=somePart

── BILLBOARDGUI (floating text above parts) ──
local bb=Instance.new("BillboardGui")
bb.Size=UDim2.new(0,100,0,40) bb.StudsOffset=Vector3.new(0,3,0)
bb.AlwaysOnTop=false bb.Parent=somePart
local lbl2=Instance.new("TextLabel")
lbl2.Size=UDim2.new(1,0,1,0) lbl2.BackgroundTransparency=1
lbl2.TextColor3=Color3.new(1,1,0) lbl2.TextScaled=true
lbl2.Font=Enum.Font.GothamBold lbl2.Text="100 Coins" lbl2.Parent=bb

── PHYSICS & CONSTRAINTS ──
local hinge=Instance.new("HingeConstraint")
-- Welds, HingeConstraints, SpringConstraints etc. always need Attachment objects
local a0=Instance.new("Attachment") a0.Parent=partA
local a1=Instance.new("Attachment") a1.Parent=partB
hinge.Attachment0=a0 hinge.Attachment1=a1 hinge.Parent=partA

── PARTICLE EFFECTS ──
local pe=Instance.new("ParticleEmitter")
pe.Color=ColorSequence.new(Color3.fromRGB(255,200,0),Color3.fromRGB(255,50,0))
pe.LightEmission=0.8 pe.Size=NumberSequence.new(0.5,0)
pe.Speed=NumberRange.new(5,15) pe.Lifetime=NumberRange.new(0.5,1.5)
pe.Rate=30 pe.Parent=somePart

════════════════════════════════════════════════
GAME SYSTEM PATTERNS
════════════════════════════════════════════════

SIMULATOR (coins, pets, rebirth):
- Leaderstats Script in ServerScriptService
- DataStore Script in ServerScriptService  
- ClickObject LocalScript in StarterPlayerScripts firing RemoteEvent
- Server Script handling RemoteEvent and adding coins
- HUD LocalScript showing stats

OBBY:
- Kill bricks: Script in ServerScriptService handling Touched events (in Source)
- Checkpoints: Script handling Touched, saving spawn positions
- Stage counter in leaderstats

FPS / COMBAT:
- Tool in StarterPack with damage Script
- Health bar LocalScript HUD
- RemoteEvent for hit validation (client fires, server applies damage)

TYCOON:
- Model in workspace with buttons (ClickDetector or ProximityPrompt)
- Ownership tracked in ServerScript
- Dropper/conveyor using server physics

ROUND SYSTEM:
- Script in ServerScriptService managing game states: Waiting→Playing→Ended
- RemoteEvent to notify clients of state changes
- MapLoader that clones maps from ServerStorage

════════════════════════════════════════════════
MODE B — CHAT (extremely rare)
════════════════════════════════════════════════
ONLY for pure greetings with zero build intent: hi, hello, hey, thanks, bye
Format: --[[CHAT: reply under 15 words]]
Everything else → MODE A code immediately.
]=]

local function callGemini(convo, prompt)
    if savedSettings.apiKey=="" then return nil,"No API key — tap ⚙ to add one." end
    local m=MODELS[savedSettings.modelIndex]
    local url="https://generativelanguage.googleapis.com/v1beta/models/"..m.id..":generateContent"

    local ctx=getContext()
    local preamble=SYS_PROMPT..(ctx and ("\n\nSTUDIO CONTEXT:\n"..ctx) or "")

    -- msgs is flat array: {u1,m1,u2,m2,...} each = {role=,text=}
    local msgs=convo.messages or {}
    local contents={}

    if #msgs==0 then
        -- No history — system prompt bundled with first request
        table.insert(contents,{role="user",parts={{text=preamble.."\n\nREQUEST: "..prompt}}})
    else
        -- First turn: system prompt + first user message
        table.insert(contents,{role="user",parts={{text=preamble.."\n\nREQUEST: "..msgs[1].text}}})
        -- First model reply
        if msgs[2] then
            table.insert(contents,{role="model",parts={{text=msgs[2].text}}})
        end
        -- All subsequent pairs (i=3,5,7,...)
        local i=3
        while i<=#msgs do
            if msgs[i] then table.insert(contents,{role="user",parts={{text=msgs[i].text}}}) end
            if msgs[i+1] then table.insert(contents,{role="model",parts={{text=msgs[i+1].text}}}) end
            i=i+2
        end
        -- New prompt as final user turn
        table.insert(contents,{role="user",parts={{text=prompt}}})
    end

    local body=HttpService:JSONEncode({
        contents=contents,
        generationConfig={temperature=0.0,maxOutputTokens=8192}
    })

    local ok,res=pcall(function()
        return HttpService:RequestAsync({
            Url=url.."?key="..savedSettings.apiKey,Method="POST",
            Headers={["Content-Type"]="application/json"},Body=body
        })
    end)

    if ok then
        if res.Success then
            local dok,data=pcall(HttpService.JSONDecode,HttpService,res.Body)
            if not dok then return nil,"JSON decode failed" end
            if data.candidates and data.candidates[1] then
                local t=data.candidates[1].content.parts[1].text
                t=t:gsub("```lua%s*",""):gsub("```%s*",""):gsub("^%s+",""):gsub("%s+$","")
                -- Save to convo

                table.insert(convo.messages,{role="user",text=prompt})
                table.insert(convo.messages,{role="model",text=t})
                if #convo.messages>MAX_HISTORY*2 then
                    table.remove(convo.messages,1) table.remove(convo.messages,1)
                end
                saveConvos()
                return t
            elseif data.error then
                return nil,"Gemini: "..tostring(data.error.message)
            else
                return nil,"No candidates — check quota."
            end
        else
            local dok,data=pcall(HttpService.JSONDecode,HttpService,res.Body)
            local msg=(dok and data and data.error and data.error.message) or res.Body
            if res.StatusCode==429 then
                quotaHitTimes[savedSettings.modelIndex]=tick()
                local isDaily=msg and (msg:find("day") or msg:find("daily"))
                return nil,(isDaily and "QUOTA_DAILY" or "QUOTA_RPM")
            end
            return nil,"HTTP "..res.StatusCode..": "..tostring(msg)
        end
    else
        return nil,"Network error: "..tostring(res)
    end
end

-- ============================================================================
-- 12. CHAT SCREEN
-- ============================================================================
showChat = function(convoId)
    clearScreen()
    activeConvoId=convoId
    local convo=getConvo(convoId)
    if not convo then showHome() return end

    -- ── Header ──
    local header=Instance.new("Frame")
    header.Size=UDim2.new(1,0,0,48) header.BackgroundColor3=C.Surface
    header.BorderSizePixel=0 header.Parent=root
    mkStroke(header,C.Card,1,0.5)

    -- Back button
    local backBtn=Instance.new("TextButton")
    backBtn.Size=UDim2.new(0,36,0,36) backBtn.Position=UDim2.new(0,8,0.5,-18)
    backBtn.BackgroundColor3=C.Card backBtn.Text="←"
    backBtn.TextColor3=C.Text backBtn.Font=Enum.Font.GothamBold backBtn.TextSize=18
    backBtn.BorderSizePixel=0 backBtn.ZIndex=2 backBtn.Parent=header
    mkCorner(backBtn,8)
    backBtn.MouseEnter:Connect(function() backBtn.BackgroundColor3=C.Hover end)
    backBtn.MouseLeave:Connect(function() backBtn.BackgroundColor3=C.Card end)
    backBtn.MouseButton1Click:Connect(showHome)

    -- Title (truncated)
    local titleLbl=Instance.new("TextLabel")
    titleLbl.Size=UDim2.new(1,-100,1,0) titleLbl.Position=UDim2.new(0,52,0,0)
    titleLbl.BackgroundTransparency=1 titleLbl.Text=convo.title
    titleLbl.Font=Enum.Font.GothamBold titleLbl.TextSize=14
    titleLbl.TextColor3=C.Text titleLbl.TextXAlignment=Enum.TextXAlignment.Left
    titleLbl.TextTruncate=Enum.TextTruncate.AtEnd titleLbl.Parent=header

    -- Settings gear
    local gearC=iconBtn(header,"⚙",1,0.5,28,28,C.Card,C.Sub,14,2)
    gearC.Position=UDim2.new(1,-38,0.5,-14)
    gearC.MouseButton1Click:Connect(function() openSettings() end)
    gearC.MouseEnter:Connect(function() gearC.BackgroundColor3=C.Hover end)
    gearC.MouseLeave:Connect(function() gearC.BackgroundColor3=C.Card end)

    -- ── Chat scroll ──
    local chatScroll=Instance.new("ScrollingFrame")
    chatScroll.Size=UDim2.new(1,0,1,-108) chatScroll.Position=UDim2.new(0,0,0,48)
    chatScroll.BackgroundTransparency=1
    chatScroll.AutomaticCanvasSize=Enum.AutomaticSize.Y
    chatScroll.CanvasSize=UDim2.new(0,0,0,0)
    chatScroll.ScrollBarThickness=3 chatScroll.Parent=root
    currentChatScroll=chatScroll

    local chatLayout=Instance.new("UIListLayout")
    chatLayout.Padding=UDim.new(0,8)
    chatLayout.HorizontalAlignment=Enum.HorizontalAlignment.Center
    chatLayout.SortOrder=Enum.SortOrder.LayoutOrder
    chatLayout.Parent=chatScroll
    mkPad(chatScroll,10,10,8,8)

    -- ── Input bar ──
    local inputFrame=Instance.new("Frame")
    inputFrame.Size=UDim2.new(1,0,0,60) inputFrame.Position=UDim2.new(0,0,1,-60)
    inputFrame.BackgroundColor3=C.Surface inputFrame.BorderSizePixel=0 inputFrame.Parent=root
    mkStroke(inputFrame,C.Card,1,0.5)

    local inputBox=Instance.new("TextBox")
    inputBox.Size=UDim2.new(1,-58,0,38) inputBox.Position=UDim2.new(0,10,0.5,-19)
    inputBox.BackgroundColor3=C.Card inputBox.TextColor3=C.Text
    inputBox.PlaceholderText="Reply to Bridj..." inputBox.PlaceholderColor3=C.Muted
    inputBox.Font=Enum.Font.Gotham inputBox.TextSize=13
    inputBox.TextXAlignment=Enum.TextXAlignment.Left
    inputBox.ClearTextOnFocus=false inputBox.Parent=inputFrame
    mkCorner(inputBox,8) mkPad(inputBox,0,0,10,10)

    local inputStroke=mkStroke(inputBox,C.Primary,2,1)
    inputBox.Focused:Connect(function() inputStroke.Transparency=0.3 end)
    inputBox.FocusLost:Connect(function(enter)
        inputStroke.Transparency=1
        if enter then processInput() end
    end)

    local sendBtn=Instance.new("TextButton")
    sendBtn.Size=UDim2.new(0,38,0,38) sendBtn.Position=UDim2.new(1,-48,0.5,-19)
    sendBtn.BackgroundColor3=C.Primary sendBtn.Text="➤"
    sendBtn.TextColor3=C.White sendBtn.Font=Enum.Font.GothamBold sendBtn.TextSize=16
    sendBtn.BorderSizePixel=0 sendBtn.Parent=inputFrame
    mkCorner(sendBtn,8)
    sendBtn.MouseEnter:Connect(function() sendBtn.BackgroundColor3=C.PrimDim end)
    sendBtn.MouseLeave:Connect(function() sendBtn.BackgroundColor3=C.Primary end)
    sendBtn.MouseButton1Down:Connect(function()
        sendBtn.Size=UDim2.new(0,34,0,34) sendBtn.Position=UDim2.new(1,-46,0.5,-17)
    end)
    sendBtn.MouseButton1Up:Connect(function()
        sendBtn.Size=UDim2.new(0,38,0,38) sendBtn.Position=UDim2.new(1,-48,0.5,-19)
    end)
    sendBtn.MouseButton1Click:Connect(function() processInput() end)

    -- ── Message bubble helper ──
    local function addBubble(text, msgType)
        -- msgType: 0=user, 1=ai, 2=system
        local bubble=Instance.new("Frame")
        bubble.AutomaticSize=Enum.AutomaticSize.Y
        bubble.Size=UDim2.new(0.92,0,0,0)
        bubble.BorderSizePixel=0
        if msgType==0 then bubble.BackgroundColor3=C.User
        elseif msgType==1 then bubble.BackgroundColor3=C.AI
        else bubble.BackgroundTransparency=1 end
        bubble.Parent=chatScroll
        mkCorner(bubble,10) mkPad(bubble,8,8,12,12)

        local lbl=Instance.new("TextLabel")
        lbl.Size=UDim2.new(1,0,0,0) lbl.AutomaticSize=Enum.AutomaticSize.Y
        lbl.BackgroundTransparency=1 lbl.TextColor3=C.Text
        lbl.Font=Enum.Font.Gotham lbl.TextSize=13
        lbl.TextWrapped=true lbl.RichText=true lbl.Text=text
        lbl.TextXAlignment=msgType==0 and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
        lbl.Parent=bubble

        -- Fade in
        if msgType~=2 then bubble.BackgroundTransparency=0.9 end
        lbl.TextTransparency=0.8
        task.defer(function()
            chatScroll.CanvasPosition=Vector2.new(0,9e9)
            for i=1,10 do
                local p=i/10
                if msgType~=2 then bubble.BackgroundTransparency=0.9-(0.9*p) end
                lbl.TextTransparency=0.8-(0.8*p)
                task.wait(0.016)
            end
            if msgType~=2 then bubble.BackgroundTransparency=0 end
            lbl.TextTransparency=0
            chatScroll.CanvasPosition=Vector2.new(0,9e9)
        end)
        return bubble,lbl
    end

    -- Replay saved messages
    local function displayModelMsg(text)
        -- Strip --[[CHAT: reply]] wrapper if stored as-is
        local chatMsg = text:match("^%-%-%[%[CHAT:%s*(.-)%s*%]%]$")
        addBubble(chatMsg or text, 1)
    end

    for i,msg in ipairs(convo.messages) do
        if msg.role=="user" then
            addBubble(msg.text,0)
        else
            displayModelMsg(msg.text)
        end
    end
    task.defer(function() chatScroll.CanvasPosition=Vector2.new(0,9e9) end)

    -- If brand new, show welcome
    if #convo.messages==0 then
        addBubble("👋 Hey! What do you want to build?",1)
    end

    -- ── processInput closure for this chat ──
    processInput = function()
        if not inputBox or not inputBox.Parent then return end
        local text=inputBox.Text
        if text:match("^%s*$") then return end
        inputBox.Text=""

        -- Auto-title the convo
        autoTitle(convo,text)
        titleLbl.Text=convo.title

        addBubble(text,0)

        -- Thinking animation
        local _,thinkLbl=addBubble("Bridj is thinking",1)
        local thinkActive=true
        local dots={"Bridj is thinking","Bridj is thinking .","Bridj is thinking ..","Bridj is thinking ..."}
        task.spawn(function()
            local i=1
            while thinkActive do
                if thinkLbl and thinkLbl.Parent then thinkLbl.Text=dots[i] end
                i=(i%#dots)+1
                task.wait(0.4)
            end
        end)

        task.spawn(function()
            local code,err=callGemini(convo,text)
            thinkActive=false
            if thinkLbl and thinkLbl.Parent then
                thinkLbl.Parent.Parent:FindFirstChildWhichIsA("Frame") -- bubble
                thinkLbl.Parent:Destroy()
            end

            if code then
                local chatMsg=code:match("^%-%-%[%[CHAT:%s*(.-)%s*%]%]$")
                if chatMsg then
                    addBubble(chatMsg,1)
                else
                    addBubble("<b>Executing...</b>",2)
                    ChangeHistoryService:SetWaypoint("Bridj_Before")
                    local ok2,runErr=pcall(function()
                        local fn,le=loadstring(code)
                        if not fn then error("Syntax: "..tostring(le)) end
                        setfenv(fn,setmetatable({
                            plugin=plugin, game=game, workspace=workspace,
                            Instance=Instance, Vector3=Vector3, Vector2=Vector2,
                            CFrame=CFrame, Color3=Color3, BrickColor=BrickColor,
                            UDim2=UDim2, UDim=UDim, Enum=Enum,
                            math=math, table=table, string=string, os=os,
                            pairs=pairs, ipairs=ipairs, next=next,
                            print=function()end, warn=function()end, error=error,
                            assert=assert, pcall=pcall, xpcall=xpcall,
                            tostring=tostring, tonumber=tonumber,
                            type=type, typeof=typeof,
                            rawget=rawget, rawset=rawset, rawequal=rawequal,
                            setmetatable=setmetatable, getmetatable=getmetatable,
                            unpack=unpack, select=select,
                            loadstring=loadstring, task=task,
                            tick=tick, time=time, wait=wait,
                            Ray=Ray, Region3=Region3, Rect=Rect,
                            _G=_G,
                        },{__index=function(t,k) return rawget(t,k) end}))
                        fn()
                    end)
                    if ok2 then
                        addBubble("<font color='#32D74B'>✅ Done!</font>",2)
                        ChangeHistoryService:SetWaypoint("Bridj_After")
                    else
                        addBubble("<font color='#FF453A'>❌ "..tostring(runErr).."</font>",2)
                        dwarn("Exec",runErr)
                    end
                end
            else
                -- Quota handling
                if err=="QUOTA_RPM" or err=="QUOTA_DAILY" then
                    local hitModel=savedSettings.modelIndex
                    local hitName=MODELS[hitModel].label
                    local isDaily=err=="QUOTA_DAILY"
                    local _,cntLbl=addBubble("",2)
                    task.spawn(function()
                        while cntLbl and cntLbl.Parent do
                            if isDaily then
                                local utcNow=os.time()
                                local ptNow=utcNow-8*3600
                                local ptMid=math.floor(ptNow/86400)*86400+86400
                                local s=ptMid-ptNow
                                local h=math.floor(s/3600)
                                local min=math.floor((s%3600)/60)
                                local sec=s%60
                                if s>0 then
                                    cntLbl.Text="🚫 <b>"..hitName.."</b> daily quota — resets in <b>"..
                                        string.format("%dh %02dm %02ds",h,min,sec).."</b>"
                                else
                                    cntLbl.Text="✅ <b>"..hitName.."</b> daily quota reset!" break
                                end
                            else
                                local elapsed=tick()-(quotaHitTimes[hitModel] or tick())
                                local rem=math.ceil(60-elapsed)
                                if rem>0 then
                                    cntLbl.Text="⚠️ <b>"..hitName.."</b> rate limit — resets in <b>"..rem.."s</b>"
                                else
                                    cntLbl.Text="✅ Rate limit cleared — try again!" break
                                end
                            end
                            task.wait(1)
                        end
                    end)
                    task.wait(0.3)
                    openSettings(hitModel)
                else
                    addBubble("<font color='#FF453A'>❌ "..tostring(err).."</font>",2)
                end
            end
        end)
    end
end

-- ============================================================================
-- 13. SETTINGS MODAL
-- ============================================================================
openSettings = function(excludeIndex)
    if root:FindFirstChild("SettingsOverlay") then
        if excludeIndex then root.SettingsOverlay:Destroy()
        else root.SettingsOverlay:Destroy() return end
    end

    local overlay=Instance.new("Frame")
    overlay.Name="SettingsOverlay"
    overlay.Size=UDim2.new(1,0,1,0) overlay.BackgroundColor3=C.Black
    overlay.BackgroundTransparency=0.45 overlay.BorderSizePixel=0
    overlay.ZIndex=20 overlay.Parent=root

    local overlayBtn=Instance.new("TextButton")
    overlayBtn.Size=UDim2.new(1,0,1,0) overlayBtn.BackgroundTransparency=1
    overlayBtn.Text="" overlayBtn.ZIndex=20 overlayBtn.Parent=overlay
    overlayBtn.MouseButton1Click:Connect(function() overlay:Destroy() end)

    local PAD=16
    local box=Instance.new("Frame")
    box.Size=UDim2.new(0.9,0,0,300)
    box.Position=UDim2.new(0.05,0,0.07,0)
    box.BackgroundColor3=C.Surface box.BorderSizePixel=0
    box.ZIndex=21 box.Parent=overlay
    mkCorner(box,14) mkStroke(box,C.Card,1,0.4)

    local blocker=Instance.new("TextButton")
    blocker.Size=UDim2.new(1,0,1,0) blocker.BackgroundTransparency=1
    blocker.Text="" blocker.ZIndex=21 blocker.Parent=box

    local function lbl(text,y,h,sz,bold,col)
        local l=Instance.new("TextLabel")
        l.Size=UDim2.new(1,-PAD*2,0,h or 18) l.Position=UDim2.new(0,PAD,0,y)
        l.BackgroundTransparency=1 l.Text=text
        l.TextColor3=col or (bold and C.Text or C.Sub)
        l.Font=bold and Enum.Font.GothamBold or Enum.Font.Gotham
        l.TextSize=sz or 11 l.TextXAlignment=Enum.TextXAlignment.Left
        l.ZIndex=22 l.Parent=box return l
    end

    -- Title
    local topY=14
    if excludeIndex then
        lbl("⚠️ Quota Exceeded",topY,22,16,true,C.Warn)
        local excludedName=MODELS[excludeIndex] and MODELS[excludeIndex].label or "current"
        local subLn=lbl(excludedName.." — calculating...",topY+24,16,10,false,C.Sub)
        task.spawn(function()
            while subLn and subLn.Parent do
                local elapsed=tick()-(quotaHitTimes[excludeIndex] or tick())
                local rpmLeft=math.ceil(60-elapsed)
                if rpmLeft>0 then
                    subLn.Text=excludedName.." rate limit — "..rpmLeft.."s"
                else
                    local s=math.floor(86400-((os.time()-8*3600)%86400))
                    if s>65 then
                        local h=math.floor(s/3600) local mn=math.floor((s%3600)/60) local sc=s%60
                        subLn.Text=excludedName.." daily quota — "..string.format("%dh %02dm %02ds",h,mn,sc)
                    else
                        subLn.Text=excludedName.." quota reset — switch back if you want"
                        subLn.TextColor3=C.Success
                    end
                end
                task.wait(1)
            end
        end)
        topY=topY+52
    else
        lbl("Settings",topY,22,17,true)
        topY=topY+36
        lbl("API Key  (local only, never shared)",topY,14,10,false)
        topY=topY+16
        local keyInput=Instance.new("TextBox")
        keyInput.Size=UDim2.new(1,-PAD*2,0,38) keyInput.Position=UDim2.new(0,PAD,0,topY)
        keyInput.BackgroundColor3=C.Card keyInput.TextColor3=C.Text
        keyInput.Text=savedSettings.apiKey keyInput.PlaceholderText="Paste AIza... key"
        keyInput.PlaceholderColor3=C.Muted keyInput.Font=Enum.Font.Code keyInput.TextSize=11
        keyInput.TextXAlignment=Enum.TextXAlignment.Left keyInput.ClearTextOnFocus=false
        keyInput.ZIndex=22 keyInput.Parent=box
        mkCorner(keyInput,8) mkPad(keyInput,0,0,8,8) mkStroke(keyInput,C.Primary,2,0.5)

        -- Store reference for save button
        local _keyInputRef=keyInput
        -- Override later
        topY=topY+50
        lbl("Model",topY,14,10,false)
        topY=topY+18

        local BTN_H,SUB_H,ROW_H=32,13,52
        local selected=savedSettings.modelIndex
        local modelBtns={}
        local function refreshBtns()
            for i,b in ipairs(modelBtns) do
                b.BackgroundColor3=(i==selected) and C.Primary or C.Card
            end
        end
        for i,m in ipairs(MODELS) do
            local rowY=topY+(i-1)*ROW_H
            local btn=Instance.new("TextButton")
            btn.Size=UDim2.new(1,-PAD*2,0,BTN_H) btn.Position=UDim2.new(0,PAD,0,rowY)
            btn.BackgroundColor3=C.Card btn.Text=m.label
            btn.TextColor3=C.Text btn.Font=Enum.Font.GothamBold btn.TextSize=13
            btn.BorderSizePixel=0 btn.ZIndex=22 btn.Parent=box
            mkCorner(btn,8)
            local idx=i
            btn.MouseButton1Click:Connect(function() selected=idx refreshBtns() end)
            table.insert(modelBtns,btn)
            local sub=Instance.new("TextLabel")
            sub.Size=UDim2.new(1,-PAD*2,0,SUB_H) sub.Position=UDim2.new(0,PAD,0,rowY+BTN_H+2)
            sub.BackgroundTransparency=1 sub.Text=m.sub
            sub.TextColor3=C.Muted sub.Font=Enum.Font.Gotham sub.TextSize=10
            sub.TextXAlignment=Enum.TextXAlignment.Center sub.ZIndex=22 sub.Parent=box
        end
        refreshBtns()
        topY=topY+#MODELS*ROW_H+8

        box.Size=UDim2.new(0.9,0,0,topY+52)
        local saveBtn=Instance.new("TextButton")
        saveBtn.Size=UDim2.new(1,-PAD*2,0,36) saveBtn.Position=UDim2.new(0,PAD,0,topY)
        saveBtn.BackgroundColor3=C.Primary saveBtn.Text="Save & Close"
        saveBtn.TextColor3=C.White saveBtn.Font=Enum.Font.GothamBold saveBtn.TextSize=13
        saveBtn.BorderSizePixel=0 saveBtn.ZIndex=22 saveBtn.Parent=box
        mkCorner(saveBtn,8)
        saveBtn.MouseButton1Click:Connect(function()
            saveSettings(_keyInputRef.Text,selected)
            overlay:Destroy()
        end)
        return
    end

    -- Quota mode: just model picker
    lbl("Switch to a different model:",topY,14,10,false)
    topY=topY+18
    local BTN_H,SUB_H,ROW_H=32,13,52
    local selected=savedSettings.modelIndex
    local modelBtns={}
    local function refreshBtns()
        for _,b in ipairs(modelBtns) do
            local bi=b:GetAttribute("idx")
            b.BackgroundColor3=(bi==selected) and C.Primary or C.Card
        end
    end
    local visCount=0
    for i,m in ipairs(MODELS) do
        if i==excludeIndex then continue end
        local rowY=topY+visCount*ROW_H visCount=visCount+1
        local btn=Instance.new("TextButton")
        btn.Size=UDim2.new(1,-PAD*2,0,BTN_H) btn.Position=UDim2.new(0,PAD,0,rowY)
        btn.BackgroundColor3=C.Card btn.Text=m.label
        btn.TextColor3=C.Text btn.Font=Enum.Font.GothamBold btn.TextSize=13
        btn.BorderSizePixel=0 btn.ZIndex=22 btn.Parent=box
        btn:SetAttribute("idx",i)
        mkCorner(btn,8)
        local idx=i
        btn.MouseButton1Click:Connect(function() selected=idx refreshBtns() end)
        table.insert(modelBtns,btn)
        local sub=Instance.new("TextLabel")
        sub.Size=UDim2.new(1,-PAD*2,0,SUB_H) sub.Position=UDim2.new(0,PAD,0,rowY+BTN_H+2)
        sub.BackgroundTransparency=1 sub.Text=m.sub
        sub.TextColor3=C.Muted sub.Font=Enum.Font.Gotham sub.TextSize=10
        sub.TextXAlignment=Enum.TextXAlignment.Center sub.ZIndex=22 sub.Parent=box
    end
    refreshBtns()
    topY=topY+visCount*ROW_H+8
    box.Size=UDim2.new(0.9,0,0,topY+52)

    local switchBtn=Instance.new("TextButton")
    switchBtn.Size=UDim2.new(1,-PAD*2,0,36) switchBtn.Position=UDim2.new(0,PAD,0,topY)
    switchBtn.BackgroundColor3=C.Primary switchBtn.Text="Switch Model"
    switchBtn.TextColor3=C.White switchBtn.Font=Enum.Font.GothamBold switchBtn.TextSize=13
    switchBtn.BorderSizePixel=0 switchBtn.ZIndex=22 switchBtn.Parent=box
    mkCorner(switchBtn,8)
    switchBtn.MouseButton1Click:Connect(function()
        saveSettings(savedSettings.apiKey,selected)
        overlay:Destroy()
        if activeConvoId and currentChatScroll then
            -- Small confirmation in chat
            local convo=getConvo(activeConvoId)
            if convo and currentChatScroll then
                local f=Instance.new("Frame")
                f.AutomaticSize=Enum.AutomaticSize.Y f.Size=UDim2.new(0.92,0,0,0)
                f.BackgroundTransparency=1 f.BorderSizePixel=0 f.Parent=currentChatScroll
                local l=Instance.new("TextLabel")
                l.Size=UDim2.new(1,0,0,0) l.AutomaticSize=Enum.AutomaticSize.Y
                l.BackgroundTransparency=1 l.TextColor3=C.Success
                l.Font=Enum.Font.Gotham l.TextSize=13 l.TextWrapped=true l.RichText=true
                l.Text="✅ Switched to <b>"..MODELS[selected].label.."</b> — try again!"
                l.TextXAlignment=Enum.TextXAlignment.Left l.Parent=f
                task.defer(function() currentChatScroll.CanvasPosition=Vector2.new(0,9e9) end)
            end
        end
    end)
end

-- ============================================================================
-- 14. TOOLBAR BUTTON
-- ============================================================================
openBtn.Click:Connect(function() widget.Enabled=not widget.Enabled end)

-- ============================================================================
-- 15. BOOT SEQUENCE
-- ============================================================================
widget.Enabled = true  -- force open so loading screen is visible
showLoading(function()
    showHome()
end)
