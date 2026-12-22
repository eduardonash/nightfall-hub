# Nightfall Hub

[Setup and settings](README.md) | [Loader](loader.luau) | [Standalone source](AnimeChampionsX.luau)

Run either the quick loader for the latest GitHub build or the complete script below.

## Quick loader

~~~~luau
loadstring(game:HttpGet("https://raw.githubusercontent.com/eduardonash/nightfall-hub/refs/heads/main/AnimeChampionsX.luau", true))()
~~~~

## Complete script

~~~~luau
-- Anime Champions X dashboard. Generated from src by build-live.ps1.
local bundled = {}
bundled.AutoExecute = function()
local AutoExecute = {}

-- This snapshot travels with a single queued launch. No file or profile writes.
function AutoExecute.snapshot(values,config,spent)
    local copy=table.clone(values)
    copy.webhookAddress=nil
    return {config=config,values=copy,summonSpent=spent or 0}
end

function AutoExecute.new(universe, queue, loader)
    local self = { available = type(queue) == "function", queued = false }
    self.enabled = self.available
    -- Wait for departure so unloading the Hub can cancel automatic travel.
    function self:depart(resume)
        if not self.available or not self.enabled or self.queued then return end
        self.queued = true
        local source = string.format([[
if not game:IsLoaded() then game.Loaded:Wait() end
if game.GameId ~= %d then return end
local env = getgenv()
if env.NightfallResumeToken or (env.NightfallRunner and not env.NightfallRunner.stopped) then return end
if env.AnimeChampionsDashboard and not env.AnimeChampionsDashboard.destroyed then return end
if env.NightfallHubStarting then return end
env.NightfallHubStarting = true
local ok, err = pcall(function()
%s
end)
env.NightfallHubStarting = nil
if not ok then warn("Nightfall Hub failed to reopen: " .. tostring(err)) end
]], universe, loader .. "\n" .. (resume or ""))
        local ok, result = pcall(queue, source)
        if not ok or result == false then
            self.queued = false
            return "Could not queue Nightfall Hub for this teleport."
        end
    end
    return self
end

return AutoExecute

end
bundled.loader = [==[loadstring(game:HttpGet("https://raw.githubusercontent.com/eduardonash/nightfall-hub/refs/heads/main/AnimeChampionsX.luau", true))()
]==]
bundled.Reconnect = function()
local Reconnect = {}
local OVERWORLD = 78266264678775

function Reconnect.validate(c)
    assert(type(c.AutoReconnect)=="boolean", "AutoReconnect must be a boolean")
    for key,limit in pairs({ReconnectDelay=120, MaxReconnectAttempts=10}) do
        local n=c[key]
        assert(type(n)=="number" and n%1==0 and n>=1 and n<=limit, key.." must be an integer from 1 to "..limit)
    end
end

function Reconnect.allowed(code)
    return code==266 or code==277
end

-- Never use generic kick text, chat, or the player's own UI as a disconnect signal.
function Reconnect.errorCode(gui,core)
    local ok,code=pcall(function() return gui:GetErrorCode().Value end)
    if ok and code and code>0 then return code end
    local overlay=core:FindFirstChild("RobloxPromptGui")
    local prompts=overlay and overlay:FindFirstChild("promptOverlay")
    local prompt=prompts and prompts:FindFirstChild("ErrorPrompt")
    if prompt and prompt.Visible and overlay.Enabled then
        local message=prompt:FindFirstChild("ErrorMessage",true)
        if message and message:IsA("TextLabel") then
            return tonumber(message.Text:match("[Ee]rror [Cc]ode:%s*(%d+)"))
        end
    end
end

-- One controller per script. Only a confirmed network disconnect starts a retry cycle.
function Reconnect.controller(config,prepare,travel)
    local self={attempts=0}
    function self:phase(name,now)
        if name=="Failed" or name=="Cancelled" then
            self.traveling=nil
            if self.attempts>0 then self.due=now+config.ReconnectDelay end
        elseif name=="Started" or name=="InProgress" then
            self.traveling=now+45
        end
    end
    function self:step(now,code)
        if self.closed or not config.AutoReconnect then
            self.due=nil
            return
        end
        if self.traveling and now<self.traveling then return end
        if not Reconnect.allowed(code) then
            self.due=nil
            return
        end
        if self.attempts>=config.MaxReconnectAttempts then self.status="Retry limit reached"; return end
        if not self.due then
            self.due=now+config.ReconnectDelay
            self.status="Disconnected ("..code..")"
            return
        end
        if now<self.due or self.busy then return end
        self.busy=true
        self.attempts+=1
        self.status="Reconnecting "..self.attempts.."/"..config.MaxReconnectAttempts
        self.due=now+config.ReconnectDelay
        local ok,ready=pcall(prepare)
        if ok and ready and not self.closed and config.AutoReconnect then
            self.traveling=now+45
            if not pcall(travel,OVERWORLD) then
                self.traveling=nil
                self.status="Rejoin failed"
            end
        else
            self.status="Resume unavailable"
        end
        self.busy=false
    end
    return self
end

function Reconnect.watch(config,player,prepare,enabled)
    Reconnect.validate(config)
    if game.GameId~=10778033190 then return end
    local gui=game:GetService("GuiService")
    local teleport=game:GetService("TeleportService")
    local self=Reconnect.controller(config,prepare,function(place)
        teleport:Teleport(place,player)
    end)
    local phase=player.OnTeleport:Connect(function(value) self:phase(value.Name,os.clock()) end)
    local failed=teleport.TeleportInitFailed:Connect(function(who)
        if who==player then self:phase("Failed",os.clock()) end
    end)
    function self:close()
        self.closed=true
        phase:Disconnect()
        failed:Disconnect()
    end
    task.spawn(function()
        while not self.closed do
            if config.AutoReconnect and (not enabled or enabled()) then
                local ok,code=pcall(function() return Reconnect.errorCode(gui,game:GetService("CoreGui")) end)
                self:step(os.clock(),ok and code or nil)
            else
                self.due=nil
            end
            task.wait(1)
        end
    end)
    return self
end
function Reconnect.notify(url,name)
    if type(url)~="string" or not (url:match("^https://discord%.com/api/webhooks/%d+/[%w_-]+$")
        or url:match("^https://discordapp%.com/api/webhooks/%d+/[%w_-]+$")) then return end
    local send=request or http_request or (syn and syn.request)
    if type(send)~="function" then return end
    task.spawn(function()
        pcall(send,{Url=url,Method="POST",Headers={["Content-Type"]="application/json"},
            Body=game:GetService("HttpService"):JSONEncode({content=name.." reconnected to Anime Champions X."})})
    end)
end
return Reconnect

end
bundled.WorldBoss = function()
local WorldBoss={}

function WorldBoss.select(v,world,bosses,cleared,repaired,repairs,ready)
    local id=v.bossRepeat and v.bossChoice or world
    local boss=bosses[id]
    if not boss then return nil,v.bossRepeat and "Choose a boss to repeat" or "Go to a world with a boss gate" end
    if not v.bossRepeat and cleared[id] then return nil,"Boss cleared. Enable Repeat Cleared Boss to run it again." end
    local repair=repairs.forBossGate(id)
    if not repair or not repaired[repair.id] then return nil,"Repair the selected boss gate first" end
    if v.bossReady and not ready(boss.level) then return nil,"All equipped champions need level "..boss.level end
    return id
end

function WorldBoss.vote(v,mode,world,blocked)
    if not v.boss or not v.bossRepeat or mode~="stage" or not world or world~=v.bossChoice then return end
    return blocked and "lobby" or "retry"
end
return WorldBoss

end
bundled.Defense = function()
local Defense = {}
local priority = {"might","frenzy","finisher","quickcast","fortitude","reinforcements"}

function Defense.card(offer, preferred)
    if not offer or offer.chosen or not offer.runId or not offer.wave or not offer.choices then return end
    if preferred and table.find(offer.choices,preferred) then return preferred end
    for _,id in ipairs(priority) do
        if table.find(offer.choices,id) then return id end
    end
    return offer.choices[1]
end

function Defense.action(v, wave, offer, available, now, outcome, occupied)
    if not v.defense then return end
    if outcome=="victory" or outcome=="defeat" then
        if v.defenseRetry then return "retry" end
        return
    end
    if offer and not offer.chosen then
        if v.defenseCards then
            local card=Defense.card(offer,v.defensePreferred)
            if card then return "card",card end
        end
        return
    end
    if not occupied and v.defenseWaves and wave and wave>0 and available and available>0 and now>=available then return "wave" end
end

-- Let the server receive a long move before ordering a newly selected pack.
-- Re-evaluate on the normal combat path so stale targets never get delayed orders.
function Defense.settle(distance, selectedAt, now, lastOrder)
    if distance > 40 and selectedAt == now then
        return math.min(now + 0.4, math.max(now + 0.15, lastOrder + 1))
    end
end

function Defense.crystal(map)
    local lanes=map and map:FindFirstChild("Lanes")
    local bridge=lanes and lanes:FindFirstChild("Bridge")
    local goal=bridge and bridge:FindFirstChild("2")
    return goal and goal.Position
end

function Defense.new()
    local r=game.ReplicatedStorage
    local peek=require(r.Packages.Fusion).peek
    local globals=require(r.Client.services.ClientUIService.UIGlobals)
    local results=require(r.Client.services.ClientMatchResultsService)
    local network=require(r.Network)
    local self={}
    function self:reset()
        self.key=nil
        self.attempts=0
        self.nextAt=0
        self.finished=nil
    end
    self:reset()
    function self:update(v,now,run,occupied)
        local wave=peek(globals.DefenseWaveNumber) or 0
        local lives=peek(globals.DefenseLives)
        local cap=peek(globals.DefenseMaxLives)
        local offer=peek(globals.DefenseOffer)
        local available=peek(globals.DefenseNextWaveAvailableAt)
        local time=workspace:GetServerTimeNow()
        local outcome=peek(results.Outcome) or (run.snapshot and run.snapshot.status)
        local ended=outcome=="victory" or outcome=="defeat"
        local action,card=Defense.action(v,wave,offer,available,time,outcome,occupied)
        local label="Wave "..wave.." | Crystal "..(lives or "?").."/"..(cap or "?")
        if ended then
            self.finished=self.finished or now
            label..=action and " | Retry" or " | Finished"
        elseif offer and not offer.chosen then
            label..=" | "..(card or "Choose a card")
        elseif available and available>0 then
            label..=occupied and " | Clearing" or " | Next wave "..math.max(0,math.ceil(available-time)).."s"
        end
        if not action then self:reset(); return label,ended end
        local key=action.."/"..wave.."/"..tostring(offer and offer.runId)
        if key~=self.key then self.key=key; self.attempts=0; self.nextAt=0 end
        if now>=self.nextAt and self.attempts<3 then
            if action=="retry" and (now-self.finished<2 or not peek(results.HasMatchResults)) then return label,ended end
            self.attempts+=1
            self.nextAt=now+3
            if action=="card" then
                network.Defense_PickCard:FireServer(offer.runId,offer.wave,card)
            elseif action=="wave" then
                network.Defense_RequestNextWave:FireServer(wave)
            else
                results.SetVote("retry")
                self.nextAt=math.huge
            end
            self.last=action.."/"..(card or wave)
        end
        return label,ended
    end
    return self
end
return Defense

end
bundled.QuestPolicy = function()
local Policy = {}

function Policy.canFeed(v, uid, equipped, fruit)
    return v ~= nil and v.questTasks == true and v.questFeed == true
        and uid ~= nil and uid ~= "" and uid == v.questChampion
        and table.find(equipped, uid) ~= nil
        and type(v.questFruits) == "table" and table.find(v.questFruits, fruit) ~= nil
end

function Policy.feedOnce(v, uid, equipped, fruit, disarm, send)
    if not Policy.canFeed(v, uid, equipped, fruit) then return false, "Cancelled" end
    -- A lost response may still mean the server consumed the fruit.
    disarm()
    return send(uid, {[fruit]=1})
end

function Policy.canEquip(v)
    return v ~= nil and v.questTasks == true and v.questEquip == true
end

function Policy.collect(v)
    return v ~= nil and v.questTasks == true and v.questCollect == true
end

return Policy

end
bundled.BannerLabel = function()
return function(id, banner, getWorld)
    if not banner then return nil end
    local name = banner.displayName or tostring(id)
    if banner.world == nil then return name end
    local world = getWorld(banner.world)
    return name .. " · " .. (world and world.displayName or tostring(banner.world))
end

end
bundled.SummonPrice = function()
local Price = {}
Price.options = {
    {id="choose",label="Choose currency"},
    {id="candy_cane",label="Candy Canes"},
    {id="gems",label="Gems"},
}

function Price.quote(rules, banner, v, vip, items, spent)
    local currency=banner.pullCurrency
    if v.banner=="holiday" then
        currency=v.holidayCurrency
        if currency~="gems" and currency~="candy_cane" then
            return nil,"Choose Candy Canes or Gems for the Holiday Banner"
        end
    end
    local offer=rules.price(banner,currency)
    if not offer or offer.pullCurrency~=currency then return nil,"Selected currency is unavailable" end
    local cost=rules.pullCost(offer,vip,v.pulls)
    local budget=v.summonBudget or 0
    if budget>0 and spent+cost>budget then return nil,"Next batch exceeds the session summon budget" end
    if (items[currency] or 0)<cost then
        local label=currency=="candy_cane" and "Candy Canes" or currency=="gems" and "Gems" or currency
        return nil,"Not enough "..label.." (need "..cost..")"
    end
    return {currency=currency,cost=cost}
end
return Price

end
bundled.VibeUI = function()
local gethui = function() return game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui") end
local setthreadidentity, getthreadidentity = nil, nil
--!nonstrict
--[[
	VibeUI — a modern Roblox UI library
	A ground-up rewrite of the abandoned "Scoot UI Library" by samet.

	Distribution: single file. Load with:
		local VibeUI = loadstring(game:HttpGet("<url>/VibeUI.luau"))()

	Why --!nonstrict: this library uses executor-only globals (writefile,
	getcustomasset, cloneref, gethui, getgenv, ...). Under --!strict those read
	as "unknown global" errors. nonstrict keeps full type-checking on annotated
	code while tolerating the runtime-injected globals. All such globals are
	shimmed below and degrade gracefully when absent.

	Quick start (see examples/usage.luau for a full demo):
		local Window  = VibeUI:Window({ Title = "VibeUI", Logo = "77218680285262" })
		local Tab     = Window:Tab({ Name = "Combat" })
		local Section = Tab:Section({ Name = "Aimbot", Side = 1 })
		Section:Toggle({ Name = "Enabled", Flag = "AimbotEnabled", Callback = print })
]]

if shared.VibeUI then
	pcall(function() shared.VibeUI:Unload() end)
end

local LoadStart = os.clock()

--==============================================================================
-- Services
--==============================================================================

local Players          = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService       = game:GetService("RunService")
local TweenService     = game:GetService("TweenService")
local HttpService      = game:GetService("HttpService")
local GuiService       = game:GetService("GuiService")
local Lighting         = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer

--==============================================================================
-- Executor shims (degrade gracefully off-executor)
--==============================================================================

local cloneref       = cloneref
local gethui         = gethui
local getgenv        = getgenv
local getcustomasset = getcustomasset -- sUNC standard (legacy getsynasset alias dropped)
local function httpget(url: string): string
	return game:HttpGet(url)
end

local isfile, isfolder, makefolder = isfile, isfolder, makefolder
local writefile, readfile          = writefile, readfile
local listfiles, delfile           = listfiles, delfile

local HasFileSystem = (isfile and isfolder and makefolder and writefile and readfile and listfiles) and true or false

local function GetParentGui(): Instance
	if RunService:IsStudio() then return LocalPlayer:WaitForChild('PlayerGui') end
	local ok, hui = pcall(function()
		if gethui then return gethui() end
		local cg = game:GetService("CoreGui")
		return cloneref and cloneref(cg) or cg
	end)
	if ok and hui then return hui end
	-- Studio / no-executor fallback
	return LocalPlayer:WaitForChild("PlayerGui")
end

--==============================================================================
-- Types
--==============================================================================

export type Theme = { [string]: Color3 }

export type WindowConfig = {
	Title: string?,
	Logo: string?,
	Size: UDim2?,
	FadeTime: number?,
	Resizable: boolean?,
	FitToScreen: boolean?,
	Layout: string?,
	Keybind: Enum.KeyCode?,
}

export type ToggleConfig = {
	Name: string?,
	Flag: string?,
	Default: boolean?,
	Tooltip: string?,
	Callback: ((value: boolean) -> ())?,
}

export type SliderConfig = {
	Name: string?,
	Flag: string?,
	Min: number?,
	Max: number?,
	Default: number?,
	Decimals: number?,
	Suffix: string?,
	Tooltip: string?,
	Callback: ((value: number) -> ())?,
}

export type DropdownConfig = {
	Name: string?,
	Flag: string?,
	Items: { string }?,
	Default: (string | { string })?,
	Multi: boolean?,
	Search: boolean?,
	Tooltip: string?,
	Callback: ((value: any) -> ())?,
}

--==============================================================================
-- Config / presets
--==============================================================================

local Config = {
	Folder    = "VibeUI",
	FadeSpeed = 0.18,
	Tween = {
		Time      = 0.18,
		Style     = Enum.EasingStyle.Quad,
		Direction = Enum.EasingDirection.Out,
	},
	MenuKeybind  = Enum.KeyCode.RightControl,
	-- Default to the real system cursor: a script-drawn cursor visibly drifts
	-- from the OS pointer (which drives hover hit-testing) whenever the game
	-- renders below native resolution or under display scaling. Opt-in only.
	CustomCursor = false,
	Rounded      = false,
	Outlines     = true, -- element border outlines (toggle off for a flatter look)
	NotificationSide = "BottomRight", -- BottomRight | BottomLeft | TopRight | TopLeft
	NotificationDuration = 5, -- default seconds a toast stays on screen
	NotificationSound = "rbxassetid://9080003278", -- played on each toast ("" to disable)
	Transparency = 0, -- 0 = opaque, 1 = fully see-through
	Scale        = 1, -- global UI scale
	MobileToggle = true, -- show a floating open/close button on touch devices
	GlowIntensity = 0, -- neon glow on accent bars (sliders, progress): 0 = off (opt-in), 1 = max
	Glass         = false, -- glassmorphism: blur the game world behind translucent UI
	GlassBlur     = 18,    -- BlurEffect size while glass mode + menu are active
	GlassTransparency = 0.18, -- minimum surface translucency in glass mode
	StreamProof   = false, -- best-effort: hide the UI from screen capture (executor-dependent)
}

local Folders = {
	Root    = Config.Folder,
	Configs = Config.Folder .. "/Configs",
	Assets  = Config.Folder .. "/Assets",
}

local Presets: { [string]: Theme } = {
	["Midnight"] = {
		Background       = Color3.fromRGB(14, 17, 15),
		Border           = Color3.fromRGB(12, 12, 12),
		Inline           = Color3.fromRGB(20, 24, 21),
		["Hovered Element"] = Color3.fromRGB(37, 42, 45),
		["Page Background"] = Color3.fromRGB(25, 30, 26),
		Outline          = Color3.fromRGB(42, 49, 45),
		Element          = Color3.fromRGB(30, 36, 31),
		Gradient         = Color3.fromRGB(208, 208, 208),
		Text             = Color3.fromRGB(235, 235, 235),
		["Text Stroke"]  = Color3.fromRGB(0, 0, 0),
		["Placeholder Text"] = Color3.fromRGB(185, 185, 185),
		Accent           = Color3.fromRGB(202, 243, 255),
	},
	["Crimson"] = {
		Background       = Color3.fromRGB(17, 14, 15),
		Border           = Color3.fromRGB(12, 12, 12),
		Inline           = Color3.fromRGB(24, 20, 21),
		["Hovered Element"] = Color3.fromRGB(45, 37, 40),
		["Page Background"] = Color3.fromRGB(30, 25, 26),
		Outline          = Color3.fromRGB(49, 42, 44),
		Element          = Color3.fromRGB(36, 30, 31),
		Gradient         = Color3.fromRGB(208, 208, 208),
		Text             = Color3.fromRGB(235, 235, 235),
		["Text Stroke"]  = Color3.fromRGB(0, 0, 0),
		["Placeholder Text"] = Color3.fromRGB(185, 185, 185),
		Accent           = Color3.fromRGB(255, 105, 120),
	},
	["Indigo"] = {
		Background       = Color3.fromRGB(15, 15, 19),
		Border           = Color3.fromRGB(12, 12, 12),
		Inline           = Color3.fromRGB(21, 21, 27),
		["Hovered Element"] = Color3.fromRGB(40, 40, 52),
		["Page Background"] = Color3.fromRGB(26, 26, 33),
		Outline          = Color3.fromRGB(44, 44, 56),
		Element          = Color3.fromRGB(31, 31, 40),
		Gradient         = Color3.fromRGB(208, 208, 208),
		Text             = Color3.fromRGB(235, 235, 235),
		["Text Stroke"]  = Color3.fromRGB(0, 0, 0),
		["Placeholder Text"] = Color3.fromRGB(185, 185, 185),
		Accent           = Color3.fromRGB(150, 160, 255),
	},
}

--==============================================================================
-- Library skeleton (forward-declared so components can use it)
--==============================================================================

local Library = {
	Flags     = {},   -- flag -> value
	_setters  = {},   -- flag -> function(value)
	_windows  = {},   -- created windows (for saving/restoring position)
	Theme     = {},   -- live theme value table (filled below)
	KeyList   = nil,
	Config    = Config, -- exposed so users can tweak options before building the window
}
Library.__index = Library

--==============================================================================
-- Maid — central cleanup
--==============================================================================

local Maid = {}
Maid.__index = Maid

function Maid.new()
	return setmetatable({ _tasks = {} }, Maid)
end

function Maid:GiveTask(task)
	table.insert(self._tasks, task)
	return task
end

function Maid:Clean()
	local tasks = self._tasks
	self._tasks = {}
	for _, t in tasks do
		local tt = typeof(t)
		if tt == "RBXScriptConnection" then
			t:Disconnect()
		elseif tt == "Instance" then
			t:Destroy()
		elseif tt == "function" then
			pcall(t)
		elseif tt == "thread" then
			pcall(task.cancel, t)
		elseif type(t) == "table" and type(t.Clean) == "function" then
			t:Clean()
		end
	end
end

local LibMaid = Maid.new()

-- Writing into the protected UI container (gethui()/CoreGui) needs the executor's identity.
-- Engine-dispatched callbacks (tween completions, UserInputService, RenderStepped, task.delay)
-- can arrive on a thread that lost it, and the identity can READ unchanged while the capability
-- is already gone — so re-assert unconditionally rather than testing the number first. No-op when
-- set/getthreadidentity are absent (off-executor / non-sUNC), so the library still runs there.
local BASE_IDENTITY = 8
pcall(function()
	if getthreadidentity then
		local cur = getthreadidentity()
		if type(cur) == "number" and cur > BASE_IDENTITY then BASE_IDENTITY = cur end
	end
end)
local function keepCapability()
	if setthreadidentity then pcall(setthreadidentity, BASE_IDENTITY) end
end

--==============================================================================
-- Input manager — single global dispatch (fixes connection accumulation)
--==============================================================================

local Input = {} do
	local listeners = { Began = {}, Changed = {}, Ended = {} }
	-- Reused snapshot buffer (UIS input isn't dispatched re-entrantly, so one buffer
	-- is safe). Snapshotting first lets a handler add/remove listeners mid-dispatch
	-- without corrupting the `pairs` traversal — for ALL kinds, not just Changed.
	local snapBuf = {}

	local function fire(kind, input, gpe)
		keepCapability() -- re-assert identity once per event: covers Changed here + the task.spawn'd Began/Ended
		local n = 0
		for fn in listeners[kind] do n += 1; snapBuf[n] = fn end
		if kind == "Changed" then
			-- High-frequency (every frame the pointer moves); handlers are internal,
			-- non-yielding (drag, slider, tooltip, cursor) — call directly, no thread.
			for i = 1, n do
				local ok, err = pcall(snapBuf[i], input, gpe)
				if not ok then warn("[VibeUI] input handler error: " .. tostring(err)) end
				snapBuf[i] = nil
			end
		else
			-- Began/Ended fire user keybind callbacks, which may yield — isolate each.
			for i = 1, n do
				task.spawn(snapBuf[i], input, gpe)
				snapBuf[i] = nil
			end
		end
	end

	function Input.Init()
		LibMaid:GiveTask(UserInputService.InputBegan:Connect(function(i, g) fire("Began", i, g) end))
		LibMaid:GiveTask(UserInputService.InputChanged:Connect(function(i, g) fire("Changed", i, g) end))
		LibMaid:GiveTask(UserInputService.InputEnded:Connect(function(i, g) fire("Ended", i, g) end))
	end

	--- Subscribe to a global input event. Returns a disconnect function.
	function Input.On(kind: string, fn): () -> ()
		listeners[kind][fn] = true
		return function() listeners[kind][fn] = nil end
	end

	function Input.isPrimary(input): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
	end

	function Input.isMove(input): boolean
		return input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
	end
end

--==============================================================================
-- Theme manager
--==============================================================================

local Theme = {} do
	Theme.Values = Library.Theme

	-- Registry indexed for fast lookups instead of one flat array scanned linearly:
	--   byInst[inst][prop] = entry   → O(props) Retag / Untag (called on every hover)
	--   byKey[key][entry]  = true    → O(matches) Set for a single colour (live recolor)
	--   funcEntries[entry] = true    → function refs, re-resolved on any Set
	-- entry = { inst=, prop=, ref= }
	local byInst, byKey, funcEntries = {}, {}, {}
	Theme.Registry = byInst -- exposed for debugging

	for k, v in Presets["Midnight"] do
		Theme.Values[k] = v
	end

	--- A function theme value that declares which keys it reads, so Theme.Set(key)
	--- only re-resolves it when `key` is one of its deps (avoids re-running every
	--- gradient closure on every colour change). Usage: ThemeTag = { Color = Theme.Fn({"Gradient"}, fn) }.
	function Theme.Fn(deps, resolver)
		local set = {}
		for _, k in deps do set[k] = true end
		return { __themefn = true, deps = set, resolver = resolver }
	end
	local function isFn(ref)
		return type(ref) == "function" or (type(ref) == "table" and ref.__themefn)
	end

	function Theme.Resolve(ref)
		if type(ref) == "table" and ref.__themefn then return ref.resolver() end
		if type(ref) == "function" then return ref() end
		return Theme.Values[ref]
	end

	local function attach(entry)
		if isFn(entry.ref) then
			funcEntries[entry] = true
		else
			local s = byKey[entry.ref]
			if not s then s = {}; byKey[entry.ref] = s end
			s[entry] = true
		end
	end
	local function detach(entry)
		if isFn(entry.ref) then
			funcEntries[entry] = nil
		else
			local s = byKey[entry.ref]
			if s then s[entry] = nil end
		end
	end
	local function dropEntry(entry) -- fully forget one (inst,prop)
		detach(entry)
		local bi = byInst[entry.inst]
		if bi then
			bi[entry.prop] = nil
			if next(bi) == nil then byInst[entry.inst] = nil end
		end
	end

	--- Register instance properties to follow a theme key (string) or function.
	function Theme.Tag(inst: Instance, map)
		local bi = byInst[inst]
		if not bi then bi = {}; byInst[inst] = bi end
		for prop, ref in map do
			local entry = bi[prop]
			if entry then detach(entry) else entry = { inst = inst, prop = prop }; bi[prop] = entry end
			entry.ref = ref
			attach(entry)
			pcall(function() inst[prop] = Theme.Resolve(ref) end)
		end
	end

	--- Re-point an already-themed property to a new key WITHOUT setting the value
	--- — callers animate the change with Tween.To, and a later Theme.Set on the
	--- new key keeps tracking it.
	function Theme.Retag(inst: Instance, map)
		local bi = byInst[inst]
		if not bi then return end
		for prop, ref in map do
			local entry = bi[prop]
			if entry then detach(entry); entry.ref = ref; attach(entry) end
		end
	end

	--- Forget every entry for an instance (called when it is destroyed).
	function Theme.Untag(inst: Instance)
		local bi = byInst[inst]
		if not bi then return end
		for _, entry in bi do detach(entry) end
		byInst[inst] = nil
	end

	local function apply(entry)
		local ok = pcall(function() entry.inst[entry.prop] = Theme.Resolve(entry.ref) end)
		if not ok then dropEntry(entry) end -- prune destroyed instances
	end

	--- Change a theme color live across the whole UI.
	function Theme.Set(key: string, color: Color3)
		Theme.Values[key] = color
		local s = byKey[key]
		if s then for entry in s do apply(entry) end end
		for entry in funcEntries do
			local ref = entry.ref
			-- bare fn (undeclared deps) → always; declared themefn → only if it reads `key`
			if type(ref) ~= "table" or ref.deps[key] then apply(entry) end
		end
	end

	--- Apply a whole theme in one pass (cheaper than Set per key).
	function Theme.Load(t: Theme)
		for k, v in t do Theme.Values[k] = v end
		for k in t do
			local s = byKey[k]
			if s then for entry in s do apply(entry) end end
		end
		for entry in funcEntries do
			local ref = entry.ref
			if type(ref) ~= "table" then apply(entry)
			else
				for k in t do if ref.deps[k] then apply(entry); break end end
			end
		end
	end
end

--==============================================================================
-- Tween helpers
--==============================================================================

local Tween = {} do
	local TRANS = {
		Frame          = { "BackgroundTransparency" },
		TextLabel      = { "TextTransparency", "BackgroundTransparency" },
		TextButton     = { "TextTransparency", "BackgroundTransparency" },
		TextBox        = { "TextTransparency", "BackgroundTransparency" },
		ImageLabel     = { "BackgroundTransparency", "ImageTransparency" },
		ImageButton    = { "BackgroundTransparency", "ImageTransparency" },
		ScrollingFrame = { "BackgroundTransparency", "ScrollBarImageTransparency" },
		UIStroke       = { "Transparency" },
	}

	local ShownCache = setmetatable({}, { __mode = "k" })

	--- Update the cached "visible" value so fades animate to the new target
	--- (used by the global UI-transparency feature and stateful elements).
	function Tween.SetShown(inst: Instance, prop: string, value: number)
		local t = ShownCache[inst]
		if not t then t = {}; ShownCache[inst] = t end
		t[prop] = value
	end

	local function info(timeOverride, styleOverride, dirOverride)
		return TweenInfo.new(
			timeOverride or Config.Tween.Time,
			styleOverride or Config.Tween.Style,
			dirOverride or Config.Tween.Direction
		)
	end
	Tween.Info = info

	--- Tween an instance to a goal. Returns the Tween object.
	function Tween.To(inst: Instance, goal, tweenInfo: TweenInfo?): Tween
		local t = TweenService:Create(inst, tweenInfo or info(), goal)
		t:Play()
		return t
	end

	-- O(1) ClassName lookup (all fade-able instances are concrete classes, no
	-- subclassing) instead of a linear IsA scan per descendant on every fade.
	function Tween.PropsFor(inst): { string }?
		return TRANS[inst.ClassName]
	end

	--- Fade every fade-able descendant of `root` in/out. Returns last tween.
	--- On fade-OUT we snapshot each property's CURRENT value (so it reflects the
	--- element's live state, e.g. a ticked checkbox); fade-IN animates back to
	--- that snapshot. This fixes stateful elements blanking after a tab switch.
	function Tween.Fade(root: Instance, visible: boolean, speed: number?): Tween?
		local i = info(speed or Config.FadeSpeed)
		local list = root:GetDescendants()
		table.insert(list, root)
		local last: Tween? = nil
		for _, inst in list do
			local props = Tween.PropsFor(inst)
			if not props then continue end
			local cache = ShownCache[inst]
			for _, prop in props do
				if visible then
					-- always restore from the snapshot if we have one; never read the
					-- current value (it may be mid-fade-out, which would lock in a
					-- half-transparent target and blank the tab). Stateful elements
					-- (e.g. toggle ticks) keep the snapshot current via Tween.SetShown.
					local target = (cache and cache[prop] ~= nil) and cache[prop] or inst[prop]
					inst[prop] = 1
					last = TweenService:Create(inst, i, { [prop] = target })
					last:Play()
				else
					if not cache then cache = {}; ShownCache[inst] = cache end
					if cache[prop] == nil then
						cache[prop] = inst[prop] -- snapshot the visible value once
					end
					last = TweenService:Create(inst, i, { [prop] = 1 })
					last:Play()
				end
			end
		end
		return last
	end
end

--==============================================================================
-- Instance factory + small UI helpers
--==============================================================================

-- Tracked surfaces/strokes, keyed by instance so removal is O(1) and a destroyed
-- element prunes itself (via Destroying) instead of lingering until a lazy sweep.
local Surfaces: { [Instance]: number } = {}            -- inst -> opaque base transparency
local BorderStrokes: { [Instance]: { base: number, parent: Instance, border: number } } = {}

-- Drop a destroyed instance from every registry it might be in.
local function untrack(inst: Instance)
	Surfaces[inst] = nil
	BorderStrokes[inst] = nil
	Theme.Untag(inst)
end

--- Create an instance. `props.ThemeTag = {Prop = "Key"|fn}` auto-registers theme.
local function Create(class: string, props, children: { Instance }?): any
	local inst = Instance.new(class)
	local themeTag = props.ThemeTag
	props.ThemeTag = nil
	local solid = props.Solid -- Solid=true opts this surface OUT of the glass/global transparency pass
	props.Solid = nil
	local parent = props.Parent
	props.Parent = nil
	for k, v in props do
		inst[k] = v
	end
	local tracked = false
	-- track opaque surfaces so they can be made see-through globally
	-- (GuiObjects all have BackgroundTransparency; avoids a pcall per instance)
	if inst:IsA("GuiObject") then
		local bt = inst.BackgroundTransparency
		if bt < 1 and not solid then
			Surfaces[inst] = bt
			tracked = true
			if Config.Transparency and Config.Transparency > 0 then
				inst.BackgroundTransparency = bt + (1 - bt) * Config.Transparency
			end
		end
	end
	if themeTag then
		Theme.Tag(inst, themeTag)
		tracked = true
	end
	-- auto-prune from the registries when destroyed (covers themed strokes too,
	-- which Stroke() adds to BorderStrokes after this returns)
	if tracked then
		inst.Destroying:Once(function() untrack(inst) end)
	end
	if children then
		for _, c in children do
			c.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local GetFont -- forward-declared; resolves the loaded custom font or a fallback

local function Stroke(parent: Instance, key: string?, transparency: number?): Instance
	local s = Create("UIStroke", {
		Parent = parent,
		Thickness = 1,
		Transparency = transparency or 0,
		LineJoinMode = Enum.LineJoinMode.Miter,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		ThemeTag = { Color = key or "Outline" },
	})
	local border = parent:IsA("GuiObject") and parent.BorderSizePixel or 0
	BorderStrokes[s] = { base = transparency or 0, parent = parent, border = border }
	if not Config.Outlines then
		s.Transparency = 1
		if parent:IsA("GuiObject") then parent.BorderSizePixel = 0 end
	end
	return s
end

local function TextStroke(parent: Instance): Instance
	return Create("UIStroke", {
		Parent = parent,
		Thickness = 1,
		Transparency = 0.35,
		LineJoinMode = Enum.LineJoinMode.Miter,
		ThemeTag = { Color = "Text Stroke" },
	})
end

local function Corner(parent: Instance, radius: number?)
	if not Config.Rounded then return end
	Create("UICorner", { Parent = parent, CornerRadius = UDim.new(0, radius or 4) })
end

-- Neon glow for accent bars (slider fills, progress bars). A soft 9-slice glow
-- image, tinted to the accent, stretched over the bar. Intensity (Config.Glow-
-- Intensity, 0..1) drives its transparency and is adjustable live from Settings.
local GLOW_IMAGE = "rbxassetid://5028857084"
local GLOW_SLICE = Rect.new(24, 24, 232, 232)
local Glows: { [Instance]: boolean } = {} -- glow image -> true (for live intensity)
local function glowTransparency(): number
	return 1 - math.clamp(Config.GlowIntensity or 0, 0, 1) * 0.85
end
--- Add a glow that tracks `bar` (a child of it, slightly larger for the bloom).
local function addGlow(bar: GuiObject): Instance
	local glow = Create("ImageLabel", {
		Parent = bar,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 20, 1, 16), -- spill past the bar so the bloom shows
		Image = GLOW_IMAGE,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = GLOW_SLICE,
		ImageColor3 = Color3.fromRGB(202, 243, 255),
		ImageTransparency = glowTransparency(),
		ZIndex = (bar.ZIndex or 1) + 1,
		ThemeTag = { ImageColor3 = "Accent" },
	})
	Glows[glow] = true
	glow.Destroying:Once(function() Glows[glow] = nil end)
	return glow
end
local function ApplyGlowIntensity(n: number)
	Config.GlowIntensity = math.clamp(n, 0, 1)
	local t = glowTransparency()
	for glow in Glows do
		if not pcall(function() glow.ImageTransparency = t end) then Glows[glow] = nil end
	end
end

-- GetMouseLocation() is full-screen (includes the topbar inset), but our GUIs
-- live under an IgnoreGuiInset=false ScreenGui whose AbsolutePosition is measured
-- in the inset-excluded space. Subtract the inset so mouse↔AbsolutePosition math
-- (colorpicker palette, sliders, hover hit-tests) lines up with the rendered UI.
local function MousePos(): Vector2
	return UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
end

-- Position from an actual input event (works for both mouse and touch), mapped
-- into AbsolutePosition space. Falls back to the mouse location.
local function InputPos(input): Vector2
	if input and input.Position then
		return Vector2.new(input.Position.X, input.Position.Y) - GuiService:GetGuiInset()
	end
	return MousePos()
end

local IsTouch = UserInputService.TouchEnabled

local function isMouseOver(gui: Instance): boolean
	local mp = MousePos()
	local p, s = gui.AbsolutePosition, gui.AbsoluteSize
	return mp.X >= p.X and mp.X <= p.X + s.X and mp.Y >= p.Y and mp.Y <= p.Y + s.Y
end

local function MakeText(parent: Instance, text: string, props): TextLabel
	props = props or {}
	props.Parent = parent
	props.FontFace = props.FontFace or GetFont()
	props.Text = text
	props.TextSize = props.TextSize or 13
	props.BackgroundTransparency = 1
	props.BorderSizePixel = 0
	props.TextColor3 = props.TextColor3 or Theme.Values.Text
	props.ThemeTag = props.ThemeTag or { TextColor3 = "Text" }
	local label = Create("TextLabel", props)
	TextStroke(label)
	return label
end

-- Highlight a text input's border (accent) while it's focused, so it's obvious
-- which field is active / editable.
local function FocusHighlight(box: TextBox, stroke: Instance, maid)
	maid:GiveTask(box.Focused:Connect(function()
		Theme.Retag(stroke, { Color = "Accent" })
		Tween.To(stroke, { Color = Theme.Values.Accent, Transparency = 0 })
	end))
	maid:GiveTask(box.FocusLost:Connect(function()
		Theme.Retag(stroke, { Color = "Outline" })
		Tween.To(stroke, { Color = Theme.Values.Outline })
	end))
end

--- Effective background transparency for a surface whose opaque base is `base`,
--- given the current global UI transparency.
local function SurfaceAlpha(base: number): number
	return base + (1 - base) * Config.Transparency
end

-- Global UI scale: a UIScale per top-level surface, driven together.
local ScaleInstances: { Instance } = {}
local function trackScale(guiObject: Instance): Instance
	local s = Create("UIScale", { Parent = guiObject, Scale = Config.Scale })
	table.insert(ScaleInstances, s)
	return s
end
local function ApplyScale(n: number)
	Config.Scale = math.clamp(n, 0.5, 2)
	for i = #ScaleInstances, 1, -1 do
		if not pcall(function() ScaleInstances[i].Scale = Config.Scale end) then
			table.remove(ScaleInstances, i)
		end
	end
end

-- Functions that re-apply state-dependent transparency (e.g. the active tab,
-- whose target differs from its tracked base). Run after the generic pass.
local TransparencyRefreshers: { () -> () } = {}

--- Make the whole UI see-through. alpha: 0 (opaque) … 1 (invisible).
--- Lerps every tracked opaque surface and keeps fade animations in sync.
local function ApplyTransparency(alpha: number)
	Config.Transparency = math.clamp(alpha, 0, 1)
	for inst, base in Surfaces do
		local ok = pcall(function()
			local v = SurfaceAlpha(base)
			inst.BackgroundTransparency = v
			Tween.SetShown(inst, "BackgroundTransparency", v)
		end)
		if not ok then Surfaces[inst] = nil end -- prune destroyed instances
	end
	for i = #TransparencyRefreshers, 1, -1 do
		if not pcall(TransparencyRefreshers[i]) then
			table.remove(TransparencyRefreshers, i)
		end
	end
end

--==============================================================================
-- Glass mode (glassmorphism): translucent surfaces + a world blur behind the UI.
-- Roblox can't blur individual GUIs, so a single Lighting BlurEffect blurs the 3D
-- scene behind the (now translucent) menu while it's open — a real frosted feel.
--==============================================================================

local GlassBlur = Create("BlurEffect", { Parent = Lighting, Name = "\0", Enabled = false, Size = 0 })
LibMaid:GiveTask(GlassBlur) -- destroyed on :Unload(), which removes the blur
local menuOpen, preGlassAlpha, glassAppliedAlpha = false, 0, 0

local function refreshGlass()
	local on = Config.Glass and menuOpen
	if on then
		GlassBlur.Enabled = true
		Tween.To(GlassBlur, { Size = Config.GlassBlur }, Tween.Info(Config.FadeSpeed))
	else
		local t = Tween.To(GlassBlur, { Size = 0 }, Tween.Info(Config.FadeSpeed))
		t.Completed:Once(function()
			keepCapability()
			if not (Config.Glass and menuOpen) then GlassBlur.Enabled = false end
		end)
	end
end

--- Toggle glassmorphism. Ensures a minimum surface translucency (so the blur shows
--- through) without clobbering a higher user-set transparency; on off it restores
--- the pre-glass value ONLY if the user didn't change transparency while glass was on.
local function ApplyGlass(on: boolean)
	on = on and true or false
	if on == Config.Glass then return end
	Config.Glass = on
	if on then
		preGlassAlpha = Config.Transparency
		glassAppliedAlpha = math.max(Config.Transparency, Config.GlassTransparency)
		ApplyTransparency(glassAppliedAlpha)
	elseif math.abs(Config.Transparency - glassAppliedAlpha) < 1e-4 then
		ApplyTransparency(preGlassAlpha) -- untouched since glass set it → revert
	end
	refreshGlass()
end

--==============================================================================
-- Drag / resize
--==============================================================================

local function MakeDraggable(frame: GuiObject, handle: GuiObject?, maid)
	handle = handle or frame
	local dragStart, startPos
	local stopMove
	maid:GiveTask(function() if stopMove then stopMove() end end)
	maid:GiveTask((handle :: any).InputBegan:Connect(function(input)
		if Input.isPrimary(input) then
			dragStart, startPos = input.Position, frame.Position
			if stopMove then stopMove() end
			-- move listener lives only for the drag's duration
			stopMove = Input.On("Changed", function(inp)
				if Input.isMove(inp) then
					local delta = inp.Position - dragStart
					frame.Position = UDim2.new(
						startPos.X.Scale, startPos.X.Offset + delta.X,
						startPos.Y.Scale, startPos.Y.Offset + delta.Y)
				end
			end)
			local conn
			conn = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					if stopMove then stopMove(); stopMove = nil end
					conn:Disconnect()
				end
			end)
		end
	end))
end

local function MakeResizable(frame: GuiObject, minSize: Vector2, maid)
	-- invisible hit area in the bottom-right corner…
	local grip = Create("TextButton", {
		Parent = frame,
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -2, 1, -2),
		Size = UDim2.fromOffset(16, 16),
		BorderSizePixel = 0,
		ZIndex = 20,
		BackgroundTransparency = 1,
	})
	-- …with three diagonal grip dots (subtle; brighten to accent on hover)
	local dots = {}
	for i = 0, 2 do
		local d = Create("Frame", {
			Parent = grip, AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -(i * 4), 1, -(i * 4)), Size = UDim2.fromOffset(3, 3),
			BorderSizePixel = 0, BackgroundTransparency = 0.35, ZIndex = 21,
			BackgroundColor3 = Color3.fromRGB(120, 130, 140), ThemeTag = { BackgroundColor3 = "Outline" },
		})
		Create("UICorner", { Parent = d, CornerRadius = UDim.new(1, 0) })
		dots[#dots + 1] = d
	end
	maid:GiveTask(grip.MouseEnter:Connect(function()
		for _, d in dots do
			Theme.Retag(d, { BackgroundColor3 = "Accent" })
			Tween.To(d, { BackgroundColor3 = Theme.Values.Accent, BackgroundTransparency = 0 })
		end
	end))
	maid:GiveTask(grip.MouseLeave:Connect(function()
		for _, d in dots do
			Theme.Retag(d, { BackgroundColor3 = "Outline" })
			Tween.To(d, { BackgroundColor3 = Theme.Values.Outline, BackgroundTransparency = 0.35 })
		end
	end))
	local startSize, startPos
	local stopMove
	maid:GiveTask(function() if stopMove then stopMove() end end)
	maid:GiveTask(grip.InputBegan:Connect(function(input)
		if Input.isPrimary(input) then
			-- work in pre-scale offset units so the grip tracks 1:1 at any UI scale
			startSize, startPos = frame.AbsoluteSize / Config.Scale, input.Position
			if stopMove then stopMove() end
			stopMove = Input.On("Changed", function(inp)
				if Input.isMove(inp) then
					local delta = (inp.Position - startPos) / Config.Scale
					frame.Size = UDim2.fromOffset(
						math.max(minSize.X, startSize.X + delta.X),
						math.max(minSize.Y, startSize.Y + delta.Y))
				end
			end)
			local conn
			conn = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					if stopMove then stopMove(); stopMove = nil end
					conn:Disconnect()
				end
			end)
		end
	end))
	return grip
end

--==============================================================================
-- Holders (ScreenGuis)
--==============================================================================

local Parent = GetParentGui()

-- Best-effort stream-proofing: hide the UI from screen capture / recording IF the
-- executor exposes a way to. There is no universal API for ScreenGuis, so this
-- tries the common ones and is a silent no-op where unsupported.
local function protectGui(gui: Instance)
	if not Config.StreamProof then return end
	pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)
	pcall(function() if protect_gui then protect_gui(gui) end end)               -- some executors
	pcall(function() if gui.SetAttribute then gui:SetAttribute("StreamProof", true) end end) -- honoured by a few
end

local Holder = Create("ScreenGui", {
	Parent = Parent,
	Name = "\0",
	ZIndexBehavior = Enum.ZIndexBehavior.Global,
	IgnoreGuiInset = false, -- AbsolutePosition then shares GetMouseLocation's space
	DisplayOrder = 999,
	ResetOnSpawn = false,
})
LibMaid:GiveTask(Holder)
protectGui(Holder)

local UnusedHolder = Create("ScreenGui", {
	Parent = Parent,
	Name = "\0",
	Enabled = false,
	ResetOnSpawn = false,
})
LibMaid:GiveTask(UnusedHolder)

-- Modals (loader / message box / key system) render above the main UI.
-- Sibling z-index behaviour means child ZIndex need not be set manually.
local ModalHolder = Create("ScreenGui", {
	Parent = Parent,
	Name = "\0",
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	IgnoreGuiInset = false,
	DisplayOrder = 1000,
	ResetOnSpawn = false,
})
LibMaid:GiveTask(ModalHolder)
protectGui(ModalHolder)

-- Marked so a LATER run can find and clear a previous session's leftovers. Both normal
-- teardown routes (an unload hook, or this library object) live in getgenv(), and an
-- executor "clear globals" — or an unload that died halfway — drops them while the
-- interface stays on screen. Loading again then stacks a second window over the first
-- with no way to remove either. An attribute is the only dependable handle here: these
-- holders are deliberately named "\0", and the popup holder carries no text to match on.
for _, h in { Holder, UnusedHolder, ModalHolder } do
	pcall(function() h:SetAttribute("VibeUIHolder", true) end)
end

-- Full-screen transparent layer; toasts are pushed to a configurable corner
-- by the layout's alignment (see ApplyNotificationSide).
local NotifHolder = Create("Frame", {
	Parent = Holder,
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	BorderSizePixel = 0,
})
local NotifLayout = Create("UIListLayout", {
	Parent = NotifHolder,
	VerticalAlignment = Enum.VerticalAlignment.Bottom,
	HorizontalAlignment = Enum.HorizontalAlignment.Right,
	Padding = UDim.new(0, 10),
	SortOrder = Enum.SortOrder.LayoutOrder,
})
Create("UIPadding", {
	Parent = NotifHolder,
	PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 14),
	PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14),
})

local function ApplyNotificationSide(side: string)
	Config.NotificationSide = side
	NotifLayout.VerticalAlignment = (side == "TopRight" or side == "TopLeft")
		and Enum.VerticalAlignment.Top or Enum.VerticalAlignment.Bottom
	NotifLayout.HorizontalAlignment = (side == "TopLeft" or side == "BottomLeft")
		and Enum.HorizontalAlignment.Left or Enum.HorizontalAlignment.Right
end
ApplyNotificationSide(Config.NotificationSide)

--==============================================================================
-- Anchored popup follow loop (single RenderStepped for all popups + cursor)
--==============================================================================

local Anchors = {} -- frame -> updater fn
local OpenPopups = {} -- popup -> true (exclusive popups currently open)
local OpenPopupList = {} -- popup -> anchor; ALL open popups, for one shared outside-click handler
local hideTooltip: (() -> ())? = nil -- set by the Tooltip block; hides any visible tooltip

-- Top-anchored floating widgets (watermark, top ticker) claim a stacking slot so
-- they don't load on top of each other. They stay draggable afterwards.
local topStackY = 12
local function claimTopSlot(height: number): number
	local y = topStackY
	topStackY = topStackY + height + 8
	return y
end

-- Always created (hidden) so the Settings "Custom cursor" toggle can show it at
-- runtime. Previously it only existed if Config.CustomCursor was true *before* the
-- window was built, so flipping the toggle did nothing (and still hid the system
-- cursor → no cursor at all).
local CursorBg = Create("Frame", {
	Parent = Holder, BackgroundTransparency = 1, ZIndex = 9999,
	Size = UDim2.fromOffset(16, 16), Visible = false,
})
Create("ImageLabel", {
	Parent = CursorBg, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
	Image = "rbxassetid://76631660114196", ZIndex = 9999,
	ThemeTag = { ImageColor3 = "Accent" },
})

-- Open popups follow their anchor each frame (negligible when none are open;
-- needed so popups track the window while it is dragged).
LibMaid:GiveTask(RunService.RenderStepped:Connect(function()
	if next(Anchors) == nil then return end -- idle frames pay nothing
	keepCapability()
	for _, fn in Anchors do
		fn()
	end
end))

-- Custom cursor follows the pointer on movement only (event-driven, opt-in).
LibMaid:GiveTask(Input.On("Changed", function(input)
	if CursorBg.Visible and Input.isMove(input) then
		local m = MousePos()
		CursorBg.Position = UDim2.fromOffset(m.X, m.Y)
	end
end))

local function CloseAllPopups(except)
	for popup in OpenPopups do
		if popup ~= except then
			popup:SetOpen(false)
		end
	end
end

-- One shared outside-click handler for every popup (replaces a per-popup Began
-- listener that fired — and spawned — for all of them on every click).
LibMaid:GiveTask(Input.On("Began", function(input)
	if not Input.isPrimary(input) or next(OpenPopupList) == nil then return end
	for popup, anchor in OpenPopupList do
		if popup.IsOpen and not isMouseOver(popup.Frame) and not isMouseOver(anchor) then
			popup:SetOpen(false)
		end
	end
end))

--- Generic popup attached under an anchor element. Handles fade, follow, outside-click.
local function CreatePopup(anchorTo: GuiObject, maid, exclusive: boolean?)
	local frame = Create("Frame", {
		Parent = UnusedHolder,
		Visible = false,
		Solid = true, -- stay opaque + readable under glass mode
		BackgroundColor3 = Color3.fromRGB(20, 24, 21),
		BorderColor3 = Color3.fromRGB(12, 12, 12),
		BorderSizePixel = 2,
		Size = UDim2.fromOffset(100, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 50,
		ThemeTag = { BackgroundColor3 = "Inline", BorderColor3 = "Border" },
	})
	Stroke(frame, "Outline")
	maid:GiveTask(frame)

	local popup = { Frame = frame, IsOpen = false }

	function popup:SetOpen(open: boolean)
		if open == self.IsOpen then return end -- idempotent; no debounce so a mid-open popup can still be closed
		self.IsOpen = open
		if self.OnStateChanged then self.OnStateChanged(open) end -- let an owner (e.g. dropdown) resync its chevron on external closes

		if open then
			if hideTooltip then hideTooltip() end -- a tooltip would float over the list
			if exclusive ~= false then
				CloseAllPopups(self)
				OpenPopups[self] = true
			end
			frame.Visible = true
			frame.Parent = Holder
			OpenPopupList[self] = anchorTo
			Anchors[frame] = function()
				local ap, as = anchorTo.AbsolutePosition, anchorTo.AbsoluteSize
				frame.Position = UDim2.fromOffset(ap.X, ap.Y + as.Y + 6)
				frame.Size = UDim2.fromOffset(as.X, 0)
			end
		else
			OpenPopups[self] = nil
			OpenPopupList[self] = nil
			Anchors[frame] = nil
		end

		local last = Tween.Fade(frame, open, Config.FadeSpeed)
		local function done()
			keepCapability()
			frame.Visible = self.IsOpen
			if not self.IsOpen then frame.Parent = UnusedHolder end
		end
		if last then last.Completed:Once(done) else done() end
	end

	-- ensure a still-open popup is forgotten (and stops following) if its owner is cleaned up
	maid:GiveTask(function() OpenPopups[popup] = nil; OpenPopupList[popup] = nil; Anchors[frame] = nil end)

	return popup
end

--==============================================================================
-- Assets + custom font
--==============================================================================

-- Only the alpha checkerboard is used (the HSV palette is built from gradients now),
-- so we no longer download saturation/value/hue on startup.
local Assets = {
	Checkers   = { "checkers.png",   "https://github.com/sametexe001/images/blob/main/checkers.png?raw=true" },
}

if HasFileSystem then
	for _, dir in Folders do
		if not isfolder(dir) then pcall(makefolder, dir) end
	end
	for _, data in Assets do
		local path = Folders.Assets .. "/" .. data[1]
		if not isfile(path) then
			pcall(function() writefile(path, httpget(data[2])) end)
		end
	end
end

--- Normalise an image reference for an Image property. Accepts a bare numeric
--- asset id ("123") OR an already-qualified content string and leaves the latter
--- untouched — rbxassetid://, rbxasset:// (what getcustomasset/`GetImage` return),
--- rbxthumb://, http(s)://. Blindly prefixing broke every non-numeric value.
local function AssetUrl(value: any): string
	local s = tostring(value or "")
	if s == "" then return "" end
	if s:match("^%a[%w%+%.%-]*://") then return s end -- already has a URI scheme
	return "rbxassetid://" .. s
end

function Library:GetImage(name: string): string
	local data = Assets[name]
	if not data then return "" end
	if HasFileSystem and getcustomasset then
		local path = Folders.Assets .. "/" .. data[1]
		if isfile(path) then
			local ok, id = pcall(getcustomasset, path)
			if ok then return id end
		end
	end
	return ""
end

-- Default UI font: a clean, smooth sans. Set `Library.Font` (a Font object)
-- before building the window to override.
Library.Font = Library.Font or Font.fromEnum(Enum.Font.Gotham)

-- assign the forward-declared GetFont (do NOT redeclare with `local`)
function GetFont(): Font
	return Library.Font or Font.fromEnum(Enum.Font.Gotham)
end

--==============================================================================
-- Tooltip
--==============================================================================

local Tooltip = {} do
	local frame = Create("Frame", {
		Parent = Holder, Visible = false, ZIndex = 5000,
		AutomaticSize = Enum.AutomaticSize.XY, BorderSizePixel = 2,
		BackgroundColor3 = Color3.fromRGB(14, 17, 15),
		ThemeTag = { BackgroundColor3 = "Background", BorderColor3 = "Border" },
	})
	Stroke(frame, "Outline")
	Create("UIPadding", { Parent = frame,
		PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) })
	Corner(frame, 4)
	-- size is set explicitly per-tooltip (measured, capped at MAX_TT_W) so long
	-- text wraps instead of running off-screen; AutomaticSize.X ignores constraints.
	local MAX_TT_W = 260
	local label = Create("TextLabel", {
		Parent = frame, BackgroundTransparency = 1,
		FontFace = GetFont(), TextSize = 13, ZIndex = 5001, RichText = true, TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "", TextColor3 = Color3.fromRGB(235, 235, 235),
		ThemeTag = { TextColor3 = "Text" },
	})

	-- coloured [KIND] prefix for info markers
	local TOOLTIP_KINDS = {
		info    = { c = Color3.fromRGB(110, 170, 245), t = "INFO" },
		tip     = { c = Color3.fromRGB(120, 230, 150), t = "TIP" },
		warning = { c = Color3.fromRGB(245, 170, 90),  t = "WARNING" },
		error   = { c = Color3.fromRGB(245, 110, 110), t = "ERROR" },
	}

	-- place near the cursor but keep the whole tooltip on screen
	local function place()
		local m = MousePos()
		local vp = Holder.AbsoluteSize
		local fw, fh = frame.AbsoluteSize.X, frame.AbsoluteSize.Y
		local px = math.clamp(m.X + 14, 4, math.max(4, vp.X - fw - 4))
		local py = math.clamp(m.Y + 16, 4, math.max(4, vp.Y - fh - 4))
		frame.Position = UDim2.fromOffset(px, py)
	end

	local active = false
	local currentGui: GuiObject? = nil

	local function hide()
		frame.Visible = false
		active = false
		currentGui = nil
	end
	hideTooltip = hide -- let popups hide the tooltip when they open

	-- is the pointer still within the bound element's screen rect?
	local function overGui(gui: GuiObject?): boolean
		if not gui or not gui.Parent or not gui.Visible then return false end
		local m = MousePos()
		local p, s = gui.AbsolutePosition, gui.AbsoluteSize
		return m.X >= p.X and m.X <= p.X + s.X and m.Y >= p.Y and m.Y <= p.Y + s.Y
	end

	-- follow the pointer only while a tooltip is shown and the mouse moves
	LibMaid:GiveTask(Input.On("Changed", function(input)
		if not active or not Input.isMove(input) then return end
		-- hide if a popup (dropdown/colorpicker/keybind list) is open — the tooltip
		-- would otherwise float over it — or if the pointer left the bound element
		-- (e.g. a popup opened on top, so MouseLeave never fired).
		if next(OpenPopups) ~= nil or not overGui(currentGui) then
			hide()
		else
			place()
		end
	end))

	function Tooltip.Bind(gui: GuiObject, text: string, maid, kind: string?)
		local k = kind and TOOLTIP_KINDS[kind]
		local display = text
		if k then
			local c = k.c
			display = ("<b><font color=\"rgb(%d,%d,%d)\">[%s]</font></b> %s")
				:format(math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255), k.t, text)
		end
		local plain = (k and ("[" .. k.t .. "] ") or "") .. text -- for measuring (no rich tags)
		maid:GiveTask(gui.MouseEnter:Connect(function()
			-- don't pop a tooltip while a popup is open: it would render over the list
			if next(OpenPopups) ~= nil then return end
			label.Text = display
			local ok, b = pcall(function()
				return game:GetService("TextService"):GetTextSize(plain, 13, Enum.Font.Gotham, Vector2.new(MAX_TT_W, 100000))
			end)
			if ok and b then
				label.Size = UDim2.fromOffset(math.ceil(b.X) + 4, math.ceil(b.Y))
			else
				label.Size = UDim2.fromOffset(MAX_TT_W, 40)
			end
			currentGui = gui
			frame.Visible = true
			active = true
			place()
			task.defer(place)
		end))
		maid:GiveTask(gui.MouseLeave:Connect(function()
			if currentGui == gui then hide() end
		end))
	end
end

--==============================================================================
-- Flags + config
--==============================================================================

function Library:NextFlag(): string
	return "flag_" .. HttpService:GenerateGUID(false)
end

--- Set a single flag's value programmatically (drives the element's own :Set via
--- its registered setter, so the UI + callback update). No-op for unknown flags.
function Library:SetValue(flag: string, value: any)
	local setter = self._setters[flag]
	if setter then setter(value) end
end

--- Read a single flag's current value.
function Library:GetFlag(flag: string): any
	return self.Flags[flag]
end

--- Auto-load: which named config (if any) is applied automatically on launch.
function Library:GetAutoLoad(): string?
	if not HasFileSystem then return nil end
	local p = Folders.Configs .. "/autoload.txt"
	if isfile(p) then
		local name = readfile(p)
		if name ~= "" and isfile(Folders.Configs .. "/" .. name .. ".json") then return name end
	end
	return nil
end

--- Set (or clear, with nil/"None") the config that auto-loads on launch.
function Library:SetAutoLoad(name: string?)
	if not HasFileSystem then return end
	local p = Folders.Configs .. "/autoload.txt"
	if name and name ~= "" and name ~= "None" then
		pcall(writefile, p, name)
	elseif isfile(p) and delfile then
		pcall(delfile, p)
	end
end

function Library:SafeCall(fn, ...): boolean
	if type(fn) ~= "function" then return false end
	local ok, err = pcall(fn, ...)
	if not ok then warn("[VibeUI] callback error: " .. tostring(err)) end
	return ok
end

function Library:GetConfig(): string
	local out = {}
	for flag, value in self.Flags do
		if type(value) == "table" and value.Key then            -- keybind
			out[flag] = { Key = tostring(value.Key), Mode = value.Mode, Toggled = value.Toggled }
		elseif type(value) == "table" and value.Color then       -- colorpicker
			out[flag] = { Color = value.Color, Alpha = value.Alpha }
		else
			out[flag] = value
		end
	end
	-- persist the primary window's position (restored on load)
	local w = self._windows[1]
	if w and w._root then
		local p = w._root.Position
		out.__WindowPos = { p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset }
	end
	return HttpService:JSONEncode(out)
end

function Library:LoadConfig(json: string): (boolean, string?)
	local ok, decoded = pcall(HttpService.JSONDecode, HttpService, json)
	if not ok then return false, "invalid json" end
	local ok2, err = pcall(function()
		-- restore the window position first
		local wp = decoded.__WindowPos
		local w = self._windows[1]
		if type(wp) == "table" and w and w._root then
			w._root.Position = UDim2.new(wp[1], wp[2], wp[3], wp[4])
		end
		for flag, value in decoded do
			if flag == "__WindowPos" then continue end
			local setter = self._setters[flag]
			if not setter then continue end
			if type(value) == "table" and value.Key then
				setter(value)
			elseif type(value) == "table" and value.Color then
				setter(value.Color, value.Alpha)
			else
				setter(value)
			end
		end
	end)
	return ok2, err
end

function Library:ListConfigs(): { string }
	local list = {}
	if not HasFileSystem then return list end
	for _, path in listfiles(Folders.Configs) do
		local name = path:match("([^/\\]+)%.json$")
		if name then table.insert(list, name) end
	end
	return list
end

function Library:SaveConfig(name: string): boolean
	if not HasFileSystem or name == "" then return false end
	return pcall(writefile, Folders.Configs .. "/" .. name .. ".json", self:GetConfig())
end

function Library:DeleteConfig(name: string): boolean
	if not HasFileSystem or not delfile then return false end -- delfile isn't in HasFileSystem's check
	local path = Folders.Configs .. "/" .. name .. ".json"
	if isfile(path) then
		local ok = pcall(delfile, path)
		return ok and not isfile(path) -- confirm it actually went
	end
	return false
end

function Library:ReadConfig(name: string): string?
	if not HasFileSystem then return nil end
	local path = Folders.Configs .. "/" .. name .. ".json"
	if isfile(path) then return readfile(path) end
	return nil
end

--==============================================================================
-- Components
--==============================================================================

local Components = {}

-- A reusable bordered element button skin (Element bg + gradient + outline)
local function ElementSkin(parent, height)
	local btn = Create("TextButton", {
		Parent = parent, Text = "", AutoButtonColor = false,
		Size = UDim2.new(1, 0, 0, height),
		BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2,
		BackgroundColor3 = Color3.fromRGB(30, 36, 31),
		ThemeTag = { BackgroundColor3 = "Element", BorderColor3 = "Border" },
	})
	Create("UIGradient", {
		Parent = btn, Rotation = -165,
		Color = ColorSequence.new(Color3.fromRGB(255,255,255), Color3.fromRGB(208,208,208)),
		-- declares it only depends on the Gradient key, so Set("Accent") etc. skips it
		ThemeTag = { Color = Theme.Fn({ "Gradient" }, function()
			return ColorSequence.new(Color3.fromRGB(255,255,255), Theme.Values.Gradient)
		end) },
	})
	local stroke = Stroke(btn, "Outline")
	Corner(btn)
	return btn, stroke
end

----------------------------------------------------------------- InfoMarker ---
local MARKER_TYPES = {
	info    = { color = function() return Color3.fromRGB(110, 170, 245) end, glyph = "i" },
	tip     = { color = function() return Color3.fromRGB(120, 230, 150) end, glyph = "i" },
	warning = { color = function() return Color3.fromRGB(245, 170, 90) end,  glyph = "!" },
	error   = { color = function() return Color3.fromRGB(245, 110, 110) end, glyph = "!" },
}

-- A circular i / ! marker that shows a tooltip on hover (tips, warnings…).
function Components.InfoMarker(parent, text: string, kind: string?, maid)
	local data = MARKER_TYPES[kind or "info"] or MARKER_TYPES.info
	local marker = Create("TextButton", { Parent = parent, Text = "", AutoButtonColor = false,
		Size = UDim2.fromOffset(16, 16), BorderSizePixel = 0, BackgroundColor3 = data.color() })
	Create("UICorner", { Parent = marker, CornerRadius = UDim.new(1, 0) })
	Create("UIStroke", { Parent = marker, Thickness = 1, Transparency = 0.4,
		Color = Color3.fromRGB(0, 0, 0), ThemeTag = { Color = "Text Stroke" } })
	Create("TextLabel", { Parent = marker, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
		FontFace = Font.fromEnum(Enum.Font.GothamBold), Text = data.glyph, TextSize = 12,
		TextYAlignment = Enum.TextYAlignment.Center, TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Color3.fromRGB(14, 17, 15), ThemeTag = { TextColor3 = "Background" } })
	if text and text ~= "" then Tooltip.Bind(marker, text, maid, kind or "info") end
	return marker
end

--------------------------------------------------------------------- Toggle ---
function Components.Toggle(data)
	local maid = data.Maid
	local self = { Value = false, Flag = data.Flag }

	-- flex row: checkbox + name (fills + wraps) + sub-elements (natural width),
	-- grows vertically and never overlaps at any width
	local row = Create("TextButton", {
		Parent = data.Parent, Text = "", AutoButtonColor = false,
		Size = UDim2.new(1, 0, 0, 15), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, BorderSizePixel = 0,
	})
	Create("UIListLayout", { Parent = row, FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Top, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })

	local box = Create("Frame", {
		Parent = row, LayoutOrder = 0,
		Size = UDim2.fromOffset(14, 14), BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2,
		BackgroundColor3 = Color3.fromRGB(30, 36, 31),
		ThemeTag = { BackgroundColor3 = "Element", BorderColor3 = "Border" },
	})
	Stroke(box, "Outline")
	Corner(box, 3)
	local check = Create("ImageLabel", {
		Parent = box, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 2, 1, 2), BackgroundTransparency = 1, ImageTransparency = 1,
		ScaleType = Enum.ScaleType.Fit, Image = "rbxassetid://108016671469439",
		ImageColor3 = Color3.fromRGB(0, 0, 0),
	})

	-- name fills remaining width and wraps in it
	local text = MakeText(row, data.Name or "Toggle", {
		LayoutOrder = 1, Size = UDim2.new(0, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
	})
	Create("UIFlexItem", { Parent = text, FlexMode = Enum.UIFlexMode.Fill })

	-- sub-elements (colorpicker/keybind) take natural width to the right of the name
	local sub = Create("Frame", {
		Parent = row, BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2, Size = UDim2.new(0, 0, 0, 15),
	})
	Create("UIListLayout", { Parent = sub, FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder })

	function self:Get() return self.Value end
	function self:SetText(t) text.Text = tostring(t) end
	function self:SetVisibility(b) row.Visible = b end

	function self:Set(value: boolean)
		self.Value = value and true or false
		Library.Flags[self.Flag] = self.Value
		if self.Value then
			Theme.Retag(box, { BackgroundColor3 = "Accent" })
			Tween.To(box, { BackgroundColor3 = Theme.Values.Accent })
			Tween.To(check, { ImageTransparency = 0, Size = UDim2.new(1, 2, 1, 2) },
				Tween.Info(nil, Enum.EasingStyle.Back))
		else
			Theme.Retag(box, { BackgroundColor3 = "Element" })
			Tween.To(box, { BackgroundColor3 = Theme.Values.Element })
			Tween.To(check, { ImageTransparency = 1, Size = UDim2.fromOffset(0, 0) },
				Tween.Info(nil, Enum.EasingStyle.Back))
		end
		-- keep the fade snapshot in sync so a tab switch (which fades the page)
		-- restores the tick state instead of a blank box
		Tween.SetShown(check, "ImageTransparency", self.Value and 0 or 1)
		if data.Callback then Library:SafeCall(data.Callback, self.Value) end
	end

	maid:GiveTask(row.MouseButton1Click:Connect(function() self:Set(not self.Value) end))
	maid:GiveTask(row.MouseEnter:Connect(function()
		if not self.Value then
			Theme.Retag(box, { BackgroundColor3 = "Hovered Element" })
			Tween.To(box, { BackgroundColor3 = Theme.Values["Hovered Element"] })
		end
	end))
	maid:GiveTask(row.MouseLeave:Connect(function()
		if not self.Value then
			Theme.Retag(box, { BackgroundColor3 = "Element" })
			Tween.To(box, { BackgroundColor3 = Theme.Values.Element })
		end
	end))

	self._sub = sub
	self:Set(data.Default and true or false)
	Library._setters[self.Flag] = function(v) self:Set(v) end
	if data.Tooltip then Tooltip.Bind(row, data.Tooltip, maid) end
	return self
end

--------------------------------------------------------------------- Button ---
function Components.Button(data)
	local maid = data.Maid
	local self = {}
	local row = Create("Frame", {
		Parent = data.Parent, BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
	})
	Create("UIListLayout", { Parent = row, FillDirection = Enum.FillDirection.Horizontal,
		HorizontalFlex = Enum.UIFlexAlignment.Fill, Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder })

	function self:Add(name: string, callback)
		local btn = ElementSkin(row, 20)
		btn.ClipsDescendants = true
		-- truncate long labels within the button instead of spilling into neighbours
		local label = MakeText(btn, name, { Size = UDim2.new(1, -8, 1, 0), Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5), TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd })
		if #name > 14 then Tooltip.Bind(btn, name, maid) end -- full text on hover when likely truncated
		local sub = { Button = btn, Label = label }
		function sub:Press()
			Theme.Retag(btn, { BackgroundColor3 = "Accent" })
			Tween.To(btn, { BackgroundColor3 = Theme.Values.Accent })
			Library:SafeCall(callback)
			task.delay(0.12, function()
				Theme.Retag(btn, { BackgroundColor3 = "Element" })
				Tween.To(btn, { BackgroundColor3 = Theme.Values.Element })
			end)
		end
		maid:GiveTask(btn.MouseButton1Click:Connect(function() sub:Press() end))
		maid:GiveTask(btn.MouseEnter:Connect(function()
			Theme.Retag(btn, { BackgroundColor3 = "Hovered Element" })
			Tween.To(btn, { BackgroundColor3 = Theme.Values["Hovered Element"] })
		end))
		maid:GiveTask(btn.MouseLeave:Connect(function()
			Theme.Retag(btn, { BackgroundColor3 = "Element" })
			Tween.To(btn, { BackgroundColor3 = Theme.Values.Element })
		end))
		return sub
	end

	function self:SetVisibility(b) row.Visible = b end
	return self
end

--------------------------------------------------------------------- Slider ---
function Components.Slider(data)
	local maid = data.Maid
	local self = { Value = data.Min or 0, Flag = data.Flag }
	local minV, maxV = data.Min or 0, data.Max or 100
	-- "Decimals" is the rounding STEP (1 = integers, 0.1 = tenths). When it isn't
	-- given (or is invalid — 0/negative would make 1/decimals = inf → NaN), pick a
	-- step fine enough for the range so a sub-integer range like 0–1 doesn't round
	-- every value to 0/1. Big ranges (e.g. FOV 1–500) still default to integers.
	local decimals = data.Decimals
	if type(decimals) ~= "number" or decimals <= 0 then
		local range = math.abs(maxV - minV)
		decimals = (range <= 2 and 0.01) or (range <= 20 and 0.1) or 1
	end
	local suffix = data.Suffix or ""

	local container = Create("Frame", { Parent = data.Parent, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 28), BorderSizePixel = 0 })
	MakeText(container, data.Name or "Slider", { Size = UDim2.new(1, -54, 0, 15),
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	-- editable value shown in a clear little input box (click to type a number)
	local valueBox = Create("Frame", { Parent = container, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, -1), Size = UDim2.new(0, 34, 0, 16), AutomaticSize = Enum.AutomaticSize.X,
		BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(30, 36, 31), BackgroundTransparency = 0.35,
		ThemeTag = { BackgroundColor3 = "Element" } })
	Corner(valueBox, 3)
	local vstroke = Stroke(valueBox, "Outline")
	Create("UIPadding", { Parent = valueBox, PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) })
	local valueText = Create("TextBox", { Parent = valueBox, FontFace = GetFont(), TextSize = 13,
		Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1,
		Text = "", ClearTextOnFocus = false, TextColor3 = Color3.fromRGB(235, 235, 235),
		TextXAlignment = Enum.TextXAlignment.Center, ThemeTag = { TextColor3 = "Text" } })
	TextStroke(valueText)
	FocusHighlight(valueText, vstroke, maid)

	local bar = Create("TextButton", { Parent = container, Text = "", AutoButtonColor = false,
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 10), BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2,
		BackgroundColor3 = Color3.fromRGB(30, 36, 31),
		ThemeTag = { BackgroundColor3 = "Element", BorderColor3 = "Border" } })
	Stroke(bar, "Outline")
	Corner(bar)
	local fill = Create("Frame", { Parent = bar, Size = UDim2.fromScale(0.5, 1), BorderSizePixel = 0,
		BackgroundColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { BackgroundColor3 = "Accent" } })
	addGlow(fill) -- neon glow that tracks the fill width

	function self:Get() return self.Value end
	function self:SetVisibility(b) container.Visible = b end

	-- decimal places to display, derived from the step (0.01 -> 2, 0.1 -> 1, 1 -> 0)
	local places = math.max(0, -math.floor(math.log(decimals, 10) + 0.0001))
	function self:Set(value: number)
		local mult = 1 / decimals
		-- round to the step THEN re-clamp (rounding can push a value past a bound
		-- when the range isn't a whole multiple of the step)
		value = math.clamp(math.floor(math.clamp(value, minV, maxV) * mult + 0.5) / mult, minV, maxV)
		self.Value = value
		Library.Flags[self.Flag] = value
		local span = maxV - minV
		local alpha = span ~= 0 and (value - minV) / span or 0 -- guard Min == Max (0/0 = NaN)
		Tween.To(fill, { Size = UDim2.new(alpha, 0, 1, 0) },
			Tween.Info(nil, Enum.EasingStyle.Quart))
		-- format to the step's decimal places to avoid binary-float artifacts
		valueText.Text = string.format("%." .. places .. "f", value) .. suffix
		if data.Callback then Library:SafeCall(data.Callback, value) end
	end

	function self:SetRange(minimum,maximum)
		assert(type(minimum)=="number" and type(maximum)=="number" and maximum>=minimum,"Invalid slider range")
		minV,maxV=minimum,maximum
		self:Set(self.Value)
	end
	function self:GetRange()return minV,maxV end

	-- typed input: parse the first number from the text on commit (ignores the
	-- suffix), else revert to the current value
	maid:GiveTask(valueText.FocusLost:Connect(function()
		local n = tonumber(valueText.Text) or tonumber(valueText.Text:match("%-?%d+%.?%d*"))
		self:Set(n or self.Value)
	end))

	local function setFrom(input)
		local w = bar.AbsoluteSize.X
		if w <= 0 then return end -- not laid out yet; avoid div-by-zero
		local rel = (InputPos(input).X - bar.AbsolutePosition.X) / w
		self:Set(minV + (maxV - minV) * math.clamp(rel, 0, 1))
	end
	-- subscribe to pointer-move ONLY while dragging (no permanent per-slider listener)
	local stopMove
	maid:GiveTask(function() if stopMove then stopMove() end end)
	maid:GiveTask(bar.InputBegan:Connect(function(input)
		if Input.isPrimary(input) then
			setFrom(input)
			if stopMove then stopMove() end
			stopMove = Input.On("Changed", function(inp) if Input.isMove(inp) then setFrom(inp) end end)
			local conn
			conn = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					if stopMove then stopMove(); stopMove = nil end
					conn:Disconnect()
				end
			end)
		end
	end))
	-- scroll the wheel over the bar to nudge by one step
	maid:GiveTask(bar.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			self:Set(self.Value + input.Position.Z * decimals)
		end
	end))
	maid:GiveTask(container.MouseEnter:Connect(function()
		Theme.Retag(bar, { BackgroundColor3 = "Hovered Element" })
		Tween.To(bar, { BackgroundColor3 = Theme.Values["Hovered Element"] })
	end))
	maid:GiveTask(container.MouseLeave:Connect(function()
		Theme.Retag(bar, { BackgroundColor3 = "Element" })
		Tween.To(bar, { BackgroundColor3 = Theme.Values.Element })
	end))

	self:Set(data.Default or minV)
	Library._setters[self.Flag] = function(v) self:Set(v) end
	if data.Tooltip then Tooltip.Bind(container, data.Tooltip, maid) end
	return self
end

---------------------------------------------------------------------- Label ---
function Components.Label(data)
	local maid = data.Maid
	local self = {}
	-- flex row: the text fills the remaining width (and wraps in it) while the
	-- sub-element (colorpicker/keybind/etc.) takes its natural width — so the two
	-- never overlap no matter how narrow the column gets.
	local container = Create("Frame", { Parent = data.Parent, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0 })
	Create("UIListLayout", { Parent = container, FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Top, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })

	local text = MakeText(container, data.Name or "Label", { LayoutOrder = 0,
		Size = UDim2.new(0, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top })
	Create("UIFlexItem", { Parent = text, FlexMode = Enum.UIFlexMode.Fill }) -- text fills leftover width

	-- sub-element column (natural width); sits to the right of the text
	local sub = Create("Frame", { Parent = container, BackgroundTransparency = 1, LayoutOrder = 1,
		AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 0, 18) })
	Create("UIListLayout", { Parent = sub, FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder })

	function self:SetText(t) text.Text = tostring(t) end
	function self:SetVisibility(b) container.Visible = b end
	self._sub = sub
	if data.Tooltip then Tooltip.Bind(container, data.Tooltip, maid) end
	return self
end

------------------------------------------------------------------ Paragraph ---
function Components.Paragraph(data)
	local self = {}
	local container = Create("Frame", { Parent = data.Parent, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0 })
	Create("UIListLayout", { Parent = container, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder })
	MakeText(container, data.Name or "Title", { Size = UDim2.new(1, 0, 0, 15),
		TextXAlignment = Enum.TextXAlignment.Left })
	local body = MakeText(container, data.Content or "", { Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(185, 185, 185), ThemeTag = { TextColor3 = "Placeholder Text" } })
	function self:SetText(t) body.Text = tostring(t) end
	function self:SetVisibility(b) container.Visible = b end
	return self
end

-------------------------------------------------------------------- Divider ---
function Components.Divider(data)
	local container = Create("Frame", { Parent = data.Parent, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 8), BorderSizePixel = 0 })
	Create("Frame", { Parent = container, AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0,
		BackgroundColor3 = Color3.fromRGB(42, 49, 45), ThemeTag = { BackgroundColor3 = "Outline" } })
	return { SetVisibility = function(_, b) container.Visible = b end }
end

----------------------------------------------------------------------- Image ---
-- data: { Image (id / rbxassetid:// / rbxasset:// / url), Size (UDim2), ScaleType, Rounded }
function Components.Image(data)
	local h = (data.Size and data.Size.Y.Offset > 0) and data.Size.Y.Offset or 80
	local container = Create("Frame", { Parent = data.Parent, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, h), BorderSizePixel = 0 })
	local img = Create("ImageLabel", { Parent = container, BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = data.Size or UDim2.new(1, 0, 1, 0), Image = AssetUrl(data.Image),
		ScaleType = data.ScaleType or Enum.ScaleType.Fit })
	if data.Rounded then Corner(img, data.Rounded == true and 6 or data.Rounded) end
	if data.Tooltip then Tooltip.Bind(img, data.Tooltip, data.Maid) end
	return {
		SetImage = function(_, v) img.Image = AssetUrl(v) end,
		SetVisibility = function(_, b) container.Visible = b end,
		Instance = img,
	}
end

------------------------------------------------------------------------ Link ---
-- data: { Text, Url } — a button that copies the URL to the clipboard (Discord / credits)
function Components.Link(data)
	local btn = ElementSkin(data.Parent, 26)
	MakeText(btn, data.Text or "Open link", { Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Color3.fromRGB(202, 243, 255),
		ThemeTag = { TextColor3 = "Accent" } })
	if data.Maid then
		data.Maid:GiveTask(btn.MouseButton1Click:Connect(function()
			if data.Url and data.Url ~= "" and setclipboard then pcall(setclipboard, data.Url) end
			Library:Notification({ Title = data.Text or "Link", Description = "Copied to clipboard.", Type = "info", Duration = 3 })
			if data.Callback then Library:SafeCall(data.Callback) end
		end))
	end
	return { SetVisibility = function(_, b) btn.Visible = b end, Instance = btn }
end

-------------------------------------------------------------------- Viewport ---
-- Renders a player's/user's 3D character in a ViewportFrame (great for ESP /
-- inspection). data: { Player, UserId, Size (UDim2), Rotate (bool, default true) }.
-- Handle: :SetPlayer(p) :SetUserId(id) :SetModel(m) :SetRotating(b) :SetVisibility(b) :Clear().
function Components.Viewport(data)
	local maid = data.Maid
	local container = Create("Frame", { Parent = data.Parent, BorderSizePixel = 2,
		Size = data.Size or UDim2.new(1, 0, 0, 150), BackgroundColor3 = Color3.fromRGB(20, 24, 21),
		BorderColor3 = Color3.fromRGB(12, 12, 12), ThemeTag = { BackgroundColor3 = "Inline", BorderColor3 = "Border" } })
	Stroke(container, "Outline"); Corner(container, 4)
	local vp = Create("ViewportFrame", { Parent = container, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(190, 190, 190), LightColor = Color3.fromRGB(255, 255, 255),
		LightDirection = Vector3.new(-0.4, -1, -0.6) })
	local world = Instance.new("WorldModel"); world.Parent = vp
	local cam = Instance.new("Camera"); cam.Parent = vp; vp.CurrentCamera = cam

	local self = { Instance = vp }
	local current, spinConn, angle = nil, nil, 0

	local function stopSpin() if spinConn then spinConn:Disconnect(); spinConn = nil end end
	maid:GiveTask(stopSpin)

	local function frame()
		if not current then return end
		current:PivotTo(CFrame.new()) -- centre at origin
		local _, size = current:GetBoundingBox()
		local dist = math.max(size.X, size.Y, size.Z) * 1.6 + 2
		cam.CFrame = CFrame.lookAt(Vector3.new(0, 0, dist), Vector3.new(0, 0, 0))
	end

	function self:Clear() if current then current:Destroy(); current = nil end end
	function self:SetModel(model)
		self:Clear()
		if not model then return end
		-- strip scripts so a cloned character can't error inside the viewport
		for _, d in model:GetDescendants() do
			if d:IsA("BaseScript") then d:Destroy() end
		end
		current = model
		model.Parent = world
		frame()
		if data.Rotate ~= false then self:SetRotating(true) end
	end
	-- Player characters are Archivable=false (so :Clone() returns nil); render a
	-- clean avatar from the UserId instead. Pass a cloneable Model to :SetModel for
	-- a live-pose render (make it Archivable yourself first).
	function self:SetPlayer(player)
		if player and player.UserId then self:SetUserId(player.UserId) end
	end
	function self:SetUserId(userId)
		task.spawn(function()
			local ok, model = pcall(function()
				return (Players :: any):CreateHumanoidModelFromUserId(userId)
			end)
			if ok and model then self:SetModel(model) end
		end)
	end
	function self:SetRotating(on)
		stopSpin()
		if on then
			spinConn = RunService.RenderStepped:Connect(function(dt)
				if not current or not current.Parent or not container.Visible then return end
				keepCapability()
				angle += dt * 0.7
				current:PivotTo(CFrame.new() * CFrame.Angles(0, angle, 0))
			end)
			-- no per-call GiveTask: stopSpin (given to the maid once at construction) closes
			-- over spinConn and disconnects whatever is live at clean time — avoids leaking a
			-- dead connection into the window maid on every SetModel/SetPlayer refresh
		end
	end
	function self:SetVisibility(b) container.Visible = b end

	if data.Player then self:SetPlayer(data.Player)
	elseif data.UserId then self:SetUserId(data.UserId) end
	return self
end

-------------------------------------------------------------------- Textbox ---
function Components.Textbox(data)
	local maid = data.Maid
	local self = { Value = "", Flag = data.Flag }
	local container = Create("Frame", { Parent = data.Parent, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40), BorderSizePixel = 0 })
	MakeText(container, data.Name or "Textbox", { Size = UDim2.new(1, 0, 0, 15),
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	local bg, bgStroke = ElementSkin(container, 20)
	bg.AnchorPoint = Vector2.new(0, 1)
	bg.Position = UDim2.new(0, 0, 1, 0)
	local input = Create("TextBox", { Parent = bg, FontFace = GetFont(), TextSize = 13,
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ClearTextOnFocus = false,
		Text = "", TextColor3 = Color3.fromRGB(235, 235, 235), TextXAlignment = Enum.TextXAlignment.Left,
		PlaceholderColor3 = Color3.fromRGB(185, 185, 185), PlaceholderText = data.Placeholder or "...",
		ClipsDescendants = true, BorderSizePixel = 0,
		ThemeTag = { TextColor3 = "Text", PlaceholderColor3 = "Placeholder Text" } })
	TextStroke(input)
	Create("UIPadding", { Parent = input, PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) })
	FocusHighlight(input, bgStroke, maid)

	function self:Get() return self.Value end
	function self:GetText() return input.Text end
	function self:SetVisibility(b) container.Visible = b end

	local settingText = false
	-- `rewrite` = also overwrite the box text (programmatic / commit); live typing
	-- passes false so partial numeric input ("-", ".", "-5") isn't clobbered.
	local function commit(value, rewrite)
		if data.Numeric then
			local n = tonumber(value)
			if n then value = n
			elseif rewrite then value = self.Value -- commit of junk → revert
			else return end                        -- live partial input → keep typing
		end
		self.Value = value
		Library.Flags[self.Flag] = value
		if rewrite then settingText = true; input.Text = tostring(value); settingText = false end
		if data.Callback then Library:SafeCall(data.Callback, value) end
	end
	function self:Set(value) commit(value, true) end

	if data.Finished then
		maid:GiveTask(input.FocusLost:Connect(function(enter)
			if enter then commit(input.Text, true) end -- normalise the box on commit
		end))
	else
		maid:GiveTask(input:GetPropertyChangedSignal("Text"):Connect(function()
			if not settingText then commit(input.Text, false) end -- live: don't rewrite the box
		end))
	end

	if data.Default then self:Set(data.Default) end
	Library._setters[self.Flag] = function(v) self:Set(v) end
	if data.Tooltip then Tooltip.Bind(container, data.Tooltip, maid) end
	return self
end

------------------------------------------------------------------- Dropdown ---
-- Unified dropdown: single/multi + optional inline search.
function Components.Dropdown(data)
	local maid = data.Maid
	local self = { Flag = data.Flag, Value = data.Multi and {} or nil, Options = {}, IsOpen = false, ItemTooltips = data.ItemTooltips or {} }

	local container = Create("Frame", { Parent = data.Parent, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40), BorderSizePixel = 0 })
	MakeText(container, data.Name or "Dropdown", { Size = UDim2.new(1, 0, 0, 15),
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	local box = ElementSkin(container, 20)
	box.AnchorPoint = Vector2.new(0, 1)
	box.Position = UDim2.new(0, 0, 1, 0)
	local valueText = MakeText(box, "--", { AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.new(1, -28, 0, 15),
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	-- chevron points down when closed (asset's natural orientation is right → +90)
	local icon = Create("ImageLabel", { Parent = box, AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -5, 0.5, 0), Size = UDim2.fromOffset(14, 14), BackgroundTransparency = 1,
		Rotation = 90, ScaleType = Enum.ScaleType.Fit, Image = "rbxassetid://113229176886493",
		ImageColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { ImageColor3 = "Accent" } })

	local popup = CreatePopup(box, maid)
	Create("UIPadding", { Parent = popup.Frame, PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4),
		PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) })
	Create("UIListLayout", { Parent = popup.Frame, Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder })

	local searchInput
	if data.Search then
		local searchBg = Create("Frame", { Parent = popup.Frame, BackgroundColor3 = Theme.Values.Element,
			Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 0, BorderSizePixel = 0,
			ZIndex = popup.Frame.ZIndex + 1, ThemeTag = { BackgroundColor3 = "Element" } })
		Corner(searchBg, 3)
		searchInput = Create("TextBox", { Parent = searchBg, FontFace = GetFont(), TextSize = 13,
			Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0),
			BackgroundTransparency = 1, Text = "", ClearTextOnFocus = false, ZIndex = searchBg.ZIndex + 1,
			TextColor3 = Color3.fromRGB(235, 235, 235), TextXAlignment = Enum.TextXAlignment.Left,
			PlaceholderText = "Search", PlaceholderColor3 = Color3.fromRGB(185, 185, 185), BorderSizePixel = 0,
			ThemeTag = { TextColor3 = "Text", PlaceholderColor3 = "Placeholder Text" } })
	end

	-- multi-select: a Select-all / Clear header
	if data.Multi then
		local ac = Create("Frame", { Parent = popup.Frame, BackgroundTransparency = 1, LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 18) })
		Create("UIListLayout", { Parent = ac, FillDirection = Enum.FillDirection.Horizontal,
			HorizontalFlex = Enum.UIFlexAlignment.Fill, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder })
		local function mini(text, cb)
			local b = Create("TextButton", { Parent = ac, Text = text, FontFace = GetFont(), TextSize = 12,
				AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0), ZIndex = 51,
				TextColor3 = Color3.fromRGB(202, 243, 255), BackgroundColor3 = Color3.fromRGB(30, 36, 31),
				BackgroundTransparency = 0.4, ThemeTag = { TextColor3 = "Accent", BackgroundColor3 = "Element" } })
			Corner(b, 3)
			maid:GiveTask(b.MouseButton1Click:Connect(cb))
		end
		mini("Select all", function()
			local all = {}
			for name in self.Options do all[#all + 1] = name end
			self:Set(all)
		end)
		mini("Clear", function() self:Set({}) end)
	end

	-- options live in a scrolling list: grows to fit, but caps at MaxHeight and
	-- scrolls for very long dropdowns (compact rows so more fit on screen)
	local MAX_LIST_H = data.MaxHeight or 200
	local list = Create("ScrollingFrame", { Parent = popup.Frame, BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(), ScrollBarThickness = 4, ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarImageColor3 = Color3.fromRGB(202, 243, 255), LayoutOrder = 2, ZIndex = 51,
		ThemeTag = { ScrollBarImageColor3 = "Accent" } })
	local listLayout = Create("UIListLayout", { Parent = list, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder })
	Create("UIPadding", { Parent = list, PaddingRight = UDim.new(0, 4) }) -- room for the scrollbar
	-- height = content, capped at MAX_LIST_H (scrolls beyond that)
	maid:GiveTask(listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		keepCapability()
		list.Size = UDim2.new(1, 0, 0, math.min(listLayout.AbsoluteContentSize.Y, MAX_LIST_H))
	end))

	local function refreshText()
		if data.Multi then
			valueText.Text = (#self.Value > 0) and table.concat(self.Value, ", ") or "--"
		else
			valueText.Text = self.Value or "--"
		end
		-- Carry the chosen item's tone onto the closed box too, so the current pick reads
		-- at a glance without opening the list. Multi can mix tones, so it stays on theme.
		-- Note: valueText keeps its Text ThemeTag, so a theme CHANGE repaints this until
		-- the next Set. Deliberate — dropping the tag would leave it unthemed for every
		-- caller that passes no ItemColors at all, which is all of them but one.
		if data.ItemColors then
			local tint = (not data.Multi) and self.Value and data.ItemColors[self.Value] or nil
			valueText.TextColor3 = tint or Theme.Values.Text
			valueText.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			valueText.TextStrokeTransparency = tint and 0.5 or 1
		end
	end

	function self:Get() return self.Value end
	function self:SetVisibility(b) container.Visible = b end
	-- keep the wrapper's IsOpen + chevron in sync even when the popup is closed
	-- externally (CloseAllPopups / outside-click), so the next box click isn't wasted
	popup.OnStateChanged = function(open)
		self.IsOpen = open
		Tween.To(icon, { Rotation = open and 270 or 90 }) -- down (closed) ↔ up (open)
	end
	function self:SetOpen(b)
		popup:SetOpen(b)
	end

	local function toggleOption(opt, active)
		opt.Selected = active
		-- A tinted row keeps its own colour in BOTH states and is never re-tagged: a
		-- Retag re-attaches theme tracking and the next theme change would repaint it.
		-- Selection still reads clearly from the ✓ and the lit background.
		if opt.Tint then
			Tween.To(opt.Button, { TextColor3 = opt.Tint, BackgroundTransparency = active and 0.88 or 1 })
			if opt.Indicator then
				opt.Indicator.Text = active and "✓" or (data.Multi and "×" or "")
				opt.Indicator.TextColor3 = active and Color3.fromRGB(120, 230, 150) or Color3.fromRGB(235, 90, 90)
				opt.Indicator.TextTransparency = (active or data.Multi) and (active and 0 or 0.15) or 1
			end
			return
		end
		if active then
			Theme.Retag(opt.Button, { TextColor3 = "Accent" })
			Tween.To(opt.Button, { TextColor3 = Theme.Values.Accent, BackgroundTransparency = 0.88 })
			if opt.Indicator then
				opt.Indicator.Text = "✓"
				opt.Indicator.TextColor3 = Color3.fromRGB(120, 230, 150)
				opt.Indicator.TextTransparency = 0
			end
		else
			Theme.Retag(opt.Button, { TextColor3 = "Text" })
			Tween.To(opt.Button, { TextColor3 = Theme.Values.Text, BackgroundTransparency = 1 })
			if opt.Indicator then
				-- show a red × only for multi-select (where exclusion is meaningful)
				opt.Indicator.Text = data.Multi and "×" or ""
				opt.Indicator.TextColor3 = Color3.fromRGB(235, 90, 90)
				opt.Indicator.TextTransparency = data.Multi and 0.15 or 1
			end
		end
	end

	function self:Set(option)
		if data.Multi then
			if type(option) ~= "table" then return end
			self.Value = table.clone(option) -- copy so option clicks don't mutate the caller's table
			for _, opt in self.Options do opt.Selected = false; toggleOption(opt, false) end
			for _, name in option do
				local opt = self.Options[name]
				if opt then opt.Selected = true; toggleOption(opt, true) end
			end
		else
			if option ~= nil and not self.Options[option] then return end
			self.Value = option
			for name, o in self.Options do
				o.Selected = (name == option)
				toggleOption(o, o.Selected)
			end
		end
		Library.Flags[self.Flag] = self.Value
		refreshText()
		if data.Callback then Library:SafeCall(data.Callback, self.Value) end
	end

	function self:Add(name: string)
		-- Optional per-item styling, so a caller can mirror a palette the player already
		-- knows from the game itself (a rarity ladder, a team colour) instead of a list of
		-- identical grey rows. Both are opt-in: with neither set this is byte-for-byte the
		-- old behaviour, which matters because every game shares this library.
		--   data.ItemColors    = { [name] = Color3 }
		--   data.ItemGradients = { [name] = ColorSequence }  -- shimmer for the top tiers
		-- A tinted row must NOT carry the TextColor3 ThemeTag: Theme.Retag would repaint it
		-- on the next theme change and the colour would silently disappear.
		local tint = data.ItemColors and data.ItemColors[name]
		local grad = data.ItemGradients and data.ItemGradients[name]
		-- A UIGradient MULTIPLIES the text colour, so a gradient row must stay near-white
		-- or the tint is applied twice and the result comes out muddy. The gradient is
		-- already carrying the colour in that case.
		local paint = grad and Color3.fromRGB(255, 255, 255) or tint
		local tag = paint and { BackgroundColor3 = "Hovered Element" }
			or { TextColor3 = "Text", BackgroundColor3 = "Hovered Element" }
		local btn = Create("TextButton", { Parent = list, FontFace = GetFont(), TextSize = 13,
			Text = name, AutoButtonColor = false, BackgroundTransparency = 1, BorderSizePixel = 0,
			TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 20), ZIndex = 51,
			TextTruncate = Enum.TextTruncate.AtEnd, ClipsDescendants = true,
			TextColor3 = paint or Color3.fromRGB(235, 235, 235), BackgroundColor3 = Color3.fromRGB(37, 42, 45),
			ThemeTag = tag })
		if tint then
			-- saturated tones sit on a mid-grey row; a dark stroke keeps them legible
			-- and reads as the glow the game puts behind its own rarity text
			btn.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			btn.TextStrokeTransparency = 0.5
			btn.FontFace = Font.fromEnum(Enum.Font.GothamBold)
		end
		-- UIGradient tints the text while the row background is transparent, and the
		-- background too once hovered — so the hover picks up the same shimmer for free
		if grad then Create("UIGradient", { Parent = btn, Color = grad }) end
		Create("UIPadding", { Parent = btn, PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 24) })
		Tooltip.Bind(btn,self.ItemTooltips[name] or name,maid)
		Corner(btn, 3)
		-- selected/unselected indicator: green ✓ when picked, red × when not (multi)
		local indicator = Create("TextLabel", { Parent = btn, BackgroundTransparency = 1, ZIndex = 52,
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(14, 14),
			FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 13, Text = "", TextColor3 = Color3.fromRGB(245, 110, 110) })
		-- Tint is carried on the option so toggleOption can honour it. Without this the
		-- initial unselected pass repaints every row to the theme text colour and the
		-- palette vanishes the instant the list is built.
		local opt = { Button = btn, Name = name, Selected = false, Indicator = indicator, Tint = paint }
		maid:GiveTask(btn.MouseEnter:Connect(function()
			if not opt.Selected then Tween.To(btn, { BackgroundTransparency = 0.5 }) end
		end))
		maid:GiveTask(btn.MouseLeave:Connect(function()
			if not opt.Selected then Tween.To(btn, { BackgroundTransparency = 1 }) end
		end))
		maid:GiveTask(btn.MouseButton1Click:Connect(function()
			if data.Multi then
				local idx = table.find(self.Value, name)
				if idx then table.remove(self.Value, idx) else table.insert(self.Value, name) end
				opt.Selected = idx == nil
				toggleOption(opt, opt.Selected)
				Library.Flags[self.Flag] = self.Value
				refreshText()
				if data.Callback then Library:SafeCall(data.Callback, self.Value) end
			else
				if self.Value == name then
					self.Value = nil
					opt.Selected = false
					toggleOption(opt, false)
					Library.Flags[self.Flag] = nil
					refreshText()
					if data.Callback then Library:SafeCall(data.Callback, nil) end
				else
					self:Set(name)
				end
			end
		end))
		self.Options[name] = opt
		toggleOption(opt, false) -- initial indicator state (× for multi, none for single)
		return opt
	end

	function self:Remove(name)
		local opt = self.Options[name]
		if opt then opt.Button:Destroy(); self.Options[name] = nil end
	end

	function self:Refresh(list)
		for name in self.Options do self:Remove(name) end
		for _, v in list do self:Add(v) end
		-- drop selections that no longer exist, then re-sync the display + flag
		if data.Multi then
			local kept = {}
			for _, name in (self.Value or {}) do if self.Options[name] then kept[#kept + 1] = name end end
			self:Set(kept)
		elseif self.Value ~= nil then
			if self.Options[self.Value] then
				-- rebuilt rows start unselected; re-apply the highlight for the kept value
				for name, o in self.Options do o.Selected = (name == self.Value); toggleOption(o, o.Selected) end
			else
				self.Value = nil
				Library.Flags[self.Flag] = nil
				refreshText()
			end
		end
	end

	maid:GiveTask(box.MouseButton1Click:Connect(function() self:SetOpen(not self.IsOpen) end))
	maid:GiveTask(box.MouseEnter:Connect(function()
		Theme.Retag(box, { BackgroundColor3 = "Hovered Element" })
		Tween.To(box, { BackgroundColor3 = Theme.Values["Hovered Element"] })
	end))
	maid:GiveTask(box.MouseLeave:Connect(function()
		Theme.Retag(box, { BackgroundColor3 = "Element" })
		Tween.To(box, { BackgroundColor3 = Theme.Values.Element })
	end))

	if searchInput then
		maid:GiveTask(searchInput:GetPropertyChangedSignal("Text"):Connect(function()
			keepCapability()
			local q = searchInput.Text:lower()
			for name, opt in self.Options do
				opt.Button.Visible = q == "" or (name:lower():find(q, 1, true) ~= nil)
			end
		end))
	end

	for _, v in (data.Items or {}) do self:Add(v) end
	refreshText()
	if data.Default then self:Set(data.Default) end
	Library._setters[self.Flag] = function(v) self:Set(v) end
	if data.Tooltip then Tooltip.Bind(container, data.Tooltip, maid) end
	return self
end

----------------------------------------------------------------- Colorpicker ---
function Components.Colorpicker(data)
	local maid = data.Maid
	local self = {
		Flag = data.Flag, IsOpen = false,
		Hue = 0, Sat = 0, Val = 1, Alpha = data.Alpha or 0,
		Color = Color3.fromRGB(255, 255, 255), HexValue = "ffffff",
	}

	-- swatch button (placed inline, e.g. inside a Label/Toggle sub-element row)
	local swatch = Create("TextButton", { Parent = data.Parent, Text = "", AutoButtonColor = false,
		Size = UDim2.fromOffset(15, 15), BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2,
		BackgroundColor3 = Color3.fromRGB(255, 255, 255), ThemeTag = { BorderColor3 = "Border" } })
	Stroke(swatch, "Outline")
	Corner(swatch, 3)

	local win = Create("Frame", { Parent = UnusedHolder, Visible = false, Solid = true,
		Size = UDim2.fromOffset(220, 200), BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2,
		BackgroundColor3 = Color3.fromRGB(14, 17, 15), ZIndex = 60,
		ThemeTag = { BackgroundColor3 = "Background", BorderColor3 = "Border" } })
	Stroke(win, "Outline")
	maid:GiveTask(win)
	Create("UIPadding", { Parent = win, PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) })

	-- palette: hue base + saturation (white→clear, left→right) + value (clear→black, top→bottom).
	-- Built from gradients (not images) so orientation always matches the sat=x / val=1-y math.
	local palette = Create("TextButton", { Parent = win, Text = "", AutoButtonColor = false, Solid = true,
		Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, -28, 1, -28), BorderSizePixel = 2,
		BorderColor3 = Color3.fromRGB(12, 12, 12), BackgroundColor3 = Color3.fromRGB(255, 0, 0), ZIndex = 61 })
	local satOverlay = Create("Frame", { Parent = palette, BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ZIndex = 62, Solid = true })
	Create("UIGradient", { Parent = satOverlay, Rotation = 0,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }) })
	local valOverlay = Create("Frame", { Parent = palette, BackgroundColor3 = Color3.fromRGB(0, 0, 0),
		Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ZIndex = 63, Solid = true })
	Create("UIGradient", { Parent = valOverlay, Rotation = 90,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) }) })
	local paletteDot = Create("Frame", { Parent = palette, Size = UDim2.fromOffset(6, 6), ZIndex = 64,
		BorderColor3 = Color3.fromRGB(0, 0, 0), BorderSizePixel = 1, BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		AnchorPoint = Vector2.new(0.5, 0.5) })
	Create("UICorner", { Parent = paletteDot, CornerRadius = UDim.new(1, 0) })

	-- hue strip
	local hue = Create("TextButton", { Parent = win, Text = "", AutoButtonColor = false, Solid = true,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.new(0, 20, 1, -28),
		BorderSizePixel = 2, BorderColor3 = Color3.fromRGB(12, 12, 12), ZIndex = 61,
		BackgroundColor3 = Color3.fromRGB(255, 255, 255) })
	Create("UIGradient", { Parent = hue, Rotation = 90, Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255,0,0)),
		ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255,255,0)),
		ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0,255,0)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(0,255,255)),
		ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0,0,255)),
		ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255,0,255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255,0,0)),
	}) })
	local hueDot = Create("Frame", { Parent = hue, Size = UDim2.new(1, 0, 0, 2), ZIndex = 62,
		BorderColor3 = Color3.fromRGB(0, 0, 0), BorderSizePixel = 1, BackgroundColor3 = Color3.fromRGB(255, 255, 255) })

	-- alpha bar
	local alpha = Create("TextButton", { Parent = win, Text = "", AutoButtonColor = false, Solid = true,
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, -28, 0, 20),
		BorderSizePixel = 2, BorderColor3 = Color3.fromRGB(12, 12, 12), ZIndex = 61,
		BackgroundColor3 = Color3.fromRGB(255, 0, 0) })
	local checkers = Library:GetImage("Checkers")
	if checkers ~= "" then
		local c = Create("ImageLabel", { Parent = alpha, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
			ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(6, 6), Image = checkers, ZIndex = 60 })
		Create("UIGradient", { Parent = c, Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.37, 0.5),
			NumberSequenceKeypoint.new(1, 0),
		}) })
	end
	local alphaDot = Create("Frame", { Parent = alpha, Size = UDim2.new(0, 2, 1, 0), ZIndex = 62,
		BorderColor3 = Color3.fromRGB(0, 0, 0), BorderSizePixel = 1, BackgroundColor3 = Color3.fromRGB(255, 255, 255) })

	function self:Get() return self.Color, self.Alpha end
	function self:SetVisibility(b) swatch.Visible = b end

	local function update(fromAlpha)
		self.Color = Color3.fromHSV(self.Hue, self.Sat, self.Val)
		self.HexValue = self.Color:ToHex()
		Library.Flags[self.Flag] = { Color = self.HexValue, Alpha = self.Alpha }
		Tween.To(swatch, { BackgroundColor3 = self.Color })
		palette.BackgroundColor3 = Color3.fromHSV(self.Hue, 1, 1)
		if not fromAlpha then alpha.BackgroundColor3 = self.Color end
		if data.Callback then Library:SafeCall(data.Callback, self.Color, self.Alpha) end
	end

	function self:Set(color, a)
		-- capture alpha BEFORE reassigning color (original bug #2)
		if type(color) == "table" then
			a = a or color[4]
			color = Color3.fromRGB(color[1], color[2], color[3])
		elseif type(color) == "string" then
			color = Color3.fromHex((color:gsub("#", "")))
		end
		self.Hue, self.Sat, self.Val = color:ToHSV()
		self.Alpha = a or self.Alpha or 0
		paletteDot.Position = UDim2.fromScale(self.Sat, 1 - self.Val)
		hueDot.Position = UDim2.fromScale(0, math.clamp(self.Hue, 0, 0.995))
		alphaDot.Position = UDim2.fromScale(math.clamp(self.Alpha, 0, 0.995), 0)
		update(false)
	end

	-- popup open/close via generic fade
	function self:SetOpen(open)
		if open == self.IsOpen then return end -- idempotent; no debounce so a mid-open popup can still be closed
		self.IsOpen = open
		if open then
			CloseAllPopups(self)
			OpenPopups[self] = true
			win.Visible = true
			win.Parent = Holder
			Anchors[win] = function()
				local ap, as = swatch.AbsolutePosition, swatch.AbsoluteSize
				win.Position = UDim2.fromOffset(ap.X, ap.Y + as.Y + 6)
			end
		else
			OpenPopups[self] = nil
			Anchors[win] = nil
		end
		local last = Tween.Fade(win, open, Config.FadeSpeed)
		local function done()
			keepCapability()
			win.Visible = self.IsOpen
			if not self.IsOpen then win.Parent = UnusedHolder end
		end
		if last then last.Completed:Once(done) else done() end
	end
	maid:GiveTask(function() OpenPopups[self] = nil; Anchors[win] = nil end) -- forget on cleanup

	-- dragging the palette / hue / alpha. InputPos() maps the event's own position
	-- (mouse OR touch) into AbsolutePosition space, so the marker tracks the pointer.
	local function bindDrag(button, onMove)
		local stopMove
		maid:GiveTask(function() if stopMove then stopMove() end end)
		maid:GiveTask(button.InputBegan:Connect(function(input)
			if Input.isPrimary(input) then
				onMove(InputPos(input))
				if stopMove then stopMove() end
				stopMove = Input.On("Changed", function(inp) if Input.isMove(inp) then onMove(InputPos(inp)) end end)
				local conn
				conn = input.Changed:Connect(function()
					if input.UserInputState == Enum.UserInputState.End then
						if stopMove then stopMove(); stopMove = nil end
						conn:Disconnect()
					end
				end)
			end
		end))
	end

	bindDrag(palette, function(m)
		local sx = math.clamp((m.X - palette.AbsolutePosition.X) / palette.AbsoluteSize.X, 0, 1)
		local sy = math.clamp((m.Y - palette.AbsolutePosition.Y) / palette.AbsoluteSize.Y, 0, 1)
		self.Sat, self.Val = sx, 1 - sy
		paletteDot.Position = UDim2.fromScale(sx, sy)
		update(false)
	end)
	bindDrag(hue, function(m)
		local hy = math.clamp((m.Y - hue.AbsolutePosition.Y) / hue.AbsoluteSize.Y, 0, 1)
		self.Hue = hy
		hueDot.Position = UDim2.fromScale(0, math.min(hy, 0.995))
		update(false)
	end)
	bindDrag(alpha, function(m)
		local ax = math.clamp((m.X - alpha.AbsolutePosition.X) / alpha.AbsoluteSize.X, 0, 1)
		self.Alpha = ax
		alphaDot.Position = UDim2.fromScale(math.min(ax, 0.995), 0)
		update(true)
	end)

	maid:GiveTask(swatch.MouseButton1Click:Connect(function() self:SetOpen(not self.IsOpen) end))
	maid:GiveTask(Input.On("Began", function(input)
		if not self.IsOpen or not Input.isPrimary(input) then return end
		if isMouseOver(win) or isMouseOver(swatch) then return end
		self:SetOpen(false)
	end))

	self:Set(data.Default or Color3.fromRGB(255, 255, 255), data.Alpha or 0)
	Library._setters[self.Flag] = function(v, a) self:Set(v, a) end
	return self
end

-------------------------------------------------------------------- Keybind ---
local KEY_DISPLAY = {
	RightControl = "RControl", LeftControl = "LControl", RightShift = "RShift", LeftShift = "LShift",
	LeftAlt = "LAlt", RightAlt = "RAlt", Backspace = "None", Return = "Enter", Escape = "Esc",
	MouseButton1 = "MB1", MouseButton2 = "MB2", MouseButton3 = "MB3",
}

function Components.Keybind(data)
	local maid = data.Maid
	local self = { Flag = data.Flag, Key = "", Value = "None", Mode = data.Mode or "Toggle",
		Toggled = false, Picking = false, IsOpen = false }

	local keyListEntry
	if Library.KeyList then keyListEntry = Library.KeyList:Add("None", data.Name or "Keybind", self.Mode) end

	local btn = Create("TextButton", { Parent = data.Parent, FontFace = GetFont(), TextSize = 12,
		Text = "[None]", AutoButtonColor = false, BackgroundTransparency = 1, BorderSizePixel = 0,
		AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 1, 0), TextTransparency = 0.35,
		TextColor3 = Color3.fromRGB(235, 235, 235), ThemeTag = { TextColor3 = "Text" } })
	TextStroke(btn)

	-- mode picker popup (styled like dropdown options)
	local win = Create("Frame", { Parent = UnusedHolder, Visible = false, Solid = true, Size = UDim2.fromOffset(96, 0),
		AutomaticSize = Enum.AutomaticSize.Y, BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2,
		BackgroundColor3 = Color3.fromRGB(20, 24, 21), ZIndex = 60,
		ThemeTag = { BackgroundColor3 = "Inline", BorderColor3 = "Border" } })
	Stroke(win, "Outline")
	Corner(win, 4)
	maid:GiveTask(win)
	Create("UIListLayout", { Parent = win, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder })
	Create("UIPadding", { Parent = win, PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4),
		PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) })

	local modeButtons = {}
	for _, mode in { "Toggle", "Hold", "Always" } do
		local mb = Create("TextButton", { Parent = win, FontFace = GetFont(), TextSize = 13, Text = mode,
			AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 20), BorderSizePixel = 0, ZIndex = 61,
			TextXAlignment = Enum.TextXAlignment.Left, BackgroundTransparency = 1,
			BackgroundColor3 = Color3.fromRGB(37, 42, 45), TextColor3 = Color3.fromRGB(235, 235, 235),
			ThemeTag = { BackgroundColor3 = "Hovered Element", TextColor3 = "Text" } })
		Create("UIPadding", { Parent = mb, PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) })
		Corner(mb, 3)
		modeButtons[mode] = mb
		maid:GiveTask(mb.MouseEnter:Connect(function()
			if self.Mode ~= mode then Tween.To(mb, { BackgroundTransparency = 0.5 }) end
		end))
		maid:GiveTask(mb.MouseLeave:Connect(function()
			if self.Mode ~= mode then Tween.To(mb, { BackgroundTransparency = 1 }) end
		end))
		maid:GiveTask(mb.MouseButton1Click:Connect(function() self:SetMode(mode) end))
	end

	local function flagState()
		Library.Flags[self.Flag] = { Key = self.Key, Mode = self.Mode, Toggled = self.Toggled }
	end

	function self:Get() return self.Key, self.Mode, self.Toggled end
	-- Callback means "the bind fired" and is raised by Press() alone. Changing WHICH key is
	-- bound, or its mode, raises OnChanged instead -- restoring a saved binding is not the
	-- user activating it. Conflating the two made LoadConfig run every keybind's action:
	-- the hub's kill switch is a keybind, so loading a config silently turned every toggle
	-- back off, sparing only the ones pairs() happened to restore after it.
	-- `silent` is for callers that raise OnChanged themselves, so it fires once per change.
	function self:SetMode(mode, silent)
		self.Mode = mode
		for m, mb in modeButtons do
			if m == mode then
				Theme.Retag(mb, { TextColor3 = "Accent" })
				Tween.To(mb, { BackgroundTransparency = 0.85, TextColor3 = Theme.Values.Accent })
			else
				Theme.Retag(mb, { TextColor3 = "Text" })
				Tween.To(mb, { BackgroundTransparency = 1, TextColor3 = Theme.Values.Text })
			end
		end
		flagState()
		if keyListEntry then keyListEntry:SetText(self.Value, data.Name or "Keybind", self.Mode) end
		if not silent and data.OnChanged then Library:SafeCall(data.OnChanged, self.Key, self.Mode, self.Toggled) end
	end

	local function display(key: string): string
		return KEY_DISPLAY[key] or key
	end

	function self:Set(key)
		if typeof(key) == "EnumItem" then
			local name = key.Name
			self.Key = tostring(key)
			self.Value = (name == "Backspace") and "None" or name
			btn.Text = "[" .. display(self.Value) .. "]"
			flagState()
		elseif type(key) == "table" then
			self.Key = tostring(key.Key)
			-- normalize the display value from the stored Enum string (escaped dots)
			local clean = tostring(key.Key):gsub("Enum%.KeyCode%.", ""):gsub("Enum%.UserInputType%.", "")
			self.Value = (clean == "" and "None") or display(clean) -- restore the None sentinel for unbound keys (avoid "[]")
			btn.Text = "[" .. self.Value .. "]"
			if key.Mode then self:SetMode(key.Mode, true) end
			if key.Toggled ~= nil then self.Toggled = key.Toggled end
			flagState()
		elseif type(key) == "string" and (key == "Toggle" or key == "Hold" or key == "Always") then
			self:SetMode(key, true)
		end
		if keyListEntry then keyListEntry:SetText(self.Value, data.Name or "Keybind", self.Mode) end
		self.Picking = false
		if data.OnChanged then Library:SafeCall(data.OnChanged, self.Key, self.Mode, self.Toggled) end
	end

	function self:Press(state)
		if self.Mode == "Toggle" then self.Toggled = not self.Toggled
		elseif self.Mode == "Hold" then self.Toggled = state
		elseif self.Mode == "Always" then self.Toggled = true end
		flagState()
		if keyListEntry then keyListEntry:SetStatus(self.Toggled) end
		if data.Callback then Library:SafeCall(data.Callback, self.Toggled) end
	end

	function self:SetOpen(open)
		if open == self.IsOpen then return end -- idempotent; no debounce so a mid-open popup can still be closed
		self.IsOpen = open
		if open then
			CloseAllPopups(self)
			OpenPopups[self] = true
			win.Visible = true; win.Parent = Holder
			Anchors[win] = function()
				local ap, as = btn.AbsolutePosition, btn.AbsoluteSize
				win.Position = UDim2.fromOffset(ap.X, ap.Y + as.Y + 6)
			end
		else
			OpenPopups[self] = nil; Anchors[win] = nil
		end
		local last = Tween.Fade(win, open, Config.FadeSpeed)
		local function done()
			keepCapability()
			win.Visible = self.IsOpen
			if not self.IsOpen then win.Parent = UnusedHolder end
		end
		if last then last.Completed:Once(done) else done() end
	end
	maid:GiveTask(function() OpenPopups[self] = nil; Anchors[win] = nil end) -- forget on cleanup

	local pickConn
	maid:GiveTask(function() if pickConn then pickConn:Disconnect() end end) -- one stable cleanup; disconnects a pending pick on unload
	maid:GiveTask(btn.MouseButton1Click:Connect(function()
		if self.Picking then return end -- already waiting for a key; ignore re-clicks
		self.Picking = true
		btn.Text = "[...]"
		if pickConn then pickConn:Disconnect() end
		pickConn = UserInputService.InputBegan:Connect(function(input, gpe)
			-- ignore the UI clicks themselves (LMB/RMB) so re-clicking doesn't bind a mouse button
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.MouseButton2 then return end
			pickConn:Disconnect(); pickConn = nil
			if input.KeyCode == Enum.KeyCode.Escape then -- cancel without rebinding
				self.Picking = false
				btn.Text = "[" .. self.Value .. "]"
				return
			end
			if input.UserInputType == Enum.UserInputType.Keyboard then
				self:Set(input.KeyCode)
			else
				self:Set(input.UserInputType)
			end
		end)
	end))
	maid:GiveTask(btn.MouseButton2Click:Connect(function() self:SetOpen(not self.IsOpen) end))

	maid:GiveTask(Input.On("Began", function(input)
		if self.Value == "None" then return end
		-- don't fire binds while the user is typing in a text box
		if not UserInputService:GetFocusedTextBox() then
			local id = (input.KeyCode ~= Enum.KeyCode.Unknown) and tostring(input.KeyCode) or tostring(input.UserInputType)
			if id == self.Key then
				if self.Mode == "Toggle" then self:Press()
				elseif self.Mode == "Hold" then self:Press(true)
				elseif self.Mode == "Always" then self:Press(true) end
			end
		end
		if Input.isPrimary(input) and self.IsOpen and not isMouseOver(win) and not isMouseOver(btn) then
			self:SetOpen(false)
		end
	end))
	maid:GiveTask(Input.On("Ended", function(input)
		if self.Value == "None" or self.Mode ~= "Hold" then return end
		local id = (input.KeyCode ~= Enum.KeyCode.Unknown) and tostring(input.KeyCode) or tostring(input.UserInputType)
		if id == self.Key then self:Press(false) end
	end))

	self:SetMode(self.Mode)
	if data.Default then self:Set({ Key = data.Default, Mode = self.Mode }) end
	Library._setters[self.Flag] = function(v) self:Set(v) end
	return self
end

--==============================================================================
-- Window / Tab / Section
--==============================================================================

function Library:Window(data: WindowConfig?)
	data = data or {}
	if data.Keybind then Config.MenuKeybind = data.Keybind end
	local maid = Maid.new()
	LibMaid:GiveTask(maid)

	local window = {
		Maid = maid,
		Tabs = {},
		FadeTime = data.FadeTime or 0.3,
		IsOpen = false,
		CurrentTab = nil,
	}

	local size = data.Size or UDim2.fromOffset(720, 520)
	local fitToScreen = data.FitToScreen == true
	local layoutMode = (data.Layout == "Top" or data.Layout == "top") and "Top" or "Side"
	window.Layout = layoutMode
	local TITLEBAR_H = 30
	local hasLogo = data.Logo and data.Logo ~= ""

	local root = Create("Frame", { Parent = Holder, Visible = false, ClipsDescendants = true,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = size,
		BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2,
		BackgroundColor3 = Color3.fromRGB(14, 17, 15),
		ThemeTag = { BackgroundColor3 = "Background", BorderColor3 = "Border" } })
	Stroke(root, "Outline")
	Corner(root, 6)
	local rootScale = trackScale(root)
	window._root = root
	table.insert(Library._windows, window) -- for save/restore of position in config
	local resizeGrip = (not fitToScreen and data.Resizable ~= false) and MakeResizable(root, Vector2.new(520, 320), maid) or nil

	-- title bar: logo + title (left), window controls (right); also the drag handle
	local titlebar = Create("Frame", { Parent = root, BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, TITLEBAR_H) })
	MakeDraggable(root, titlebar, maid)
	if hasLogo then
		Create("ImageLabel", { Parent = titlebar, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(18, 18), ScaleType = Enum.ScaleType.Fit,
			Image = AssetUrl(data.Logo), ImageColor3 = Color3.fromRGB(202, 243, 255),
			ThemeTag = { ImageColor3 = "Accent" } })
	end
	MakeText(titlebar, data.Title or "VibeUI", { AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, hasLogo and 38 or 12, 0.5, 0), Size = UDim2.new(0, 0, 0, 16),
		AutomaticSize = Enum.AutomaticSize.X, TextXAlignment = Enum.TextXAlignment.Left, TextSize = 14 })
	Create("Frame", { Parent = titlebar, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(202, 243, 255),
		ThemeTag = { BackgroundColor3 = "Accent" } })

	local controls = Create("Frame", { Parent = titlebar, BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X })
	Create("UIListLayout", { Parent = controls, FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder })

	local function controlButton(order)
		local b = Create("TextButton", { Parent = controls, Text = "", AutoButtonColor = false,
			Size = UDim2.fromOffset(20, 20), LayoutOrder = order, BackgroundTransparency = 1,
			BackgroundColor3 = Color3.fromRGB(37, 42, 45), ThemeTag = { BackgroundColor3 = "Hovered Element" } })
		Corner(b, 3)
		maid:GiveTask(b.MouseEnter:Connect(function() Tween.To(b, { BackgroundTransparency = 0.4 }) end))
		maid:GiveTask(b.MouseLeave:Connect(function() Tween.To(b, { BackgroundTransparency = 1 }) end))
		return b
	end

	-- body: everything below the title bar; collapses on minimize
	local body = Create("Frame", { Parent = root, BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, TITLEBAR_H), Size = UDim2.new(1, 0, 1, -TITLEBAR_H) })

	-- Both layout containers are built; only the active one is shown, so the
	-- layout can be switched live. Each tab makes a button in BOTH holders.
	local content = Create("Frame", { Parent = body, BackgroundTransparency = 1, BorderSizePixel = 0 })

	local sideContainer = Create("Frame", { Parent = body, Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(0, 178, 1, -18), BorderColor3 = Color3.fromRGB(42, 49, 45), BorderSizePixel = 2,
		BackgroundColor3 = Color3.fromRGB(20, 24, 21), ThemeTag = { BackgroundColor3 = "Inline", BorderColor3 = "Outline" } })
	Stroke(sideContainer, "Border"); Corner(sideContainer)
	if not fitToScreen then MakeDraggable(root, sideContainer, maid) end
	local sideHolder = Create("Frame", { Parent = sideContainer, BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 1, -16) })
	Create("UIPadding", { Parent = sideHolder, PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) })
	Create("UIListLayout", { Parent = sideHolder, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })

	local topContainer = Create("Frame", { Parent = body, Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 0, 38), BorderColor3 = Color3.fromRGB(42, 49, 45), BorderSizePixel = 0,
		BackgroundColor3 = Color3.fromRGB(20, 24, 21), ThemeTag = { BackgroundColor3 = "Inline", BorderColor3 = "Outline" } })
	Stroke(topContainer, "Border"); Corner(topContainer)
	if not fitToScreen then MakeDraggable(root, topContainer, maid) end
	local topHolder = Create("ScrollingFrame", { Parent = topContainer, BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1), ScrollingDirection = Enum.ScrollingDirection.X, AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(), ScrollBarThickness = 2, ClipsDescendants = true })
	Create("UIPadding", { Parent = topHolder, PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5),
		PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) })
	Create("UIListLayout", { Parent = topHolder, FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })

	local function applyLayout(mode)
		window.Layout = mode
		local isSide = (mode == "Side")
		sideContainer.Visible = isSide
		topContainer.Visible = not isSide
		if isSide then
			content.Position = UDim2.fromOffset(202, 6); content.Size = UDim2.new(1, -214, 1, -18)
		else
			content.Position = UDim2.fromOffset(12, 52); content.Size = UDim2.new(1, -24, 1, -64)
		end
	end
	window.Frame = root -- Dashboard viewport fitting and teardown.
	function window:SetLayout(mode)
		applyLayout((fitToScreen or mode == "Top" or mode == "top") and "Top" or "Side")
	end
	window:SetLayout(layoutMode)

	CursorBg.Visible = Config.CustomCursor

	-- window controls: minimize (collapse to title bar) + maximize (toggle large)
	local minBtn = controlButton(1)
	Create("Frame", { Parent = minBtn, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(10, 2), BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(235, 235, 235),
		ThemeTag = { BackgroundColor3 = "Text" } })
	local maxBtn = controlButton(2)
	local maxSquare = Create("Frame", { Parent = maxBtn, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, BorderSizePixel = 0 })
	Create("UIStroke", { Parent = maxSquare, Thickness = 1.5, ThemeTag = { Color = "Text" } })

	-- separate saved sizes so minimize and maximize don't clobber each other's restore
	local minimized, maximized = false, false
	local minSavedSize, maxSavedSize, maxSavedPos = size, size, root.Position
	local fitting, compact = false, false
	local function fitWindow()
		if not fitToScreen or fitting then return end
		local bounds = Holder.AbsoluteSize
		if bounds.X <= 24 or bounds.Y <= 24 then return end
		fitting = true
		local availableX, availableY = bounds.X - 24, bounds.Y - 24
		local scale = math.min(Config.Scale, availableX / 340, availableY / 250)
		local width, height = math.floor(availableX / scale), math.floor(availableY / scale)
		if not maximized then
			width = math.min(width, size.X.Offset + size.X.Scale * bounds.X)
			height = math.min(height, size.Y.Offset + size.Y.Scale * bounds.Y)
		end
		if minimized then height = TITLEBAR_H end
		local useCompact = width < 610 or width * scale < 550
		if compact ~= useCompact then
			compact = useCompact
			for _, tab in ipairs(window.Tabs) do tab:SetCompact(compact) end
		end
		rootScale.Scale = scale
		root.Size = UDim2.fromOffset(width, height)
		local position = root.Position
		local halfWidth, halfHeight = width * scale / 2, height * scale / 2
		local x = math.clamp(position.X.Scale * bounds.X + position.X.Offset, halfWidth + 8, bounds.X - halfWidth - 8)
		local y = math.clamp(position.Y.Scale * bounds.Y + position.Y.Offset, halfHeight + 8, bounds.Y - halfHeight - 8)
		root.Position = UDim2.new(position.X.Scale, x - position.X.Scale * bounds.X, position.Y.Scale, y - position.Y.Scale * bounds.Y)
		fitting = false
	end
	if fitToScreen then
		maid:GiveTask(Holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitWindow))
		maid:GiveTask(rootScale:GetPropertyChangedSignal("Scale"):Connect(fitWindow))
		maid:GiveTask(root:GetPropertyChangedSignal("Position"):Connect(fitWindow))
		fitWindow()
	end
	function window:SetMinimized(b)
		if b == minimized then return end
		minimized = b
		if fitToScreen then
			body.Visible = not b
			fitWindow()
			return
		end
		if resizeGrip then resizeGrip.Visible = not b end
		if b then
			minSavedSize = root.Size
			body.Visible = false
			Tween.To(root, { Size = UDim2.new(minSavedSize.X.Scale, minSavedSize.X.Offset, 0, TITLEBAR_H) })
		else
			body.Visible = true
			Tween.To(root, { Size = minSavedSize })
		end
	end
	function window:SetMaximized(b)
		if b == maximized then return end
		maximized = b
		if fitToScreen then
			if b then
				window:SetMinimized(false)
				root.Position = UDim2.fromScale(0.5, 0.5)
			end
			fitWindow()
			return
		end
		if resizeGrip then resizeGrip.Visible = not b end
		if b then
			-- capture the REAL size (minSavedSize if collapsed, else the live size),
			-- then un-minimize (its size tween is overridden by the maximize below)
			maxSavedSize, maxSavedPos = (minimized and minSavedSize or root.Size), root.Position
			if minimized then window:SetMinimized(false) end
			-- truly fill the screen (centered)
			Tween.To(root, { Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0.5, 0.5) })
		else
			Tween.To(root, { Size = maxSavedSize, Position = maxSavedPos })
		end
	end
	maid:GiveTask(minBtn.MouseButton1Click:Connect(function() window:SetMinimized(not minimized) end))
	maid:GiveTask(maxBtn.MouseButton1Click:Connect(function() window:SetMaximized(not maximized) end))

	function window:SetOpen(open)
		self.IsOpen = open
		menuOpen = open
		if not open then -- don't leave dropdown/colorpicker/keybind popups floating over a hidden window
			CloseAllPopups()
			if hideTooltip then hideTooltip() end
		end
		refreshGlass() -- fade the glass blur in/out alongside the menu
		if open then root.Visible = true end
		local last = Tween.Fade(root, open, Config.FadeSpeed)
		local function done()
			keepCapability()
			root.Visible = self.IsOpen
			CursorBg.Visible = Config.CustomCursor and self.IsOpen
			UserInputService.MouseIconEnabled = (not Config.CustomCursor) or (not self.IsOpen)
			-- re-assert global transparency in case it was changed mid-fade
			if self.IsOpen and Config.Transparency > 0 then ApplyTransparency(Config.Transparency) end
		end
		if last then last.Completed:Once(done) else done() end
	end

	maid:GiveTask(Input.On("Began", function(input)
		if UserInputService:GetFocusedTextBox() then return end -- don't toggle while typing
		local id = (input.KeyCode ~= Enum.KeyCode.Unknown) and input.KeyCode or input.UserInputType
		if id == Config.MenuKeybind then
			window:SetOpen(not window.IsOpen)
		end
	end))

	-- Mobile: a floating, draggable open/close button (no keyboard for the keybind)
	if IsTouch and Config.MobileToggle then
		local mb = Create("TextButton", { Parent = Holder, Text = "", AutoButtonColor = false,
			AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromOffset(14, 90), Size = UDim2.fromOffset(46, 46),
			BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2, BackgroundColor3 = Color3.fromRGB(14, 17, 15),
			ZIndex = 800, ThemeTag = { BackgroundColor3 = "Background", BorderColor3 = "Accent" } })
		Stroke(mb, "Accent")
		Create("UICorner", { Parent = mb, CornerRadius = UDim.new(1, 0) })
		maid:GiveTask(mb)
		if hasLogo then
			Create("ImageLabel", { Parent = mb, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(26, 26), ScaleType = Enum.ScaleType.Fit,
				Image = AssetUrl(data.Logo), ImageColor3 = Color3.fromRGB(202, 243, 255), ZIndex = 801,
				ThemeTag = { ImageColor3 = "Accent" } })
		else
			for i = 0, 2 do -- hamburger glyph
				Create("Frame", { Parent = mb, AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(0.5, 0, 0.5, (i - 1) * 7), Size = UDim2.fromOffset(22, 3), BorderSizePixel = 0,
					ZIndex = 801, BackgroundColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { BackgroundColor3 = "Accent" } })
			end
		end
		-- tap toggles; drag relocates (so it never blocks gameplay)
		local function placeMobileButton(x, y)
			local bounds = Holder.AbsoluteSize
			if fitToScreen and bounds.X > 46 and bounds.Y > 46 then
				x = math.clamp(x, 0, bounds.X - 46)
				y = math.clamp(y, 0, bounds.Y - 46)
			end
			mb.Position = UDim2.fromOffset(x, y)
		end
		if fitToScreen then
			maid:GiveTask(Holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				placeMobileButton(mb.Position.X.Offset, mb.Position.Y.Offset)
			end))
			placeMobileButton(mb.Position.X.Offset, mb.Position.Y.Offset)
		end
		local dragStart, startPos, moved = nil, nil, false
		local stopMove
		maid:GiveTask(function() if stopMove then stopMove() end end)
		maid:GiveTask(mb.InputBegan:Connect(function(input)
			if Input.isPrimary(input) then
				moved, dragStart, startPos = false, input.Position, mb.Position
				if stopMove then stopMove() end
				stopMove = Input.On("Changed", function(inp)
					if Input.isMove(inp) then
						local delta = inp.Position - dragStart
						if delta.Magnitude > 6 then moved = true end
						placeMobileButton(startPos.X.Offset + delta.X, startPos.Y.Offset + delta.Y)
					end
				end)
				local conn
				conn = input.Changed:Connect(function()
					if input.UserInputState == Enum.UserInputState.End then
						if stopMove then stopMove(); stopMove = nil end
						conn:Disconnect()
						if not moved then window:SetOpen(not window.IsOpen) end
					end
				end)
			end
		end))
	end

	-- tab button builders (one per layout; a tab makes both so layout can switch live)
	local function makeSideTabBtn(name)
		local btn = Create("TextButton", { Parent = sideHolder, Text = "", AutoButtonColor = false,
			Size = UDim2.new(1, 0, 0, 25), BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2,
			BackgroundTransparency = 0.6, BackgroundColor3 = Color3.fromRGB(25, 30, 26),
			ThemeTag = { BackgroundColor3 = "Page Background", BorderColor3 = "Border" } })
		Stroke(btn, "Outline", 0.6)
		Corner(btn)
		local liner = Create("Frame", { Parent = btn, Size = UDim2.new(0, 1, 1, 0), BorderSizePixel = 0,
			BackgroundTransparency = 1, BackgroundColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { BackgroundColor3 = "Accent" } })
		local label = MakeText(btn, name, { AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.new(0, 0, 0, 15),
			TextXAlignment = Enum.TextXAlignment.Left, AutomaticSize = Enum.AutomaticSize.X })
		return { btn = btn, liner = liner, label = label, side = true }
	end
	local function makeTopTabBtn(name)
		local textWidth = game:GetService("TextService"):GetTextSize(name, 13, Enum.Font.GothamMedium, Vector2.new(1000, 30)).X
		local btn = Create("TextButton", { Parent = topHolder, Text = "", AutoButtonColor = false,
			Size = UDim2.fromOffset(math.ceil(textWidth) + 24, 24),
			BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 0,
			BackgroundTransparency = 1, BackgroundColor3 = Color3.fromRGB(30, 36, 31),
			ThemeTag = { BackgroundColor3 = "Element", BorderColor3 = "Border" } })
		Corner(btn, 4)
		Stroke(btn, "Outline", 0.55)
		Create("UIPadding", { Parent = btn, PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) })
		-- bold, rounded accent underline (more prominent active tab)
		local liner = Create("Frame", { Parent = btn, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 1),
			Size = UDim2.new(1, -8, 0, 3), BorderSizePixel = 0, BackgroundTransparency = 1,
			BackgroundColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { BackgroundColor3 = "Accent" } })
		Create("UICorner", { Parent = liner, CornerRadius = UDim.new(1, 0) })
		local label = MakeText(btn, name, { AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 0, 0, 15), FontFace = Font.fromEnum(Enum.Font.GothamMedium),
			TextXAlignment = Enum.TextXAlignment.Center, AutomaticSize = Enum.AutomaticSize.X })
		return { btn = btn, liner = liner, label = label, side = false }
	end

	--------------------------------------------------------------- Tab ---
	function window:Tab(tabData)
		tabData = tabData or {}
		local tab = { Sections = { ColumnsData = {} }, Active = false, Columns = tabData.Columns or 2 }

		local buttons = { makeSideTabBtn(tabData.Name or "Tab"), makeTopTabBtn(tabData.Name or "Tab") }

		-- CanvasGroup so the whole page fades as a single layer (GroupTransparency)
		-- instead of one tween per descendant property on every tab switch.
		local page = Create("CanvasGroup", { Parent = content, BackgroundTransparency = 1, Visible = false,
			GroupTransparency = 0, Size = UDim2.fromScale(1, 1) })
		Create("UIListLayout", { Parent = page, FillDirection = Enum.FillDirection.Horizontal,
			HorizontalFlex = Enum.UIFlexAlignment.Fill, Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder })
		for i = 1, tab.Columns do
			local col = Create("ScrollingFrame", { Parent = page, BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1), ScrollBarThickness = 0, BorderSizePixel = 0,
				CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y })
			Create("UIListLayout", { Parent = col, Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder })
			Create("UIPadding", { Parent = col, PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2),
				PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2) })
			tab.Sections.ColumnsData[i] = col
		end

		function tab:SetCompact(compact)
			if self.Columns < 2 then return end
			self.Compact = compact
			self.Sections.ColumnsData[2].Visible = not compact
			for _, section in self.SectionList or {} do
				section.Frame.Parent = self.Sections.ColumnsData[compact and 1 or section.Side]
			end
		end
		if fitToScreen then tab:SetCompact(compact) end

		function tab:Turn(on)
			tab.Active = on
			-- respect global UI transparency: active base 0, inactive base 0.6
			local btnTarget = SurfaceAlpha(on and 0 or 0.6)
			for _, bd in buttons do
				Tween.To(bd.btn, { BackgroundTransparency = btnTarget })
				Tween.SetShown(bd.btn, "BackgroundTransparency", btnTarget)
				Tween.To(bd.liner, { BackgroundTransparency = on and 0 or 1 })
				if bd.side then
					-- explicitly own the fill colour so a deselected tab never stays
					-- stuck on the green hover colour (it used to only clear on re-hover)
					local bg = on and "Hovered Element" or "Page Background"
					Theme.Retag(bd.btn, { BackgroundColor3 = bg })
					Tween.To(bd.btn, { BackgroundColor3 = Theme.Values[bg] })
					Tween.To(bd.label, { Position = UDim2.new(0, on and 13 or 8, 0.5, 0) })
				else
					-- top tab: vibrant accent label when active
					Theme.Retag(bd.label, { TextColor3 = on and "Accent" or "Text" })
					Tween.To(bd.label, { TextColor3 = on and Theme.Values.Accent or Theme.Values.Text })
				end
			end
			-- Fade the incoming page in as one layer (GroupTransparency); element
			-- transparencies are left intact so stateful widgets never blank.
			-- The OUTGOING page is hidden *instantly* — a visible fade-out left the
			-- old page overlapping the new one, and fast switching stacked several
			-- lingering pages ("extra second to vanish").
			if on then
				window.CurrentTab = tab
				page.Parent = content
				page.Visible = true
				page.GroupTransparency = 1
				Tween.To(page, { GroupTransparency = 0 }, Tween.Info(window.FadeTime))
			else
				page.Visible = false
				page.Parent = UnusedHolder
				page.GroupTransparency = 0 -- reset for the next time it's shown
			end
		end

		-- re-apply state-dependent transparency when the global UI transparency changes
		table.insert(TransparencyRefreshers, function()
			local t = SurfaceAlpha(tab.Active and 0 or 0.6)
			for _, bd in buttons do bd.btn.BackgroundTransparency = t; Tween.SetShown(bd.btn, "BackgroundTransparency", t) end
		end)

		local function switchToThis()
			if tab.Active then return end
			for _, t in window.Tabs do t:Turn(t == tab) end
		end
		for _, bd in buttons do
			maid:GiveTask(bd.btn.MouseButton1Click:Connect(switchToThis))
			maid:GiveTask(bd.btn.MouseEnter:Connect(function()
				if not tab.Active then
					Theme.Retag(bd.btn, { BackgroundColor3 = "Hovered Element" })
					Tween.To(bd.btn, { BackgroundColor3 = Theme.Values["Hovered Element"] })
				end
			end))
			maid:GiveTask(bd.btn.MouseLeave:Connect(function()
				if not tab.Active then
					Theme.Retag(bd.btn, { BackgroundColor3 = "Page Background" })
					Tween.To(bd.btn, { BackgroundColor3 = Theme.Values["Page Background"] })
				end
			end))
		end

		----------------------------------------------------- Section ---
		function tab:Section(secData)
			secData = secData or {}
			local section = {}
			local parentCol = tab.Sections.ColumnsData[tab.Compact and 1 or secData.Side or 1]
			local side = secData.Side or 1

			local box = Create("Frame", { Parent = parentCol, Size = UDim2.new(1, 0, 0, 25),
				BorderColor3 = Color3.fromRGB(42, 49, 45), BorderSizePixel = 2, AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundColor3 = Color3.fromRGB(20, 24, 21),
				ThemeTag = { BackgroundColor3 = "Inline", BorderColor3 = "Outline" } })
			Stroke(box, "Border")
			Corner(box)
			Create("Frame", { Parent = box, Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0,
				BackgroundColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { BackgroundColor3 = "Accent" } })
			MakeText(box, secData.Name or "Section", { Position = UDim2.fromOffset(10, 5), Size = UDim2.new(0, 0, 0, 15),
				AutomaticSize = Enum.AutomaticSize.X, TextXAlignment = Enum.TextXAlignment.Left })
			Create("UIPadding", { Parent = box, PaddingBottom = UDim.new(0, 8) })
			local cont = Create("Frame", { Parent = box, BackgroundTransparency = 1,
				Position = UDim2.fromOffset(10, 26), Size = UDim2.new(1, -20, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y })
			Create("UIListLayout", { Parent = cont, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })

			section.Content = cont -- Dashboard extension mount point.
			section.Frame = box
			section.Side = side
			local collapse = Create("TextButton", { Parent = box, BackgroundTransparency = 1,
				Position = UDim2.new(1, -30, 0, 2), Size = UDim2.fromOffset(26, 22),
				Text = "−", TextSize = 16, ThemeTag = { TextColor3 = "Text" } })
			maid:GiveTask(collapse.Activated:Connect(function()
				cont.Visible = not cont.Visible
				collapse.Text = cont.Visible and "−" or "+"
			end))
			local function withParent(cfg) cfg = cfg or {}; cfg.Parent = cont; cfg.Maid = maid; return cfg end

			function section:Toggle(c)
				c = withParent(c); c.Flag = c.Flag or Library:NextFlag()
				local t = Components.Toggle(c)
				function t:AddColorpicker(cc)
					cc = cc or {}; cc.Parent = self._sub; cc.Maid = maid; cc.Flag = cc.Flag or Library:NextFlag()
					return Components.Colorpicker(cc)
				end
				function t:AddKeybind(cc)
					cc = cc or {}; cc.Parent = self._sub; cc.Maid = maid; cc.Flag = cc.Flag or Library:NextFlag()
					cc.Name = cc.Name or c.Name
					return Components.Keybind(cc)
				end
				function t:AddInfo(text, kind)
					return Components.InfoMarker(self._sub, text, kind, maid)
				end
				if c.Info then t:AddInfo(c.Info, c.InfoType) end
				return t
			end
			function section:Button(c) return Components.Button(withParent(c)) end
			function section:Slider(c) c = withParent(c); c.Flag = c.Flag or Library:NextFlag(); return Components.Slider(c) end
			function section:Dropdown(c) c = withParent(c); c.Flag = c.Flag or Library:NextFlag(); return Components.Dropdown(c) end
			function section:Searchbox(c) c = withParent(c); c.Search = true; c.Flag = c.Flag or Library:NextFlag(); return Components.Dropdown(c) end
			function section:Textbox(c) c = withParent(c); c.Flag = c.Flag or Library:NextFlag(); return Components.Textbox(c) end
			function section:Paragraph(c) return Components.Paragraph(withParent(c)) end
			function section:Divider() return Components.Divider(withParent({})) end
			function section:Image(c) return Components.Image(withParent(c)) end
			function section:Link(c) return Components.Link(withParent(c)) end
			function section:Viewport(c) return Components.Viewport(withParent(c)) end
			function section:Label(c)
				if type(c) == "string" then c = { Name = c } end
				c = withParent(c)
				local l = Components.Label(c)
				function l:AddColorpicker(cc)
					cc = cc or {}; cc.Parent = self._sub; cc.Maid = maid; cc.Flag = cc.Flag or Library:NextFlag()
					return Components.Colorpicker(cc)
				end
				function l:AddKeybind(cc)
					cc = cc or {}; cc.Parent = self._sub; cc.Maid = maid; cc.Flag = cc.Flag or Library:NextFlag()
					cc.Name = cc.Name or c.Name
					return Components.Keybind(cc)
				end
				function l:AddInfo(text, kind)
					return Components.InfoMarker(self._sub, text, kind, maid)
				end
				if c.Info then l:AddInfo(c.Info, c.InfoType) end
				return l
			end

			tab.SectionList = tab.SectionList or {}
			box.LayoutOrder = #tab.SectionList + 1
			table.insert(tab.SectionList, section)
			return section
		end

		if #window.Tabs == 0 then task.defer(function() tab:Turn(true) end) end
		table.insert(window.Tabs, tab)
		return tab
	end

	window:SetOpen(true)
	return setmetatable(window, Library)
end

--==============================================================================
-- Watermark / KeybindList / Notifications
--==============================================================================

function Library:Watermark(text: string)
	local maid = LibMaid
	local frame = Create("Frame", { Parent = Holder, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, claimTopSlot(30)), AutomaticSize = Enum.AutomaticSize.XY, BorderSizePixel = 2,
		BorderColor3 = Color3.fromRGB(12, 12, 12), BackgroundColor3 = Color3.fromRGB(14, 17, 15),
		ThemeTag = { BackgroundColor3 = "Background", BorderColor3 = "Border" } })
	Stroke(frame, "Outline")
	Corner(frame)
	MakeDraggable(frame, frame, maid)
	Create("UIPadding", { Parent = frame, PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 7),
		PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 12) })
	Create("UIListLayout", { Parent = frame, FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 9),
		SortOrder = Enum.SortOrder.LayoutOrder })
	-- accent tick before the text
	local bar = Create("Frame", { Parent = frame, Size = UDim2.fromOffset(3, 14), BorderSizePixel = 0,
		LayoutOrder = 0, BackgroundColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { BackgroundColor3 = "Accent" } })
	Create("UICorner", { Parent = bar, CornerRadius = UDim.new(0, 2) })
	local label = MakeText(frame, text, { AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 1,
		TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left })
	return {
		SetText = function(_, t) label.Text = t end,
		SetVisibility = function(_, b) frame.Visible = b end,
	}
end

--- Floating keybind list. opts: { Title = "Keybinds", ShowTitle = true, RichText = false }.
function Library:KeybindList(opts)
	opts = opts or {}
	local list = {}
	Library.KeyList = list
	local richText = opts.RichText and true or false
	local entries: { TextLabel } = {}
	-- auto-sizes to its widest entry (min width keeps it tidy when empty)
	local frame = Create("Frame", { Parent = Holder, AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 55), Size = UDim2.fromOffset(120, 0), BorderSizePixel = 2,
		AutomaticSize = Enum.AutomaticSize.XY, BorderColor3 = Color3.fromRGB(12, 12, 12),
		BackgroundColor3 = Color3.fromRGB(14, 17, 15),
		ThemeTag = { BackgroundColor3 = "Background", BorderColor3 = "Border" } })
	Stroke(frame, "Outline")
	Corner(frame)
	MakeDraggable(frame, frame, LibMaid)
	Create("UIPadding", { Parent = frame, PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) })
	local titleLabel = MakeText(frame, opts.Title or "Keybinds", { Size = UDim2.new(0, 0, 0, 14),
		AutomaticSize = Enum.AutomaticSize.X, TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 13, RichText = richText })
	local divider = Create("Frame", { Parent = frame, Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 1),
		AnchorPoint = Vector2.new(0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(202, 243, 255),
		ThemeTag = { BackgroundColor3 = "Accent" } })
	local body = Create("Frame", { Parent = frame, BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(0, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.XY })
	Create("UIListLayout", { Parent = body, SortOrder = Enum.SortOrder.LayoutOrder })

	function list:Add(key, name, mode)
		local entry = MakeText(body, ("%s - %s (%s)"):format(key, name, mode), {
			Size = UDim2.new(0, 0, 0, 15), AutomaticSize = Enum.AutomaticSize.X, RichText = richText,
			TextXAlignment = Enum.TextXAlignment.Left, Visible = false, TextTransparency = 1 })
		entries[#entries + 1] = entry
		local item = { Instance = entry }
		-- Entry is shown whenever a key is bound (not "None"); it does NOT hide when
		-- the bind is inactive. SetStatus only changes the highlight colour.
		function item:SetText(k, n, m)
			entry.Text = ("%s - %s (%s)"):format(k, n, m)
			local bound = k ~= nil and k ~= "" and k ~= "None"
			entry.Visible = bound
			Tween.To(entry, { TextTransparency = bound and 0 or 1 })
		end
		function item:SetStatus(on)
			Theme.Retag(entry, { TextColor3 = on and "Accent" or "Text" })
			Tween.To(entry, { TextColor3 = on and Theme.Values.Accent or Theme.Values.Text })
		end
		return item
	end
	function list:SetVisibility(b) frame.Visible = b end
	function list:SetTitle(t) titleLabel.Text = tostring(t) end
	--- Show/hide the title (and its divider); the body shifts up when hidden.
	function list:SetTitleVisible(b)
		b = b and true or false
		titleLabel.Visible = b
		divider.Visible = b
		body.Position = UDim2.fromOffset(0, b and 20 or 0)
	end
	--- Toggle RichText on the title + all entries (so names can use <b>, <font> …).
	function list:SetRichText(b)
		richText = b and true or false
		titleLabel.RichText = richText
		for _, e in entries do e.RichText = richText end
	end
	if opts.ShowTitle == false then list:SetTitleVisible(false) end
	return list
end

--- Optional inventory browser: a draggable panel with a player header (avatar /
--- health / distance) and a grid of tool icons. Returns a viewer handle.
function Library:InventoryViewer()
	local viewer = { Items = {} }
	local frame = Create("Frame", { Parent = Holder, Position = UDim2.fromOffset(20, 80),
		Size = UDim2.fromOffset(320, 280), BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2,
		BackgroundColor3 = Color3.fromRGB(14, 17, 15), ThemeTag = { BackgroundColor3 = "Background", BorderColor3 = "Border" } })
	Stroke(frame, "Outline"); Corner(frame, 6); trackScale(frame)

	local titlebar = Create("Frame", { Parent = frame, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26) })
	MakeDraggable(frame, titlebar, LibMaid)
	local title = MakeText(titlebar, "Inventory", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.new(1, -20, 0, 16), AutomaticSize = Enum.AutomaticSize.X, TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 14 })
	Create("Frame", { Parent = titlebar, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(202, 243, 255),
		ThemeTag = { BackgroundColor3 = "Accent" } })

	local tools = Create("ScrollingFrame", { Parent = frame, Position = UDim2.fromOffset(10, 34),
		Size = UDim2.new(1, -20, 1, -110), BackgroundTransparency = 1, BorderSizePixel = 0,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3,
		ScrollBarImageColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { ScrollBarImageColor3 = "Accent" } })
	Create("UIGridLayout", { Parent = tools, CellSize = UDim2.fromOffset(62, 62), CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder })

	local avatar = Create("ImageLabel", { Parent = frame, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -10),
		Size = UDim2.fromOffset(58, 58), BorderColor3 = Color3.fromRGB(42, 49, 45), BorderSizePixel = 2,
		BackgroundColor3 = Color3.fromRGB(20, 24, 21), Image = "rbxasset://textures/ui/GuiImagePlaceholder.png",
		ThemeTag = { BackgroundColor3 = "Inline", BorderColor3 = "Outline" } })
	Stroke(avatar, "Border")
	local health = MakeText(frame, "Health: —", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 76, 1, -46),
		Size = UDim2.new(1, -86, 0, 15), AutomaticSize = Enum.AutomaticSize.X, TextXAlignment = Enum.TextXAlignment.Left })
	local distance = MakeText(frame, "Distance: — studs", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 76, 1, -22),
		Size = UDim2.new(1, -86, 0, 15), AutomaticSize = Enum.AutomaticSize.X, TextXAlignment = Enum.TextXAlignment.Left })

	function viewer:SetHealth(v) health.Text = "Health: " .. tostring(v) end
	function viewer:SetDistance(v) distance.Text = "Distance: " .. tostring(v) .. " studs" end
	function viewer:SetVisibility(b) frame.Visible = b end
	function viewer:SetPlayer(plr)
		title.Text = (plr.Name or "Player") .. "'s Inventory"
		task.spawn(function()
			local ok, img = pcall(function()
				return (Players :: any):GetUserThumbnailAsync(plr.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
			end)
			if ok and img then avatar.Image = img end
		end)
	end
	function viewer:AddTool(name: string, image: string?)
		local item = Create("Frame", { Parent = tools, BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2,
			BackgroundColor3 = Color3.fromRGB(20, 24, 21), ThemeTag = { BackgroundColor3 = "Inline", BorderColor3 = "Outline" } })
		Stroke(item, "Border"); Corner(item, 4)
		Create("ImageLabel", { Parent = item, AnchorPoint = Vector2.new(0.5, 0.4), Position = UDim2.fromScale(0.5, 0.4),
			Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit,
			Image = AssetUrl(image), ImageColor3 = Color3.fromRGB(202, 243, 255),
			ThemeTag = { ImageColor3 = "Accent" } })
		MakeText(item, name, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -3),
			Size = UDim2.new(1, -6, 0, 12), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd })
		local handle = {}
		function handle:Remove() viewer.Items[name] = nil; item:Destroy() end
		viewer.Items[name] = handle
		return handle
	end
	function viewer:RemoveAll()
		for _, h in viewer.Items do h:Remove() end
	end
	return viewer
end

--- A Discord-style user profile card (avatar + display name + subtitle).
--- All fields default to the local player and are overridable. opts:
---   DisplayName, Username, Status, Image (rbxassetid/url), Position (UDim2).
--- Returns: :SetDisplayName / :SetUsername / :SetStatus / :SetAvatar / :SetVisibility.
function Library:UserProfile(opts)
	opts = opts or {}
	local profile = {}
	local frame = Create("Frame", { Parent = Holder, AnchorPoint = Vector2.new(0, 1),
		Position = opts.Position or UDim2.new(0, 12, 1, -12), AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 52), BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2,
		BackgroundColor3 = Color3.fromRGB(14, 17, 15), ThemeTag = { BackgroundColor3 = "Background", BorderColor3 = "Border" } })
	Stroke(frame, "Outline"); Corner(frame, 6); trackScale(frame)
	MakeDraggable(frame, frame, LibMaid)
	-- accent stripe at the top, OUTSIDE the content layout (full width, ignores padding)
	Create("Frame", { Parent = frame, Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 1),
		BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { BackgroundColor3 = "Accent" } })

	-- content row holds the layout so the stripe above isn't treated as a flow item
	local content = Create("Frame", { Parent = frame, BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X,
		Position = UDim2.fromOffset(8, 7), Size = UDim2.new(0, 0, 1, -14) })
	Create("UIListLayout", { Parent = content, FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder })
	Create("UIPadding", { Parent = content, PaddingRight = UDim.new(0, 12) })

	local avatarHolder = Create("Frame", { Parent = content, Size = UDim2.fromOffset(38, 38), LayoutOrder = 0,
		BackgroundColor3 = Color3.fromRGB(20, 24, 21), BorderSizePixel = 0, ThemeTag = { BackgroundColor3 = "Inline" } })
	Create("UICorner", { Parent = avatarHolder, CornerRadius = UDim.new(1, 0) })
	local avatar = Create("ImageLabel", { Parent = avatarHolder, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
		Image = "", ScaleType = Enum.ScaleType.Crop })
	Create("UICorner", { Parent = avatar, CornerRadius = UDim.new(1, 0) })

	local textCol = Create("Frame", { Parent = content, BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 38), LayoutOrder = 1 })
	Create("UIListLayout", { Parent = textCol, VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 1), SortOrder = Enum.SortOrder.LayoutOrder })
	local nameLabel = MakeText(textCol, opts.DisplayName or LocalPlayer.DisplayName, {
		Size = UDim2.new(0, 0, 0, 16), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 0,
		FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left })
	local subLabel = MakeText(textCol, opts.Status or opts.Username or ("@" .. LocalPlayer.Name), {
		Size = UDim2.new(0, 0, 0, 13), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1, TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(185, 185, 185),
		ThemeTag = { TextColor3 = "Placeholder Text" } })

	function profile:SetDisplayName(t) nameLabel.Text = tostring(t) end
	function profile:SetUsername(t) subLabel.Text = tostring(t) end
	function profile:SetStatus(t) subLabel.Text = tostring(t) end
	function profile:SetVisibility(b) frame.Visible = b end
	function profile:SetAvatar(img)
		avatar.Image = AssetUrl(img)
	end

	if opts.Image and opts.Image ~= "" then
		profile:SetAvatar(opts.Image)
	else
		task.spawn(function()
			local ok, img = pcall(function()
				return (Players :: any):GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
			end)
			if ok and img then avatar.Image = img end
		end)
	end
	return profile
end

--- A scrolling news ticker / marquee. opts:
---   Messages ({string}) or Text (string), Speed (px/s, default 70),
---   Separator (between messages), Tag (left accent label e.g. "NEWS"),
---   Side ("Top"/"Bottom", default Top) or Position+Size (UDim2) for custom placement,
---   Height (default 26).
--- Returns: :SetMessages/:SetText/:SetSpeed/:SetTag/:Pause/:Resume/:SetVisibility/:Destroy.
function Library:Ticker(opts)
	opts = opts or {}
	local ticker = {}
	local speed = opts.Speed or 70
	local sep = opts.Separator or "      |      " -- ASCII-safe default (pass Separator to use • etc.)
	local messages = opts.Messages or { opts.Text or "VibeUI" }
	local side = opts.Side or "Top"
	local height = opts.Height or 30
	local anchorY = (side == "Bottom") and 1 or 0
	local margin = opts.Margin or 14

	-- Floating, centred, rounded "news chip" (offset from the screen edge) instead
	-- of a full-width strip that looks like a system banner. Default width is
	-- responsive (fills the width minus margins, capped) so it never overflows a
	-- phone screen; pass Width/Size for a fixed size.
	local size = opts.Size
		or (opts.Width and UDim2.fromOffset(opts.Width, height))
		or UDim2.new(1, -(margin * 2), 0, height)
	-- a top ticker claims a stacking slot so it doesn't load over the watermark
	local pos = opts.Position
		or (anchorY == 0 and UDim2.new(0.5, 0, 0, claimTopSlot(height)))
		or UDim2.new(0.5, 0, 1, -margin)
	local bar = Create("Frame", { Parent = Holder, AnchorPoint = Vector2.new(0.5, anchorY),
		Position = pos,
		Size = size, BorderSizePixel = 0,
		BackgroundColor3 = Color3.fromRGB(20, 24, 21), ThemeTag = { BackgroundColor3 = "Inline" } })
	if not opts.Size and not opts.Width then
		Create("UISizeConstraint", { Parent = bar, MaxSize = Vector2.new(480, math.huge) })
	end
	Create("UICorner", { Parent = bar, CornerRadius = UDim.new(0, 8) })
	Stroke(bar, "Outline")
	trackScale(bar)
	MakeDraggable(bar, bar, LibMaid) -- grab anywhere on the chip to reposition it
	-- soft drop shadow for depth
	Create("ImageLabel", { Parent = bar, BackgroundTransparency = 1, ZIndex = 0,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 30, 1, 30),
		Image = GLOW_IMAGE, ScaleType = Enum.ScaleType.Slice, SliceCenter = GLOW_SLICE,
		ImageColor3 = Color3.fromRGB(0, 0, 0), ImageTransparency = 0.55 })

	-- padded horizontal row: [tag pill] [scrolling area]; kept in its own frame so
	-- the shadow isn't dragged into the layout.
	local row = Create("Frame", { Parent = bar, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	Create("UIPadding", { Parent = row, PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6),
		PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) })
	Create("UIListLayout", { Parent = row, FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })

	local tagLabel
	if opts.Tag then
		-- compact, softly accent-tinted capsule with accent text + a thin accent
		-- rim (instead of a loud solid pill) so it reads as a clean badge.
		local tag = Create("Frame", { Parent = row, LayoutOrder = 0, Size = UDim2.new(0, 0, 0, 19),
			AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Color3.fromRGB(202, 243, 255),
			BackgroundTransparency = 0.82, ThemeTag = { BackgroundColor3 = "Accent" } })
		Create("UICorner", { Parent = tag, CornerRadius = UDim.new(1, 0) })
		Stroke(tag, "Accent", 0.5)
		Create("UIPadding", { Parent = tag, PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) })
		tagLabel = MakeText(tag, opts.Tag, { Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X,
			TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center,
			FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 11,
			TextColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { TextColor3 = "Accent" } })
	end

	local scrollArea = Create("Frame", { Parent = row, LayoutOrder = 1, BackgroundTransparency = 1,
		ClipsDescendants = true, Size = UDim2.new(1, 0, 1, 0) })
	Create("UIFlexItem", { Parent = scrollArea, FlexMode = Enum.UIFlexMode.Fill }) -- fills the remaining width
	local label = MakeText(scrollArea, table.concat(messages, sep), { AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.new(0, 0, 0, 15), AutomaticSize = Enum.AutomaticSize.X,
		TextXAlignment = Enum.TextXAlignment.Left, TextSize = 13 })

	-- edge fade: text scrolls in/out smoothly at both ends instead of hard-clipping
	local function edgeFade(isLeft: boolean)
		local f = Create("Frame", { Parent = scrollArea, ZIndex = 5, BorderSizePixel = 0,
			AnchorPoint = Vector2.new(isLeft and 0 or 1, 0.5), Position = UDim2.new(isLeft and 0 or 1, 0, 0.5, 0),
			Size = UDim2.new(0, 26, 1, 0), BackgroundColor3 = Color3.fromRGB(20, 24, 21),
			ThemeTag = { BackgroundColor3 = "Inline" } })
		Create("UIGradient", { Parent = f, Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, isLeft and 0 or 1),
			NumberSequenceKeypoint.new(1, isLeft and 1 or 0) }) })
	end
	edgeFade(true); edgeFade(false)

	-- cache the two widths (they change only on resize / SetMessages) instead of
	-- reading AbsoluteSize every frame, which can force a layout flush
	local areaW, labelW = scrollArea.AbsoluteSize.X, label.AbsoluteSize.X
	LibMaid:GiveTask(scrollArea:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() areaW = scrollArea.AbsoluteSize.X end))
	LibMaid:GiveTask(label:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() labelW = label.AbsoluteSize.X end))

	local paused, x = false, nil
	local scrollConn
	scrollConn = RunService.RenderStepped:Connect(function(dt)
		if paused or not bar.Parent or not bar.Visible then return end
		keepCapability()
		if x == nil then x = areaW end
		x = x - speed * dt
		if x <= -labelW then x = areaW end -- wrap back to the right once fully scrolled off
		label.Position = UDim2.new(0, math.floor(x), 0.5, 0)
	end)
	LibMaid:GiveTask(scrollConn)

	function ticker:SetMessages(t) messages = t; label.Text = table.concat(t, sep); x = scrollArea.AbsoluteSize.X end
	function ticker:SetText(t) ticker:SetMessages({ t }) end
	function ticker:SetSpeed(n) speed = n end
	function ticker:SetTag(t) if tagLabel then tagLabel.Text = t end end
	function ticker:Pause() paused = true end
	function ticker:Resume() paused = false end
	function ticker:SetVisibility(b) bar.Visible = b end
	function ticker:Destroy() if scrollConn then scrollConn:Disconnect() end bar:Destroy() end
	return ticker
end

local NOTIF_TYPES = {
	info    = { color = function() return Theme.Values.Accent end,   glyph = "i" },
	success = { color = function() return Color3.fromRGB(120, 230, 150) end, glyph = "✓" },
	warning = { color = function() return Color3.fromRGB(245, 205, 110) end, glyph = "!" },
	error   = { color = function() return Color3.fromRGB(245, 120, 120) end, glyph = "×" },
}

local NOTIF_WIDTH = 250

--- Show a toast notification.
--- Accepts either positional args `(title, description, duration, type)` or a
--- single config table `{Title, Description, Duration, Type, Icon}`.
--- `Type` is one of "info" | "success" | "warning" | "error".
--- Returns a handle with `:Close()` to dismiss early.
function Library:Notification(title, description: string?, duration: number?, kind: string?)
	local cfg
	if type(title) == "table" then
		cfg = title
	else
		cfg = { Title = title, Description = description, Duration = duration, Type = kind }
	end
	local ntype = cfg.Type or "info"
	duration = cfg.Duration or Config.NotificationDuration or 5
	local typeData = NOTIF_TYPES[ntype] or NOTIF_TYPES.info
	local accent = typeData.color()

	-- optional notification sound
	local soundId = cfg.Sound or Config.NotificationSound
	if soundId and soundId ~= "" then
		task.spawn(function()
			local ok, snd = pcall(function()
				local s = Instance.new("Sound")
				s.SoundId = soundId
				s.Volume = cfg.Volume or 0.5
				s.Parent = Holder
				return s
			end)
			if ok and snd then
				snd:Play()
				snd.Ended:Once(function() snd:Destroy() end)
				-- fallback cleanup if Ended never fires (e.g. bad asset), based on the
				-- sound's own length rather than a magic 5s
				task.delay(math.max(5, (snd.TimeLength > 0 and snd.TimeLength or 0) + 1), function()
					if snd.Parent then snd:Destroy() end
				end)
			end
		end)
	end

	local frame = Create("Frame", { Parent = NotifHolder, Size = UDim2.fromOffset(NOTIF_WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 2, BackgroundTransparency = 1,
		BorderColor3 = Color3.fromRGB(12, 12, 12), BackgroundColor3 = Color3.fromRGB(14, 17, 15),
		ClipsDescendants = true, ThemeTag = { BackgroundColor3 = "Background", BorderColor3 = "Border" } })
	local s = Stroke(frame, "Outline"); s.Transparency = 1
	Corner(frame)

	-- full-height left accent stripe
	local stripe = Create("Frame", { Parent = frame, Size = UDim2.new(0, 3, 1, 0), BorderSizePixel = 0,
		BackgroundColor3 = accent, BackgroundTransparency = 1 })

	-- type glyph (or custom icon)
	local glyph
	if cfg.Icon then
		glyph = Create("ImageLabel", { Parent = frame, BackgroundTransparency = 1, ImageTransparency = 1,
			Position = UDim2.fromOffset(12, 9), Size = UDim2.fromOffset(16, 16), Image = cfg.Icon, ImageColor3 = accent })
	else
		glyph = Create("TextLabel", { Parent = frame, BackgroundTransparency = 1, TextTransparency = 1,
			Position = UDim2.fromOffset(10, 7), Size = UDim2.fromOffset(16, 16), FontFace = GetFont(),
			Text = typeData.glyph, TextSize = 14, TextColor3 = accent })
	end

	-- content column (auto-stacks title / description / progress)
	local content = Create("Frame", { Parent = frame, BackgroundTransparency = 1,
		Position = UDim2.fromOffset(34, 8), Size = UDim2.new(1, -44, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	Create("UIListLayout", { Parent = content, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder })

	local titleLabel = MakeText(content, cfg.Title or "", { Size = UDim2.new(1, 0, 0, 0),
		FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 14,
		AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		TextTransparency = 1, LayoutOrder = 1 })
	local descLabel
	if cfg.Description and cfg.Description ~= "" then
		descLabel = MakeText(content, cfg.Description, { Size = UDim2.new(1, 0, 0, 0),
			FontFace = Font.fromEnum(Enum.Font.GothamMedium), TextSize = 13,
			AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
			TextTransparency = 1, TextColor3 = Color3.fromRGB(220, 220, 220),
			ThemeTag = { TextColor3 = "Text" }, LayoutOrder = 2 })
	end

	-- progress bar (shrinks over the duration), then a small bottom spacer
	local progress = Create("Frame", { Parent = content, Size = UDim2.new(1, 0, 0, 2), BorderSizePixel = 0,
		BackgroundColor3 = accent, BackgroundTransparency = 1, LayoutOrder = 3 })
	Create("Frame", { Parent = content, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 2), LayoutOrder = 4 })

	local closed = false
	local handle = {}

	function handle:Close()
		if closed or not frame.Parent then return end -- guard: :Unload() may have destroyed it
		keepCapability() -- auto-dismiss fires this from a task.delay scheduler thread
		closed = true
		-- freeze height so the collapse tween isn't fought by AutomaticSize.Y
		local h = frame.AbsoluteSize.Y
		frame.AutomaticSize = Enum.AutomaticSize.None
		frame.Size = UDim2.fromOffset(NOTIF_WIDTH, h)
		Tween.To(frame, { BackgroundTransparency = 1 })
		Tween.To(s, { Transparency = 1 })
		Tween.To(stripe, { BackgroundTransparency = 1 })
		Tween.To(glyph, glyph:IsA("ImageLabel") and { ImageTransparency = 1 } or { TextTransparency = 1 })
		Tween.To(titleLabel, { TextTransparency = 1 })
		if descLabel then Tween.To(descLabel, { TextTransparency = 1 }) end
		Tween.To(progress, { BackgroundTransparency = 1 })
		Tween.To(frame, { Size = UDim2.fromOffset(NOTIF_WIDTH, 0) })
		task.delay(0.35, function() keepCapability(); frame:Destroy() end)
	end

	-- fade in
	Tween.To(frame, { BackgroundTransparency = 0 })
	Tween.To(s, { Transparency = 0 })
	Tween.To(stripe, { BackgroundTransparency = 0 })
	Tween.To(glyph, glyph:IsA("ImageLabel") and { ImageTransparency = 0 } or { TextTransparency = 0 })
	Tween.To(titleLabel, { TextTransparency = 0 })
	if descLabel then Tween.To(descLabel, { TextTransparency = 0 }) end
	progress.BackgroundTransparency = 0
	Tween.To(progress, { Size = UDim2.new(0, 0, 0, 2) }, Tween.Info(duration, Enum.EasingStyle.Linear))

	-- optional action buttons (LayoutOrder 2.5 → between description and progress)
	if type(cfg.Buttons) == "table" and #cfg.Buttons > 0 then
		local brow = Create("Frame", { Parent = content, BackgroundTransparency = 1, ZIndex = 6,
			Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 2 })
		Create("UIListLayout", { Parent = brow, FillDirection = Enum.FillDirection.Horizontal,
			HorizontalFlex = Enum.UIFlexAlignment.Fill, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
		for i, b in cfg.Buttons do
			local nb = ElementSkin(brow, 22); nb.LayoutOrder = i; nb.ZIndex = 7
			if b.Primary then Theme.Retag(nb, { BackgroundColor3 = "Accent" }); nb.BackgroundColor3 = accent end
			MakeText(nb, b.Text or "OK", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
				TextSize = 12, ZIndex = 7,
				TextColor3 = b.Primary and Color3.fromRGB(14, 17, 15) or Color3.fromRGB(235, 235, 235),
				ThemeTag = b.Primary and { TextColor3 = "Background" } or { TextColor3 = "Text" } })
			nb.MouseButton1Click:Connect(function()
				if b.Callback then Library:SafeCall(b.Callback) end
				handle:Close()
			end)
		end
	end

	-- click to dismiss (behind the action buttons so they get the click)
	local btn = Create("TextButton", { Parent = frame, Text = "", BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1), ZIndex = 5 })
	btn.MouseButton1Click:Connect(function() handle:Close() end)

	if duration > 0 then
		task.delay(duration + 0.05, function() handle:Close() end)
	end

	return handle
end

--- Set the screen corner toasts appear in.
--- side: "BottomRight" | "BottomLeft" | "TopRight" | "TopLeft"
function Library:SetNotificationSide(side: string)
	ApplyNotificationSide(side)
end

--- Make the whole UI see-through. alpha: 0 (opaque) … 1 (invisible).
function Library:SetTransparency(alpha: number)
	ApplyTransparency(alpha)
end

--- Scale the whole UI. n: 0.5 … 2 (1 = default).
function Library:SetScale(n: number)
	ApplyScale(n)
end

--- Apply a full theme (partial tables are fine; only the given keys change).
--- Call this BEFORE :CreateSettingsPage so the color pickers reflect your style.
--- Keys: Background, Border, Inline, Element, "Hovered Element", "Page Background",
--- Outline, Gradient, Text, "Text Stroke", "Placeholder Text", Accent.
function Library:SetTheme(theme: Theme)
	Theme.Load(theme)
end

--- Register a named preset so it appears in the Settings → Theme presets dropdown.
function Library:AddTheme(name: string, theme: Theme)
	Presets[name] = theme
end

--- Set the neon glow intensity on accent bars (sliders/progress). 0 = off, 1 = max.
function Library:SetGlow(intensity: number)
	ApplyGlowIntensity(intensity)
end

--- Serialize the current theme to a JSON string ({ key = "#rrggbb", ... }).
function Library:ExportTheme(): string
	local out = {}
	for key, color in Theme.Values do
		if typeof(color) == "Color3" then out[key] = "#" .. color:ToHex() end
	end
	return HttpService:JSONEncode(out)
end

--- Apply a theme from a JSON string (as produced by ExportTheme, or hand-written
--- with "#rrggbb" / {r,g,b} values). Returns (ok, errorMessage?).
function Library:ImportTheme(json: string): (boolean, string?)
	local ok, decoded = pcall(HttpService.JSONDecode, HttpService, json)
	if not ok or type(decoded) ~= "table" then return false, "invalid JSON" end
	local theme = {}
	for key, value in decoded do
		local color
		if type(value) == "string" then
			local okc, c = pcall(Color3.fromHex, (value:gsub("#", "")))
			if okc then color = c end
		elseif type(value) == "table" and value[1] then
			color = Color3.fromRGB(value[1], value[2], value[3])
		end
		if color then theme[key] = color end
	end
	if next(theme) == nil then return false, "no valid colours found" end
	Theme.Load(theme)
	return true
end

--- Toggle element border outlines on/off (a flatter look when off).
function Library:SetOutlines(on: boolean)
	Config.Outlines = on
	for s, e in BorderStrokes do
		local ok = pcall(function()
			s.Transparency = on and e.base or 1
			if e.parent and e.parent:IsA("GuiObject") then
				e.parent.BorderSizePixel = on and e.border or 0
			end
		end)
		if not ok then BorderStrokes[s] = nil end -- prune destroyed instances
	end
end

--- Toggle glassmorphism (translucent UI + a world blur behind it while the menu is open).
function Library:SetGlass(on: boolean)
	ApplyGlass(on)
end

--- Set the glass-mode blur strength (0..40).
function Library:SetGlassBlur(n: number)
	Config.GlassBlur = math.clamp(n, 0, 40)
	refreshGlass()
end

--==============================================================================
-- Overlays: Loader, MessageBox, KeySystem
--==============================================================================

-- shared dimmed backdrop + centered panel (in ModalHolder; sibling z-index)
-- opts: Dim, Draggable (whole modal), Closable (top-right X), OnClose.
-- Returns: backdrop, content (parent your stacked content here), close, maid, panel.
local function buildModal(width: number, opts)
	opts = opts or {}
	local modalMaid = Maid.new()
	LibMaid:GiveTask(modalMaid)
	local backdrop = Create("Frame", { Parent = ModalHolder, BackgroundColor3 = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), BorderSizePixel = 0 })
	modalMaid:GiveTask(backdrop)
	if opts.Dim ~= false then Tween.To(backdrop, { BackgroundTransparency = 0.5 }) end

	local panel = Create("Frame", { Parent = backdrop, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(width, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2, BackgroundColor3 = Color3.fromRGB(14, 17, 15),
		ThemeTag = { BackgroundColor3 = "Background", BorderColor3 = "Border" } })
	Stroke(panel, "Outline")
	Corner(panel, 6)
	Create("Frame", { Parent = panel, Size = UDim2.new(1, 0, 0, 2), ZIndex = 3, BorderSizePixel = 0,
		BackgroundColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { BackgroundColor3 = "Accent" } })
	trackScale(panel)

	-- inner content holder (has the stacked layout; callers parent their content here
	-- so a close button / drag can live on the outer panel without the list moving it)
	local content = Create("Frame", { Parent = panel, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	Create("UIPadding", { Parent = content, PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 14),
		PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16) })
	Create("UIListLayout", { Parent = content, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center })

	local function close()
		Tween.To(backdrop, { BackgroundTransparency = 1 })
		local last = Tween.Fade(panel, false, Config.FadeSpeed)
		local function fin() keepCapability(); modalMaid:Clean() end
		if last then last.Completed:Once(fin) else task.delay(0.25, fin) end
	end

	-- drag by grabbing the content (labels / empty areas) — buttons & the key box
	-- sink input so they still click/type normally; moves the whole outer panel
	if opts.Draggable then MakeDraggable(panel, content, modalMaid) end

	if opts.Closable then
		local x = Create("TextButton", { Parent = panel, Text = "", AutoButtonColor = false, ZIndex = 4,
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 6), Size = UDim2.fromOffset(22, 22),
			BackgroundTransparency = 1 })
		local xl = MakeText(x, "×", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center, TextSize = 22, ZIndex = 4,
			TextColor3 = Color3.fromRGB(170, 170, 170), ThemeTag = { TextColor3 = "Placeholder Text" } })
		modalMaid:GiveTask(x.MouseEnter:Connect(function() Tween.To(xl, { TextColor3 = Theme.Values.Text }) end))
		modalMaid:GiveTask(x.MouseLeave:Connect(function() Tween.To(xl, { TextColor3 = Theme.Values["Placeholder Text"] }) end))
		modalMaid:GiveTask(x.MouseButton1Click:Connect(function()
			close()
			if opts.OnClose then pcall(opts.OnClose) end
		end))
	end

	return backdrop, content, close, modalMaid, panel
end

--- A simple progress/loading screen. Returns a handle:
---   :SetProgress(0..1)  :SetStatus(text)  :SetTitle(text)  :Finish(delay?)  :Close()
function Library:Loader(opts)
	opts = opts or {}
	local _, panel, close = buildModal(opts.Width or 320, { Dim = opts.Dim })

	if opts.Logo and opts.Logo ~= "" then
		Create("ImageLabel", { Parent = panel, BackgroundTransparency = 1, Size = UDim2.fromOffset(56, 56),
			LayoutOrder = 0, ScaleType = Enum.ScaleType.Fit, Image = AssetUrl(opts.Logo),
			ImageColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { ImageColor3 = "Accent" } })
	end
	local title = MakeText(panel, opts.Title or "Loading", { Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 1,
		FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center })
	local status = MakeText(panel, opts.Status or "Please wait…", { Size = UDim2.new(1, 0, 0, 15), LayoutOrder = 2,
		TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Color3.fromRGB(185, 185, 185),
		ThemeTag = { TextColor3 = "Placeholder Text" } })

	local track = Create("Frame", { Parent = panel, Size = UDim2.new(1, 0, 0, 8), LayoutOrder = 3,
		BorderColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 2, BackgroundColor3 = Color3.fromRGB(30, 36, 31),
		ThemeTag = { BackgroundColor3 = "Element", BorderColor3 = "Border" } })
	Stroke(track, "Outline")
	Corner(track, 3)
	local fill = Create("Frame", { Parent = track, Size = UDim2.new(0, 0, 1, 0), BorderSizePixel = 0,
		BackgroundColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { BackgroundColor3 = "Accent" } })
	Corner(fill, 3)
	addGlow(fill)

	local handle = {}
	function handle:SetProgress(a) Tween.To(fill, { Size = UDim2.new(math.clamp(a, 0, 1), 0, 1, 0) },
		Tween.Info(nil, Enum.EasingStyle.Quart)) end
	function handle:SetStatus(t) status.Text = tostring(t) end
	function handle:SetTitle(t) title.Text = tostring(t) end
	function handle:Close() close() end
	function handle:Finish(delay) handle:SetProgress(1); task.delay(delay or 0.4, close) end
	return handle
end

--- A modal message box. opts: { Title, Text, Buttons = { {Text=, Callback=, Primary=bool}, ... } }.
--- Convenience: opts.Confirm / opts.Cancel callbacks create Yes/No buttons.
function Library:MessageBox(opts)
	opts = opts or {}
	local _, panel, close = buildModal(opts.Width or 340, {})

	MakeText(panel, opts.Title or "Notice", { Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 0,
		FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center })
	if opts.Text and opts.Text ~= "" then
		MakeText(panel, opts.Text, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1,
			TextWrapped = true, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center,
			TextColor3 = Color3.fromRGB(210, 210, 210), ThemeTag = { TextColor3 = "Text" } })
	end

	local buttons = opts.Buttons
	if not buttons then
		buttons = {}
		if opts.Confirm then table.insert(buttons, { Text = opts.ConfirmText or "Confirm", Callback = opts.Confirm, Primary = true }) end
		if opts.Cancel then table.insert(buttons, { Text = opts.CancelText or "Cancel", Callback = opts.Cancel }) end
		if #buttons == 0 then buttons = { { Text = "OK", Primary = true } } end
	end

	local row = Create("Frame", { Parent = panel, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = 2 })
	Create("UIListLayout", { Parent = row, FillDirection = Enum.FillDirection.Horizontal,
		HorizontalFlex = Enum.UIFlexAlignment.Fill, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })
	for i, b in buttons do
		local btn = ElementSkin(row, 24)
		btn.LayoutOrder = i
		if b.Primary then
			Theme.Retag(btn, { BackgroundColor3 = "Accent" })
			btn.BackgroundColor3 = Theme.Values.Accent
		end
		MakeText(btn, b.Text or "OK", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
			TextColor3 = b.Primary and Color3.fromRGB(14, 17, 15) or Color3.fromRGB(235, 235, 235),
			ThemeTag = b.Primary and { TextColor3 = "Background" } or { TextColor3 = "Text" } })
		btn.MouseButton1Click:Connect(function()
			close()
			if b.Callback then Library:SafeCall(b.Callback) end
		end)
	end
	return { Close = close }
end

--- A text-input dialog. opts: { Title, Text, Placeholder, Default, Numeric,
--- Confirm = function(text), Cancel = function() }. Confirm gets the entered string.
function Library:Prompt(opts)
	opts = opts or {}
	local _, panel, close = buildModal(opts.Width or 340, { Draggable = true, Closable = true })

	MakeText(panel, opts.Title or "Input", { Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 0,
		FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center })
	if opts.Text and opts.Text ~= "" then
		MakeText(panel, opts.Text, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1,
			TextWrapped = true, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, ThemeTag = { TextColor3 = "Text" } })
	end
	local box, boxStroke = ElementSkin(panel, 32)
	box.LayoutOrder = 2
	box.AutoButtonColor = false
	local input = Create("TextBox", { Parent = box, FontFace = GetFont(), TextSize = 14, Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1, Text = opts.Default or "", ClearTextOnFocus = false,
		TextColor3 = Color3.fromRGB(235, 235, 235), TextXAlignment = Enum.TextXAlignment.Center,
		PlaceholderText = opts.Placeholder or "", PlaceholderColor3 = Color3.fromRGB(150, 153, 150),
		BorderSizePixel = 0, ThemeTag = { TextColor3 = "Text", PlaceholderColor3 = "Placeholder Text" } })
	Create("UIPadding", { Parent = input, PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) })

	local function submit()
		local text = input.Text
		if opts.Numeric and not tonumber(text) then return end
		close()
		if opts.Confirm then Library:SafeCall(opts.Confirm, text) end
	end
	input.FocusLost:Connect(function(enter) if enter then submit() end end)

	local row = Create("Frame", { Parent = panel, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 3 })
	Create("UIListLayout", { Parent = row, FillDirection = Enum.FillDirection.Horizontal,
		HorizontalFlex = Enum.UIFlexAlignment.Fill, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })
	local cancel = ElementSkin(row, 26); cancel.LayoutOrder = 1
	MakeText(cancel, opts.CancelText or "Cancel", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	cancel.MouseButton1Click:Connect(function() close(); if opts.Cancel then Library:SafeCall(opts.Cancel) end end)
	local okBtn = ElementSkin(row, 26); okBtn.LayoutOrder = 2
	Theme.Retag(okBtn, { BackgroundColor3 = "Accent" }); okBtn.BackgroundColor3 = Theme.Values.Accent
	MakeText(okBtn, opts.ConfirmText or "OK", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Color3.fromRGB(14, 17, 15), ThemeTag = { TextColor3 = "Background" } })
	okBtn.MouseButton1Click:Connect(submit)
	return { Close = close }
end

--- A scrollable changelog panel. opts: { Title, Entries }. Each entry is either a
--- plain string line, or { Version=, Date=, Notes = { "line", ... } }.
function Library:Changelog(opts)
	opts = opts or {}
	local _, panel, close = buildModal(opts.Width or 400, { Draggable = true, Closable = true })
	MakeText(panel, opts.Title or "Changelog", { Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 0,
		FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center })
	local scroll = Create("ScrollingFrame", { Parent = panel, LayoutOrder = 1, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 260), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4, BorderSizePixel = 0, ScrollBarImageColor3 = Color3.fromRGB(202, 243, 255),
		ThemeTag = { ScrollBarImageColor3 = "Accent" } })
	Create("UIListLayout", { Parent = scroll, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
	Create("UIPadding", { Parent = scroll, PaddingRight = UDim.new(0, 6) })
	local order = 0
	local function add(text, opts2)
		order += 1
		opts2 = opts2 or {}
		opts2.Parent = scroll; opts2.LayoutOrder = order
		opts2.Size = UDim2.new(1, 0, 0, 0); opts2.AutomaticSize = Enum.AutomaticSize.Y; opts2.TextWrapped = true
		opts2.TextXAlignment = Enum.TextXAlignment.Left
		return MakeText(scroll, text, opts2)
	end
	for _, e in (opts.Entries or {}) do
		if type(e) == "string" then
			add(e, { TextSize = 13, ThemeTag = { TextColor3 = "Text" } })
		elseif type(e) == "table" then
			local head = e.Version or ""
			if e.Date and e.Date ~= "" then head = head .. "  ·  " .. e.Date end
			add(head, { FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 14,
				TextColor3 = Color3.fromRGB(202, 243, 255), ThemeTag = { TextColor3 = "Accent" } })
			for _, note in (e.Notes or {}) do
				add("•  " .. note, { TextSize = 13, TextColor3 = Color3.fromRGB(205, 210, 205), ThemeTag = { TextColor3 = "Text" } })
			end
		end
	end
	return { Close = close }
end

--- A modern key-system gate. opts:
---   Title          window/hub name (accent, bold)
---   TitleColor     Color3 to pin the title colour (e.g. gold over green buttons)
---   Brand          small line under the title (e.g. "yoursite.com")
---   Badge          accent pill next to the brand (e.g. "FREE")
---   Logo           rbxassetid (no prefix) shown above the title
---   Note           instruction line (wraps, never clips)
---   Placeholder    key-box placeholder
---   UnlockText     primary button text (default "Unlock")
---   Footer         small print under the buttons (wraps)
---   SaveKey        bool — remember a valid key on disk
---   Links          { {Text=, Url=} } — stacked "Get Key" buttons (copy the url)
---   Progress       false to hide the checkpoint progress bar
---   Blocking       true  → yields the caller until a valid key, then returns true
---   Validate       function(key) -> boolean[, message]   (HTTP auth / whitelist)
---   OnSuccess      function(key)   OnFail = function()   OnClose = function() (user shut the gate)
--- The card is draggable and has a close (×) button. Non-blocking returns a handle:
---   :Close() :SetProgress(0..1) :SetStatus(text) :SetNote(text).
--- Blocking yields and returns `true` once a key is accepted, or `false` if the
--- user closes the gate — so you can bail cleanly:
---   if not VibeUI:KeySystem({ Blocking = true, ... }) then return end
--- If SaveKey and a stored key validates, it succeeds instantly.
function Library:KeySystem(opts)
	opts = opts or {}
	local closed = false
	local _, panel, close, maid, outer = buildModal(opts.Width or 380, {
		Draggable = true, Closable = true,
		OnClose = function() closed = true; if opts.OnClose then Library:SafeCall(opts.OnClose) end end,
	})
	local keyFile = Folders.Root .. "/key.txt"
	local DARK = Color3.fromRGB(14, 17, 15)

	-- subtle hover that lerps a button's fill toward a target colour
	local function bindHover(btn, base, hovered)
		maid:GiveTask(btn.MouseEnter:Connect(function() Tween.To(btn, { BackgroundColor3 = hovered }) end))
		maid:GiveTask(btn.MouseLeave:Connect(function() Tween.To(btn, { BackgroundColor3 = base }) end))
	end

	-- optional logo
	if opts.Logo and opts.Logo ~= "" then
		Create("ImageLabel", { Parent = panel, BackgroundTransparency = 1, LayoutOrder = 1,
			Size = UDim2.fromOffset(54, 54), ScaleType = Enum.ScaleType.Fit,
			Image = AssetUrl(opts.Logo), ImageColor3 = Color3.fromRGB(202, 243, 255),
			ThemeTag = { ImageColor3 = "Accent" } })
	end

	-- title (accent by default; TitleColor pins a custom colour, e.g. gold over
	-- green buttons). Wraps so a long hub name never clips.
	MakeText(panel, opts.Title or "Key System", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center,
		FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 22,
		TextColor3 = opts.TitleColor or Theme.Values.Accent,
		ThemeTag = opts.TitleColor and {} or { TextColor3 = "Accent" } })

	-- brand line + optional accent pill badge (rendered, so no broken glyphs)
	if (opts.Brand and opts.Brand ~= "") or opts.Badge then
		local brandRow = Create("Frame", { Parent = panel, BackgroundTransparency = 1, LayoutOrder = 3,
			Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
		Create("UIListLayout", { Parent = brandRow, FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder })
		if opts.Brand and opts.Brand ~= "" then
			MakeText(brandRow, opts.Brand, { LayoutOrder = 1, Size = UDim2.new(0, 0, 0, 16),
				AutomaticSize = Enum.AutomaticSize.X, TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd,
				TextColor3 = Color3.fromRGB(170, 175, 170), ThemeTag = { TextColor3 = "Placeholder Text" } })
		end
		if opts.Badge and opts.Badge ~= "" then
			local pill = Create("Frame", { Parent = brandRow, LayoutOrder = 2, Size = UDim2.new(0, 0, 0, 17),
				AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Theme.Values.Accent,
				BackgroundTransparency = 0.8, BorderSizePixel = 0, ThemeTag = { BackgroundColor3 = "Accent" } })
			Corner(pill, 5)
			Create("UIPadding", { Parent = pill, PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) })
			MakeText(pill, opts.Badge, { Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X,
				FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 11,
				TextColor3 = Theme.Values.Accent, ThemeTag = { TextColor3 = "Accent" } })
		end
	end

	-- instruction / live status line (wraps, auto-height → never clips)
	local note = MakeText(panel, opts.Note or "Enter your key below to continue. Don't have one? Get a key using the buttons below.",
		{ LayoutOrder = 4, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
		TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Color3.fromRGB(195, 198, 195),
		ThemeTag = { TextColor3 = "Text" } })

	-- checkpoint progress bar (optional)
	local progressFill
	if opts.Progress ~= false then
		local track = Create("Frame", { Parent = panel, LayoutOrder = 5, Size = UDim2.new(1, 0, 0, 6),
			BackgroundColor3 = Theme.Values.Element, BackgroundTransparency = 0.25, BorderSizePixel = 0,
			ThemeTag = { BackgroundColor3 = "Element" } })
		Corner(track, 3)
		progressFill = Create("Frame", { Parent = track, Size = UDim2.new(0, 0, 1, 0), BorderSizePixel = 0,
			BackgroundColor3 = Theme.Values.Accent, ThemeTag = { BackgroundColor3 = "Accent" } })
		Corner(progressFill, 3)
		addGlow(progressFill)
	end
	local function setProgress(a)
		if progressFill then Tween.To(progressFill, { Size = UDim2.new(math.clamp(a, 0, 1), 0, 1, 0) },
			Tween.Info(nil, Enum.EasingStyle.Quart)) end
	end

	-- key input (taller, clear placeholder, accent focus glow)
	local box, boxStroke = ElementSkin(panel, 40)
	box.LayoutOrder = 6
	box.AutoButtonColor = false
	box.ClipsDescendants = true
	local input = Create("TextBox", { Parent = box, FontFace = GetFont(), TextSize = 14, Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1, Text = "", ClearTextOnFocus = false, TextColor3 = Color3.fromRGB(235, 235, 235),
		TextXAlignment = Enum.TextXAlignment.Center, ClipsDescendants = true,
		PlaceholderText = opts.Placeholder or "Paste your key here", PlaceholderColor3 = Color3.fromRGB(150, 153, 150),
		BorderSizePixel = 0, ThemeTag = { TextColor3 = "Text", PlaceholderColor3 = "Placeholder Text" } })
	Create("UIPadding", { Parent = input, PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) })
	FocusHighlight(input, boxStroke, maid)

	local handle = {}
	local accepted = false
	local function validate(key)
		key = (key or ""):gsub("^%s+", ""):gsub("%s+$", "")
		if key == "" then
			note.Text = "Enter a key first — paste it into the box above."
			return
		end
		local ok, result, msg = pcall(opts.Validate or function() return false end, key)
		if ok and result then
			accepted = true
			if opts.SaveKey and HasFileSystem then pcall(writefile, keyFile, key) end
			setProgress(1)
			Library:Notification({ Title = "Key System", Description = "Key accepted — welcome!", Type = "success", Duration = 4 })
			close()
			if opts.OnSuccess then Library:SafeCall(opts.OnSuccess, key) end
		else
			note.Text = msg or "That key is invalid or expired. Try again."
			Library:Notification({ Title = "Key System", Description = msg or "Invalid key.", Type = "error", Duration = 5 })
			-- shake the whole modal
			local p = outer.Position
			Tween.To(outer, { Position = p + UDim2.fromOffset(8, 0) }, Tween.Info(0.05))
			task.delay(0.05, function() Tween.To(outer, { Position = p }, Tween.Info(0.12, Enum.EasingStyle.Elastic)) end)
			if opts.OnFail then Library:SafeCall(opts.OnFail) end
		end
	end

	-- primary "Unlock" button (full width, accent, hover)
	local unlock = Create("TextButton", { Parent = panel, Text = "", AutoButtonColor = false, LayoutOrder = 7,
		Size = UDim2.new(1, 0, 0, 42), BorderSizePixel = 0, BackgroundColor3 = Theme.Values.Accent,
		ThemeTag = { BackgroundColor3 = "Accent" } })
	Corner(unlock, 6)
	MakeText(unlock, opts.UnlockText or "Unlock", { Size = UDim2.fromScale(1, 1), TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center, FontFace = Font.fromEnum(Enum.Font.GothamBold), TextSize = 15,
		TextColor3 = DARK, ThemeTag = { TextColor3 = "Background" } })
	bindHover(unlock, Theme.Values.Accent, Theme.Values.Accent:Lerp(Color3.new(1, 1, 1), 0.14))
	maid:GiveTask(unlock.MouseButton1Click:Connect(function() validate(input.Text) end))
	input.FocusLost:Connect(function(enter) if enter then validate(input.Text) end end)

	-- secondary "Get Key" buttons, stacked full-width (no horizontal clipping)
	for i, link in (opts.Links or {}) do
		local lb = ElementSkin(panel, 36)
		lb.LayoutOrder = 7 + i
		lb.AutoButtonColor = false
		MakeText(lb, link.Text or "Get a Key", { Size = UDim2.fromScale(1, 1), TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center, FontFace = Font.fromEnum(Enum.Font.GothamMedium), TextSize = 14,
			TextColor3 = Theme.Values.Accent, ThemeTag = { TextColor3 = "Accent" } })
		bindHover(lb, Theme.Values.Element, Theme.Values["Hovered Element"])
		maid:GiveTask(lb.MouseButton1Click:Connect(function()
			if link.Url and setclipboard then pcall(setclipboard, link.Url) end
			note.Text = "Key link copied — open it in your browser, finish the checkpoints, then paste your key here."
			setProgress(0.5)
			Library:Notification({ Title = "Key System", Description = "Link copied to clipboard.", Type = "info", Duration = 4 })
		end))
	end

	-- footer small print (wraps, auto-height → never clips)
	if opts.Footer and opts.Footer ~= "" then
		MakeText(panel, opts.Footer, { LayoutOrder = 100, Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Color3.fromRGB(135, 138, 135),
			ThemeTag = { TextColor3 = "Placeholder Text" } })
	end

	function handle:Close() close() end
	function handle:SetProgress(a) setProgress(a) end
	function handle:SetStatus(t) note.Text = tostring(t) end
	function handle:SetNote(t) note.Text = tostring(t) end

	-- try a previously-saved key
	if opts.SaveKey and HasFileSystem and isfile(keyFile) then
		task.defer(function() validate(readfile(keyFile)) end)
	end

	-- Blocking gate: yield the caller until a key is accepted (→ true) or the user
	-- closes the gate (→ false). Lets you gate a whole hub in one line:
	--   if not VibeUI:KeySystem({ Blocking = true, ... }) then return end
	if opts.Blocking then
		while not accepted and not closed do task.wait(0.05) end
		return accepted
	end
	return handle
end

--==============================================================================
-- Settings page (Theming / Configs / Settings)
--==============================================================================

function Library:CreateSettingsPage(window, watermark, keybindList)
	local tab = window:Tab({ Name = "Settings", Columns = 2 })

	-- Theming
	local themeSection = tab:Section({ Name = "Theme presets", Side = 1 })
	local presetNames = {}
	for name in Presets do table.insert(presetNames, name) end
	-- push the live theme back into the "Theme colors" pickers after a preset/import,
	-- so their swatches + saved *_Theme flags match what the user actually sees.
	-- Without this, a saved config carries stale per-key colors that fight the
	-- ThemePreset flag on load (whichever setter runs last wins → wrong theme).
	local themePickers = {}
	local function syncThemePickers()
		for key, cp in themePickers do
			local v = Theme.Values[key]
			if v then cp:Set(v) end
		end
	end
	-- NOTE: no Default here on purpose — defaulting would call Theme.Load on
	-- creation and clobber any custom theme the user set before this page.
	themeSection:Dropdown({ Name = "Preset", Flag = "ThemePreset", Items = presetNames,
		Callback = function(name)
			if Presets[name] then Theme.Load(Presets[name]); syncThemePickers() end
		end })
	themeSection:Toggle({ Name = "Outlines", Flag = "Outlines", Default = Config.Outlines,
		Callback = function(v) Library:SetOutlines(v) end })

	local colorsSection = tab:Section({ Name = "Theme colors", Side = 1 })
	for key, value in Theme.Values do
		themePickers[key] = colorsSection:Label(key):AddColorpicker({
			Flag = key .. "_Theme", Default = value,
			Callback = function(color) Theme.Set(key, color) end,
		})
	end

	-- Theme JSON: export the live theme / import a pasted one (portable across hubs)
	local jsonSection = tab:Section({ Name = "Theme JSON", Side = 1 })
	local jsonBox = jsonSection:Textbox({ Name = "Theme JSON", Flag = "ThemeJSON",
		Placeholder = "Paste theme JSON, then Import…" })
	local jrow = jsonSection:Button()
	jrow:Add("Export", function()
		local json = Library:ExportTheme()
		jsonBox:Set(json)
		if setclipboard then pcall(setclipboard, json) end
		Library:Notification({ Title = "Theme", Description = "Exported to the box + clipboard.", Type = "success", Duration = 4 })
	end)
	jrow:Add("Import", function()
		local ok, err = Library:ImportTheme(jsonBox:Get())
		if ok then
			syncThemePickers() -- reflect the imported colours in the pickers + their flags
			Library:Notification({ Title = "Theme", Description = "Theme imported.", Type = "success", Duration = 4 })
		else
			Library:Notification({ Title = "Theme", Description = "Import failed: " .. tostring(err), Type = "error", Duration = 5 })
		end
	end)

	-- Configs
	if HasFileSystem then
		local cfgSection = tab:Section({ Name = "Configs", Side = 2 })
		local cfgName, cfgSelected, autoDD
		local function cfgNames()
			local n = { "None" }
			for _, c in Library:ListConfigs() do n[#n + 1] = c end
			return n
		end
		local cfgList = cfgSection:Searchbox({ Name = "Configs", Flag = "ConfigList", Items = Library:ListConfigs(),
			Callback = function(v) cfgSelected = v end })
		cfgSection:Textbox({ Name = "Config name", Flag = "ConfigName", Placeholder = "name..",
			Callback = function(v) cfgName = v end })
		local cd = cfgSection:Button()
		cd:Add("Create", function()
			if cfgName and cfgName ~= "" then
				-- Creating over a name that already exists REPLACES it, because
				-- SaveConfig is a writefile. That is the right behaviour, but
				-- reporting "Created" for what was really an overwrite is not --
				-- it reads as a new config until you notice the old one is gone.
				local existed = Library:ReadConfig(cfgName) ~= nil
				if Library:SaveConfig(cfgName) then
					Library:Notification("Configs",
						(existed and "Replaced '" or "Created '") .. cfgName .. "'", 4, "success")
					cfgList:Refresh(Library:ListConfigs())
					if autoDD then autoDD:Refresh(cfgNames()) end
				end
			else
				Library:Notification("Configs", "Type a name first.", 4, "warning")
			end
		end)
		cd:Add("Delete", function()
			if cfgSelected then
				Library:DeleteConfig(cfgSelected)
				Library:Notification("Configs", "Deleted '" .. cfgSelected .. "'", 4, "warning")
				cfgSelected = nil -- the file is gone; clear so a second Delete can't re-notify a stale name
				cfgList:Refresh(Library:ListConfigs())
				if autoDD then autoDD:Refresh(cfgNames()) end
			end
		end)
		local ls = cfgSection:Button()
		ls:Add("Load", function()
			if cfgSelected then
				local raw = Library:ReadConfig(cfgSelected)
				if raw then
					local ok, err = Library:LoadConfig(raw)
					if ok then Library:Notification("Configs", "Loaded '" .. cfgSelected .. "'", 4, "success")
					else Library:Notification("Configs", "Load failed: " .. tostring(err), 6, "error") end
				end
			end
		end)
		ls:Add("Save", function()
			-- Save always overwrites its target -- SaveConfig is a writefile, which
			-- replaces the file outright. What was missing was a target: with nothing
			-- picked in the dropdown this was a silent no-op, no write and no message,
			-- which reads exactly like "saving is broken".
			-- The SELECTION wins over the name box on purpose. The dropdown is what
			-- shows which config you are on, and a stale name left in the box must
			-- never silently redirect the save somewhere else. The box is only a
			-- fallback so the button still does something on a fresh profile where
			-- nothing has been selected yet.
			local name = (cfgSelected ~= nil and cfgSelected ~= "" and cfgSelected)
				or (cfgName ~= nil and cfgName ~= "" and cfgName) or nil
			if not name then
				Library:Notification("Configs", "Pick a config or type a name first.", 4, "warning")
				return
			end
			local existed = Library:ReadConfig(name) ~= nil
			if Library:SaveConfig(name) then
				Library:Notification("Configs",
					(existed and "Overwrote '" or "Saved '") .. name .. "'", 4, "success")
				cfgList:Refresh(Library:ListConfigs())
				if autoDD then autoDD:Refresh(cfgNames()) end
			else
				Library:Notification("Configs", "Could not save '" .. name .. "'.", 5, "error")
			end
		end)
		-- auto-load: which config is applied automatically next launch (per game)
		autoDD = cfgSection:Dropdown({ Name = "Auto load (this game)", Flag = "__AutoLoad",
			Items = cfgNames(), Default = Library:GetAutoLoad() or "None",
			Callback = function(v) Library:SetAutoLoad(v) end })
	end

	-- Config JSON: export/import all flags as JSON (works without filesystem too,
	-- via clipboard) so configs are portable across hubs and executors.
	local cjsonSection = tab:Section({ Name = "Config JSON", Side = 2 })
	local cjsonBox = cjsonSection:Textbox({ Name = "Config JSON", Flag = "ConfigJSON",
		Placeholder = "Paste config JSON, then Import…" })
	local cjrow = cjsonSection:Button()
	cjrow:Add("Export", function()
		local json = Library:GetConfig()
		cjsonBox:Set(json)
		if setclipboard then pcall(setclipboard, json) end
		Library:Notification({ Title = "Config", Description = "Exported to the box + clipboard.", Type = "success", Duration = 4 })
	end)
	cjrow:Add("Import", function()
		local ok, err = Library:LoadConfig(cjsonBox:Get())
		if ok then
			Library:Notification({ Title = "Config", Description = "Config imported.", Type = "success", Duration = 4 })
		else
			Library:Notification({ Title = "Config", Description = "Import failed: " .. tostring(err), Type = "error", Duration = 5 })
		end
	end)

	-- Settings
	local settingsSection = tab:Section({ Name = "Interface", Side = 2 })
	if watermark then
		settingsSection:Toggle({ Name = "Watermark", Flag = "ShowWatermark", Default = true,
			Callback = function(v) watermark:SetVisibility(v) end })
	end
	if keybindList then
		settingsSection:Toggle({ Name = "Keybind list", Flag = "ShowKeybinds", Default = true,
			Callback = function(v) keybindList:SetVisibility(v) end })
		settingsSection:Toggle({ Name = "Show keybind title", Flag = "KeybindTitleShown", Default = true,
			Callback = function(v) keybindList:SetTitleVisible(v) end })
		settingsSection:Toggle({ Name = "Keybind rich text", Flag = "KeybindRichText", Default = false,
			Callback = function(v) keybindList:SetRichText(v) end })
		settingsSection:Textbox({ Name = "Keybind title", Flag = "KeybindTitle", Placeholder = "Keybinds",
			Callback = function(v) keybindList:SetTitle((v and v ~= "") and v or "Keybinds") end })
	end
	settingsSection:Toggle({ Name = "Custom cursor", Flag = "CustomCursor", Default = Config.CustomCursor,
		Callback = function(v)
			Config.CustomCursor = v
			CursorBg.Visible = v and window.IsOpen
			if CursorBg.Visible then -- snap to the pointer now so it appears immediately
				local m = MousePos()
				CursorBg.Position = UDim2.fromOffset(m.X, m.Y)
			end
			UserInputService.MouseIconEnabled = (not v) or (not window.IsOpen)
		end })
	settingsSection:Dropdown({ Name = "Notifications", Flag = "NotifSide",
		Items = { "BottomRight", "BottomLeft", "TopRight", "TopLeft" }, Default = Config.NotificationSide,
		Callback = function(v)
			ApplyNotificationSide(v)
			Library:Notification({ Title = "Notifications", Description = "Now anchored " .. v, Type = "info", Duration = 3 })
		end })
	settingsSection:Toggle({ Name = "Top-bar layout", Flag = "TopLayout", Default = (window.Layout == "Top"),
		Callback = function(v) window:SetLayout(v and "Top" or "Side") end })
	settingsSection:Slider({ Name = "UI scale", Flag = "UIScale", Min = 0.5, Max = 2, Decimals = 0.05,
		Default = Config.Scale, Callback = function(v) ApplyScale(v) end })
	settingsSection:Slider({ Name = "UI transparency", Flag = "UITransparency", Min = 0, Max = 1, Decimals = 0.01,
		Default = Config.Transparency, Suffix = "", Callback = function(v) ApplyTransparency(v) end })
	settingsSection:Slider({ Name = "Glow intensity", Flag = "GlowIntensity", Min = 0, Max = 1, Decimals = 0.01,
		Default = Config.GlowIntensity, Suffix = "", Callback = function(v) ApplyGlowIntensity(v) end })
	settingsSection:Toggle({ Name = "Glass mode", Flag = "Glass", Default = Config.Glass,
		Callback = function(v) Library:SetGlass(v) end })
	settingsSection:Slider({ Name = "Glass blur", Flag = "GlassBlur", Min = 0, Max = 40, Decimals = 1,
		Default = Config.GlassBlur, Suffix = "", Callback = function(v) Library:SetGlassBlur(v) end })
	settingsSection:Slider({ Name = "Notif. duration", Flag = "NotifDuration", Min = 1, Max = 15, Decimals = 0.5, Suffix = "s",
		Default = Config.NotificationDuration, Callback = function(v) Config.NotificationDuration = v end })
	settingsSection:Toggle({ Name = "Notif. sounds", Flag = "NotifSounds", Default = Config.NotificationSound ~= "",
		Callback = function(v) Config.NotificationSound = v and "rbxassetid://9080003278" or "" end })
	settingsSection:Slider({ Name = "Fade time", Flag = "FadeTime", Min = 0, Max = 1, Decimals = 0.01,
		Default = Config.FadeSpeed, Callback = function(v) Config.FadeSpeed = v end })
	settingsSection:Slider({ Name = "Tween time", Flag = "TweenTime", Min = 0, Max = 1, Decimals = 0.01,
		Default = Config.Tween.Time, Callback = function(v) Config.Tween.Time = v end })
	settingsSection:Dropdown({ Name = "Tween style", Flag = "TweenStyle",
		Items = { "Linear", "Quad", "Quart", "Cubic", "Sine", "Back", "Bounce", "Elastic", "Exponential" },
		Default = "Quad", Callback = function(v) Config.Tween.Style = Enum.EasingStyle[v] end })
	settingsSection:Label("Menu keybind"):AddKeybind({ Name = "Menu", Flag = "MenuKeybind",
		Default = Config.MenuKeybind, Mode = "Toggle",
		-- OnChanged, not Callback: this resyncs which key opens the menu, so it has to run when
		-- the binding is rebound or restored from a config -- not when the key is pressed.
		OnChanged = function()
			local f = Library.Flags["MenuKeybind"]
			if f and f.Key then
				local ok, enum = pcall(function() return Enum.KeyCode[(f.Key:gsub("Enum.KeyCode.", ""))] end)
				if ok then Config.MenuKeybind = enum end
			end
		end })
	settingsSection:Button():Add("Unload", function() Library:Unload() end)

	-- apply the auto-load config once, after the whole UI (and all its setters) exist
	local auto = Library:GetAutoLoad()
	if auto and not Library.SkipAutoLoad then
		task.defer(function()
			local raw = Library:ReadConfig(auto)
			if raw then Library:LoadConfig(raw) end
		end)
	end

	return tab
end

--==============================================================================
-- Unload
--==============================================================================

function Library:Unload()
	LibMaid:Clean()
	UserInputService.MouseIconEnabled = true
	if getgenv then getgenv().VibeUI = nil end
	shared.VibeUI = nil
end

--==============================================================================
-- Finalize
--==============================================================================

Input.Init()

if getgenv then getgenv().VibeUI = Library end
shared.VibeUI = Library

Library.LoadTime = os.clock() - LoadStart

return Library



end
bundled.Pages = function()
local function toggle(id, name, default, info)
	return { id = id, name = name, default = default == true, kind = "Toggle", info = info }
end
local function slider(id, name, min, max, default, info, step)
	return { id = id, name = name, default = default, kind = "Slider", min = min, max = max, info = info, step = step }
end
local function select(id, name, catalog, multi, default, info)
	return { id = id, name = name, catalog = catalog, multi = multi, default = default or (multi and {} or ""), kind = "Dropdown", info = info }
end
local function input(id, name, default, placeholder)
	return { id = id, name = name, default = default, placeholder = placeholder, kind = "Textbox" }
end
local function button(id, name)
	return { id = id, name = name, kind = "Button" }
end

return {
	{ name = "Farm", sections = {
		{ "Auto Farm", 1, {
			toggle("farm", "Auto Farm"),
			toggle("antiAFK", "Anti-AFK", true, "Send a keepalive input when Roblox reports that you are idle."),
			toggle("nearest", "Auto Attack Nearest", false, "Allows unlisted enemies when no target filters are selected."),
			select("targets", "Target Enemies", "enemies", true),
			select("preferred", "Priority Enemies", "enemies", true),
			button("refresh", "Refresh Enemy List"),
			toggle("shiny", "Shiny Enemies First"),
			toggle("biggerGroupsFirst", "Bigger Groups First", false, "Clear the largest eligible group first, then check again. Equal-sized groups use your other targeting preferences."),
			toggle("waitForTeam", "Wait For Team", false, "After teleporting to an enemy, wait for your team to catch up before attacking. Raids have a separate toggle."),
			slider("maxLevel", "Max Enemy Level", 0, 100, 0, "Zero allows all levels."),
			toggle("questFirst", "Quest Targets First", true),
		} },
		{ "Performance", 1, {
			toggle("boostFPS", "Boost FPS", false, "Reduce textures, shadows, effects and water detail in small batches. Simplify materials and lower rendering quality where supported. Turn off to restore."),
			toggle("limitFPS", "Enable FPS Limit", false, "Apply the chosen cap. Turning this off keeps your chosen number."),
			slider("fpsCap", "FPS Limit", 1, 240, 30, "Used when Enable FPS Limit is on. Requires executor support."),
			toggle("blackScreen", "Black Screen Mode", false, "Show the farming overlay and disable 3D rendering where supported."),
		} },
		{ "World Bosses", 1, {
			toggle("boss", "Auto World Boss"), toggle("bossReady", "Wait Until Strong Enough", true),
			toggle("bossRepeat", "Repeat Cleared Boss", false, "Enable Auto World Boss and select a boss. Retry after results or return to its gate if retry is unavailable."), select("bossChoice", "Boss To Repeat", "bosses"),
		} },
		{ "Zone Queue", 1, {
			toggle("zoneQueue", "Use Zone Queue", false, "Farm every eligible enemy within 25 studs of each marker, in placement order. Applies in the overworld."),
			button("addZone", "Add Zone"), button("clearZones", "Clear Zones"),
		} },
		{ "Combat", 2, {
			toggle("abilities", "Auto Abilities", true), toggle("guardBreak", "Abilities On Guard Break", true),
			toggle("drops", "Auto Collect Drops", true),
		} },
		{ "World", 2, {
			select("world", "Travel To", "worlds"), button("travel", "Travel"),
			toggle("newest", "Farm Newest World"), toggle("chests", "Auto Open Chests", true),
			toggle("questItems", "Auto Quest Items", true), toggle("repair", "Auto Repair & Upgrade"),
			toggle("christmasGifts", "Auto Christmas Gifts", false, "Travel to detected gifts in unlocked worlds. Works without Auto Farm. Temporarily takes priority over Zone Queue and newest-world travel."),
			select("repairs", "Repairs To Buy", "repairs", true),
		} },
	} },
	{ name = "Champions", sections = {
		{ "Team", 1, {
			toggle("equip", "Auto Equip Best"), toggle("ascend", "Auto Ascend"),
			toggle("ascendMythic", "Ascend Mythics"), toggle("evolve", "Auto Evolve"),
		} },
		{ "Traits", 1, {
			select("traitChampion", "Champions", "champions"), button("refreshTrait", "Refresh Champions"),
			select("traitSlot", "Trait Slot", "slots", false, "1"), select("stopTraits", "Stop On Traits", "traits", true),
			toggle("reroll", "Auto Reroll Trait", false, "Keeps rolling until a selected trait appears. Any trait outside Stop On Traits can be replaced."),
			slider("rerollDelay", "Reroll Delay (seconds)", 0.1, 5, 1, "Minimum time between rolls. The hub waits longer if the game requests it.", 0.05),
		} },
		{ "Leveling", 2, {
			toggle("feed", "Auto Feed Team"), select("fruits", "Fruits", "fruits", true),
			select("levelChampions", "Champions To Level", "champions", true), button("refreshFeed", "Refresh Champions"),
			toggle("buyFruit", "Buy Fruit For Feeding"), input("keepGold", "Keep Gold", "0", "0"),
		} },
		{ "Dismantle", 2, {
			toggle("dismantle", "Auto Dismantle"), select("dismantleRarities", "Rarities to Dismantle", "rarities", true),
			toggle("keepAscended", "Keep Ascended", true), toggle("onlyFull", "Only When Storage Is Full", true),
		} },
	} },
	{ name = "Summon", sections = {
		{ "Auto Summon", 1, {
			select("banner", "Banner", "banners"),
            select("holidayCurrency", "Holiday Currency", "holidayCurrencies", false, "choose", "Holiday Banner only. Never spends the other currency."),
            select("booster", "Luck Booster", "boosters"),
			slider("pulls", "Pulls Per Summon", 1, 10, 10, "Maximum follows your purchased summon capacity."), toggle("summon", "Auto Summon"),
			slider("summonBudget", "Session Summon Budget", 0, 100000, 0, "0 is unlimited. Counts attempted banner costs until the hub reloads.", 50),
		} },
		{ "Options", 2, { toggle("unlockBanners", "Auto Unlock Banners") } },
	} },
	{ name = "Quests", sections = {
		{ "Quests", 1, { toggle("accept", "Auto Accept Quests", true), toggle("claim", "Auto Claim Quests", true), toggle("questTasks", "Do Quest Tasks", false, "Only runs permitted tasks below. Auto Feed Team and Auto Quest Items are independent.") } },
        { "Quest Permissions", 1, {
            toggle("questCollect", "Collect Nearby Quest Items", true, "Collect quest items within 100 studs."),
            toggle("questEquip", "Allow Team Changes", false, "Allow equip objectives to change your lineup."),
            select("questChampion", "Quest Champion", "champions", false, "", "Choose one exact copy. It must be equipped to receive fruit."),
            select("questFruits", "Allowed Quest Fruits", "fruits", true, {}, "Empty blocks all fruit. Quest tasks never buy fruit."),
            toggle("questFeed", "Allow One Quest Feed", false, "Use one approved fruit for a feeding or leveling objective. Turns off before sending the request."),
        } },
		{ "Rewards", 2, { toggle("daily", "Auto Daily Bonus", true), toggle("milestones", "Auto Milestones", true), toggle("discoveries", "Auto Index Rewards", true),
			toggle("pass", "Auto Champion Pass", true), toggle("freeRewards", "Auto Claim Free Rewards", true) } },
	} },
	{ name = "Gamemodes", sections = {
		{ "Defense", 1, {
            toggle("defense", "Auto Defense", false, "Queue solo or ready an existing Defense lobby. Protect the crystal independently of Auto Farm."),
            toggle("defenseCards", "Auto Pick Upgrades", true),
            select("defensePreferred", "Preferred Upgrade", "defenseOptions", false, "might"),
            toggle("defenseWaves", "Start Next Wave", true),
            toggle("defenseRetry", "Retry Defense", true),
        } },
        { "Missions", 1, { toggle("missions", "Auto Missions"), toggle("missionReady", "Wait Until Strong Enough", true),
			toggle("skipScenes", "Skip Story Scenes", true) } },
		{ "After a Run", 1, {
			select("afterMission", "After A Mission", "afterRun", false, "world"),
			select("afterRaid", "After A Raid", "afterRun", false, "world"), toggle("vote", "Auto Vote"),
			slider("voteDelay", "Wait Before Voting", 0, 60, 5), toggle("leaveJoined", "Leave If Someone Joined You"),
		} },
		{ "Retreat", 1, {
			toggle("retreat", "Auto Retreat"), slider("retreatBelow", "Retreat Below HP %", 0, 99, 30),
			slider("returnAt", "Return At HP %", 1, 100, 80),
		} },
		{ "Challenge", 2, {
			select("raidChoice", "Raid", "raids"), slider("raidTier", "Raid Tier", 0, 10, 0),
			toggle("raids", "Auto Raid"), toggle("raidChests", "Collect Raid Chests"),
			toggle("useKeys", "Use Keys On Big Chests", true), toggle("raidBossFirst", "Raid Boss First", true),
			toggle("raidWaitForTeam", "Wait For Team", false, "After teleporting to an enemy in a raid, wait for your team to catch up before attacking."),
		} },
		{ "Raid Cards", 2, {}, "cards" },
	} },
	{ name = "Shops", sections = {
		{ "Merchant", 1, {
			select("offers", "Offers", "offers", true),
			slider("shopQuantity", "Amount", 1, 1, 1, "Uses the game's purchase limit. Auto Buy checks the selected offer's stock and affordability."),
			slider("shopDelay", "Buy Delay (seconds)", 0.1, 5, 0.25, "Minimum time after a successful purchase before Auto Buy can buy again.", 0.05),
			toggle("buy", "Auto Buy"),
		} },
	} },
	{ name = "Webhook", sections = {
		{ "Discord Connection", 1, {
			{ id = "webhookAddress", name = "Webhook URL", kind = "WebhookAddress" },
			toggle("webhook", "Enable Automatic Messages", false, "Enables Discord event alerts and scheduled stats reports. Manual sends are always available."),
			button("testWebhook", "Test Connection"),
			input("discordUser", "Mention User ID", "", "Optional numeric ID"),
			toggle("everyone", "Mention Everyone", false, "Adds an @everyone mention to messages sent to this webhook."),
		} },
		{ "Session Stats", 2, {
			select("statsResources", "Tracked Materials", "statsResources", true, {"gems", "gold"}, "Applies to the floating panel, black screen overlay and Discord stats reports."),
			toggle("showTracker", "Show Stats Panel", true, "Show the floating session stats panel."),
			button("resetStats", "Reset Session Stats"),
		} },
		{ "Stats Reports", 2, {
			toggle("statsWebhook", "Send Scheduled Reports", false, "Sends session stats for the tracked materials when automatic messages are enabled."),
			slider("statsInterval", "Report Interval (seconds)", 60, 3600, 300),
			button("sendStats", "Send Stats Now"),
		} },
		{ "Event Alerts", 1, {
			toggle("runResults", "Run Results", true),
			toggle("rareSummons", "Rare Summons", true),
			select("summonRarities", "Summon Rarities", "rarities", true, { "epic", "legendary", "mythic" }),
		} },
	} },
	{ name = "Priority", columns = 1, sections = { { "Activity order", 1, {}, "priority" } } },
}

end
bundled.Settings = function()
local Settings = {}

Settings.activities = { "Missions", "Raid", "World Boss", "Chests", "Quest Items", "Auto Summon", "Auto Farm" }
function Settings.order(value, allowed)
	local result, seen = {}, {}
	if type(value) == "table" then
		for _, id in ipairs(value) do
			if table.find(allowed, id) and not seen[id] then
				seen[id] = true
				table.insert(result, id)
			end
		end
	end
	for _, id in ipairs(allowed) do
		if not seen[id] then table.insert(result, id) end
	end
	return result
end

function Settings.new(pages)
	local self = { fields = {}, values = {} }
	for _, page in ipairs(pages) do
		for _, section in ipairs(page.sections) do
			for _, field in ipairs(section[3]) do
				if field.default ~= nil then self.fields[field.id] = field end
			end
		end
	end
	return setmetatable(self, { __index = Settings })
end

local function canonical(items, id)
	for _, option in ipairs(items) do
		if option.id == id or option.aliases and table.find(option.aliases, id) then return option.id end
	end
	return nil
end

local function normalize(field, value, catalogs)
	local kind = field.kind
	if kind == "Dropdown" then
		local items = catalogs[field.catalog] or {}
		if not field.multi then return canonical(items, value) or "" end
		local result = {}
		if type(value) == "table" then
			for _, id in ipairs(value) do
				if field.catalog == "rarities" and type(id) == "string" then
					for _, option in ipairs(items) do
						if string.lower(option.id) == string.lower(id) then id = option.id; break end
					end
				end
				id = canonical(items, id)
				if id and not table.find(result, id) then table.insert(result, id) end
			end
		end
		return result
	elseif kind == "Toggle" then
		if type(value) == "boolean" then return value end
	elseif kind == "Slider" then
		if type(value) == "number" and value == value then
			local scale = 1 / (field.step or 1)
			return math.clamp(math.round(math.clamp(value, field.min, field.max) * scale) / scale, field.min, field.max)
		end
	elseif field.id == "keepGold" then
		local amount = tonumber(value)
		if amount and amount >= 0 and amount <= 1000000000 then return tostring(math.floor(amount)) end
	elseif type(value) == "string" and #value <= 20 and value:match("^%d*$") then
		return value
	end
	return field.default
end

function Settings:restore(input, catalogs, cardIds)
	local values = {}
	for id, field in pairs(self.fields) do
		local value = input[id]
		if id == "blackScreen" and value == nil then value = input.blackOverlay == true or input.disable3D == true end
		if id == "limitFPS" and value == nil then value = type(input.fpsCap) == "number" and input.fpsCap > 0 end
		if id == "fpsCap" and value == 0 then value = field.default end
		if value == nil then value = field.default end
		values[id] = normalize(field, value, catalogs)
	end
	if values.returnAt <= values.retreatBelow then values.returnAt = values.retreatBelow + 1 end
	values.priority = Settings.order(input.priority, Settings.activities)
	values.cards = Settings.order(input.cards, cardIds)
	self.values = values
end

function Settings:set(id, value, catalogs)
	local field = self.fields[id]
	local checked = normalize(field, value, catalogs)
	if (id == "returnAt" and checked <= self.values.retreatBelow)
		or (id == "retreatBelow" and checked >= self.values.returnAt) then
		return false, "Return HP must exceed retreat HP."
	end
	self.values[id] = checked
	return true
end

return Settings

end
bundled.OrderList = function()
local UserInputService = game:GetService("UserInputService")

local OrderList = {}

local function button(parent, text, width, right)
	local item = Instance.new("TextButton")
	item.AnchorPoint = Vector2.new(1, 0)
	item.Position = UDim2.new(1, right, 0, 0)
	item.Size = UDim2.fromOffset(width, 30)
	item.BackgroundTransparency = 1
	item.Font = Enum.Font.GothamMedium
	item.TextSize = 14
	item.TextColor3 = Color3.fromRGB(218, 222, 229)
	item.Text = text
	item.Parent = parent
	return item
end

function OrderList.new(parent, maid, onChange)
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.AutomaticSize = Enum.AutomaticSize.Y
	root.Size = UDim2.fromScale(1, 0)
	root.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = root

	local rows = {}
	local order, labels, drag = {}, {}, nil
	-- The row instances own their input connections and disconnect on destruction.
	local view = {}

	local function move(id, to)
		local from = table.find(order, id)
		if not from then return end
		to = math.clamp(to, 1, #order)
		if from == to then return end
		table.remove(order, from)
		table.insert(order, to, id)
		view:set(order, labels)
		onChange(table.clone(order))
	end

	maid:GiveTask(UserInputService.InputEnded:Connect(function(input)
		if not drag or (input ~= drag.input and input.UserInputType ~= Enum.UserInputType.MouseButton1) then return end
		local current = drag
		drag = nil
		if not root.Visible or not root.Parent.Visible then return end
		local y = input.Position.Y
		if math.abs(current.y - y) < 6 then return end
		local first = rows[order[1]]
		local last = rows[order[#order]]
		if not first or y < first.AbsolutePosition.Y - 12 or y > last.AbsolutePosition.Y + last.AbsoluteSize.Y + 12 then return end
		local closest, distance = 1, math.huge
		for index, id in ipairs(order) do
			local row = rows[id]
			local delta = math.abs(y - row.AbsolutePosition.Y - row.AbsoluteSize.Y / 2)
			if delta < distance then closest, distance = index, delta end
		end
		move(current.id, closest)
	end))

	function view:set(ids, display)
		drag = nil
		for _, row in pairs(rows) do row:Destroy() end
		table.clear(rows)
		order, labels = table.clone(ids), display
		for index, id in ipairs(order) do
			local row = Instance.new("Frame")
			row.Name = "OrderRow"
			row.LayoutOrder = index
			row.Size = UDim2.new(1, 0, 0, 30)
			row.BackgroundColor3 = Color3.fromRGB(40, 44, 52)
			row.BorderSizePixel = 0
			row.Parent = root
			rows[id] = row
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 6)
			corner.Parent = row
			local rank = Instance.new("TextLabel")
			rank.BackgroundTransparency = 1
			rank.Size = UDim2.fromOffset(29, 30)
			rank.Font = Enum.Font.GothamBold
			rank.TextSize = 12
			rank.TextColor3 = Color3.fromRGB(255, 151, 68)
			rank.Text = tostring(index)
			rank.Parent = row
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromOffset(30, 0)
			label.Size = UDim2.new(1, -112, 1, 0)
			label.Font = Enum.Font.GothamMedium
			label.TextSize = 12
			label.TextColor3 = Color3.fromRGB(243, 245, 249)
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextTruncate = Enum.TextTruncate.AtEnd
			label.Text = labels[id] or id
			label.Parent = row
			button(row, "↑", 25, -52).Activated:Connect(function() move(id, index - 1) end)
			button(row, "↓", 25, -27).Activated:Connect(function() move(id, index + 1) end)
			local grip = button(row, "⠿", 27, 0)
			grip.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					drag = { id = id, y = input.Position.Y, input = input }
				end
			end)
		end
	end

	return view
end

return OrderList

end
bundled.LiveRewards = function()
-- Verified against Anime Champions X client services through Roblox MCP.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Fusion = require(ReplicatedStorage.Packages.Fusion)
local Quests = require(ReplicatedStorage.Config.Quests)
local QuestLogic = require(ReplicatedStorage.Shared.QuestLogic)
local MilestoneLogic = require(ReplicatedStorage.Shared.MilestoneLogic)
local Npcs = require(ReplicatedStorage.Config.Npcs)
local NpcModels = require(ReplicatedStorage.Client.npc.NpcModels)
local QuestContext = require(ReplicatedStorage.Client.services.ClientQuestContext)
local Data = require(ReplicatedStorage.Client.services.ClientDataService).Fusion
local SeasonPass = require(ReplicatedStorage.Client.services.ClientSeasonPassService)
local ChampionRanking = require(ReplicatedStorage.Shared.ChampionRanking)
local UIGlobals = require(ReplicatedStorage.Client.services.ClientUIService.UIGlobals)
local Network = require(ReplicatedStorage.Network)
local IndexRewards=require(ReplicatedStorage.Client.services.ClientIndexRewards)
local Rewards = {}

function Rewards.new(state, settings)
    local self = { busy = false, moving = false, message = "Checking quests and rewards", claimed = {}, failures = {}, records = {}, nextCheck = 0 }
    local player = Players.LocalPlayer
    local function read(field)
        return Data[field] and Fusion.peek(Data[field]) or {}
    end
    local function npcAvailable(id)
        if Fusion.peek(UIGlobals.GamemodeId)~="overworld" then return nil end
        local definition = Npcs.get(id)
        return definition and definition.overworldWorldId == player:GetAttribute("OverworldWorldId") and NpcModels.shown(id)
    end
    local function operation(key, flag, label, invoke, npc)
        if not settings.values[flag] then return nil end
        local record = self.records[key]
        if record and (record.done or record.attempts >= 3 or os.clock() < record.retryAt) then return nil end
        if npc and not npcAvailable(npc) then return nil end
        return { key = key, flag = flag, label = label, invoke = invoke, npc = npc }
    end
    local function selectAction()
        local context = Fusion.peek(QuestContext)
        for _, line in pairs(Quests.getAllLines()) do
            for _, id in ipairs(line.quests) do
                if QuestLogic.getQuestState(id, context) == "claimable" then
                    local npc = QuestLogic.handInNpc(id, context)
                    local action = operation("claim/" .. id, "claim", "Turn in " .. Quests.getQuest(id).displayName, function()
                        if QuestLogic.getQuestState(id, Fusion.peek(QuestContext)) ~= "claimable" then return true end
                        return Network.ClaimQuest:InvokeServer(id)
                    end, npc)
                    if action then return action end
                end
            end
        end
        if QuestLogic.getDailyBonusProgress(context).state == "claimable" then
            local action = operation("daily/" .. tostring(Quests.dailyCurrentDay()), "daily", "Claim daily bonus", function()
                return Network.ClaimDailyBonus:InvokeServer()
            end)
            if action then return action end
        end
        if settings.values.discoveries then
            local index=Fusion.peek(IndexRewards)
            if index and index.count>0 then
                local keys=table.clone(index.discoveries.ids)
                for _,tier in ipairs(index.tiers)do table.insert(keys,tostring(tier.trackId).."/"..tostring(tier.tier))end
                table.sort(keys)
                local action=operation("index/"..table.concat(keys,","),"discoveries","Claim index rewards",function()
                    if Fusion.peek(IndexRewards).count<=0 then return true end
                    return Network.ClaimAllDiscoveries:InvokeServer()
                end)
                if action then return action end
            end
        end
        local milestoneContext = { stats = read("Stats"), discoveredCharacters = read("DiscoveredCharacters"), claimedMilestones = read("ClaimedMilestones") }
        for _, tier in ipairs(MilestoneLogic.allReadyTiers(milestoneContext)) do
            local action = operation("milestone/" .. tier.trackId .. "/" .. tier.tier, "milestones", "Claim milestone " .. tier.name, function()
                return Network.ClaimMilestone:InvokeServer(tier.trackId)
            end)
            if action then return action end
        end
        local pass = SeasonPass.Progress and Fusion.peek(SeasonPass.Progress)
        if pass then
            for tier = 1, pass.tier do
                if not pass.claimed.free[tier] then
                    local action = operation("pass/free/" .. tier, "pass", "Claim Champion Pass tier " .. tier, function()
                        return Network.ClaimSeasonPassReward:InvokeServer(tier, "free")
                    end)
                    if action then return action end
                end
            end
        end
        local purchased = read("PurchasedPacks")
        for key, eligible in pairs(read("FreeClaims")) do
            if eligible == true and not purchased[key] then
                local action = operation("free/" .. key, "freeRewards", "Claim free reward " .. key, function()
                    return Network.ClaimFreeProduct:InvokeServer(key)
                end)
                if action then return action end
            end
        end
        if settings.values.accept then
            for _, line in pairs(Quests.getAllLines()) do
                for _, id in ipairs(line.quests) do
                    local offer = QuestLogic.getOffer(id, context)
                    if offer and offer.available and QuestLogic.npcPresent(offer.npcId, context) then
                        local action = operation("accept/" .. id, "accept", "Accept " .. Quests.getQuest(id).displayName, function()
                            if not Fusion.peek(QuestContext).metGivers[offer.npcId] then
                                Network.MeetNpc:FireServer(offer.npcId)
                            end
                            if QuestLogic.metBeforeAccept(id, Fusion.peek(QuestContext)) then
                                return Network.ClaimNpcOffer:InvokeServer(offer.npcId, id)
                            end
                            return Network.AcceptNpcQuest:InvokeServer(offer.npcId, id)
                        end, offer.npcId)
                        if action then return action end
                    end
                end
            end
        end
        local v = settings.values
        if v.equip and not Fusion.peek(UIGlobals.TeamChangeBlock) then
            local current = read("EquippedChampions")
            local best = ChampionRanking.pickBest(read("Champions"), Fusion.peek(Data.EquipSlots), current)
            if table.concat(current, ",") ~= table.concat(best, ",") then
                return operation("equip/" .. table.concat(best, ",") .. "/from/" .. table.concat(current, ","), "equip", "Equip best team", function()
                    Network.SetEquippedChampions:FireServer(best)
                    task.wait(1)
                    return table.concat(read("EquippedChampions"), ",") == table.concat(best, ","), "Team change was not confirmed"
                end)
            end
        end
    end
    function self:questTargets()
        local context = Fusion.peek(QuestContext)
        local targets = {}
        for id, progress in pairs(context.questProgress) do
            if QuestLogic.getQuestState(id, context) == "in_progress" then
                local definition = Quests.getQuest(id)
                for index, objective in ipairs(definition.objectives) do
                    if (objective.kind == "kill" or objective.kind=="collect") and (QuestLogic.countOf(progress, index) or 0) < objective.target then
                        targets[objective.enemyId or "*"] = true
                    elseif objective.kind=="event" and (QuestLogic.countOf(progress,index) or 0)<objective.target and (objective.event=="glistening_kill" or objective.event=="basic_attack_kill" or objective.event=="ability_cast" or objective.event=="super_effective_hit" or objective.event=="auto_attack_kill") then
                        targets["*"]=true
                    end
                end
            end
        end
        return targets
    end
    function self:tick(now)
        if state.destroyed then return end
        if self.busy then
            if now - self.startedAt > 15 then self.message = "Waiting for server response · " .. self.currentLabel end
            return
        end
        if now < self.nextCheck then return end
        self.nextCheck = now + 1
        local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
        if not humanoid or humanoid.Health <= 0 then self.message = "Waiting for respawn"; return end
        local action = selectAction()
        if not action then
            self.message = next(self.failures) and "Some requests failed. Toggle that feature to retry." or "No eligible quests or rewards"
            return
        end
        self.busy, self.moving = true, action.npc ~= nil
        self.startedAt, self.currentLabel = now, action.label
        self.message = action.label
        task.spawn(function()
            local ok, success, reason = pcall(function()
                if action.npc then
                    local model = npcAvailable(action.npc)
                    if not model then return false, "NPC is unavailable in the current world" end
                    local destination = model:GetPivot().Position + Vector3.new(0, 2, 7)
                    player.Character:PivotTo(CFrame.lookAt(destination, model:GetPivot().Position))
                    task.wait(0.35)
                end
                if state.destroyed or not settings.values[action.flag] then return false, "Cancelled" end
                return action.invoke()
            end)
            if state.destroyed then return end
            self.busy, self.moving = false, false
            if reason == "Cancelled" then self.message = "Cancelled"; return end
            local previous = self.records[action.key]
            local attempts = (previous and previous.attempts or 0) + 1
            self.records[action.key] = { done = ok and success == true, attempts = attempts, retryAt = os.clock() + 5 * attempts }
            if ok and success == true then
                self.claimed[action.key] = true
                self.failures[action.key] = nil
                self.message = action.label .. " · completed"
            else
                self.failures[action.key] = ok and tostring(reason or "Server rejected request") or tostring(success)
                self.message = action.label .. " · " .. self.failures[action.key]
            end
        end)
    end
    function self:reset()
        for key, record in pairs(self.records) do if not record.done then self.records[key] = nil end end
        table.clear(self.failures)
        self.nextCheck = 0
    end
    return self
end
return Rewards

end
bundled.LiveGame = function()
local R = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Fusion = require(R.Packages.Fusion)
local Data = require(R.Client.services.ClientDataService).Fusion
local Network = require(R.Network)
local Overworld = require(R.Config.OverworldMode)
local Banners = require(R.Config.BannerConfig)
local BannerRules = require(R.Shared.BannerRules)
local Items = require(R.Shared.ItemDefs)
local Characters = require(R.Shared.CharacterDefs)
local Merchants = require(R.Config.MerchantCatalog)
local Repairs = require(R.Config.Repairs)
local RepairRules = require(R.Shared.RepairRules)
local Quests = require(R.Config.Quests)
local Bosses = require(R.Config.Bosses)
local Traits = require(R.Shared.TraitDefs)
local Raid = require(R.Config.RaidRun)
local Storage = require(R.Config.ChampionStorageConfig)
local Travel = require(R.Client.services.ClientOverworldTravelService)
local BannerService = require(R.Client.services.ClientBannerService)
local Purchase = require(R.Client.services.ClientPurchaseService)
local Vip = require(R.Shared.VipPass)
local Globals=require(R.Client.services.ClientUIService.UIGlobals)
local SummonPrice = bundled.SummonPrice()
local bannerLabel = bundled.BannerLabel()
local Game = {}
Game.shopQuantityLimit = Merchants.maxQuantity
local traitRarityOrder = {common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5, mythic = 6, cosmic = 7, secret = 8}
function Game.read(key) return Data[key] and Fusion.peek(Data[key]) end
function Game.world() return Players.LocalPlayer:GetAttribute("OverworldWorldId") end
function Game.extraPulls()
    return RepairRules.extraPulls(Game.read("Repaired"),Game.read("ExtraPulls"))
end
function Game.pullCapacity(id)
    local extra=Game.extraPulls()
    if Banners[id] then return BannerRules.maxPulls(Banners[id],extra),extra end
    local maximum=1
    for _,bannerId in ipairs(BannerRules.orderedIds())do
        local banner = Banners[bannerId]
        if banner then maximum = math.max(maximum, BannerRules.maxPulls(banner, extra)) end
    end
    return maximum,extra
end
local function bannerContext()
    return BannerService.progress(Fusion.peek)
end
local function add(list, id, label) table.insert(list, { id = tostring(id), label = label or tostring(id) }) end
function Game.catalogs(preferences)
    local result = { banners={}, boosters={}, worlds={}, repairs={}, offers={}, champions={}, feedChampions={}, fruits={},
        rarities={}, traits={}, slots={}, bosses={}, raids={}, cards={}, statsResources={}, afterRun={{id="world",label="Back To World"}} }
    local cleared = Game.read("ClearedBosses")
    for _, id in ipairs(BannerRules.orderedIds()) do
        local d = Banners[id]
        local label = bannerLabel(id, d, Overworld.getWorld)
        if label then
            add(result.banners, id, label .. (BannerRules.isUnlocked(id, bannerContext()) and "" or " (locked)"))
        end
    end
    add(result.boosters,"none","None")
    for _, id in ipairs(Items.ids()) do
        local d = Items.get(id)
        if Items.isReleased(id) then
            add(result.statsResources,id,d.displayName)
            if d.boost and d.boost.kind == "luck" then add(result.boosters,id,d.displayName) end
            if Items.isFeedable(id) then add(result.fruits,id,d.displayName) end
        end
    end
    for _, id in ipairs(Overworld.getTravelAreaIds()) do
        if id==Overworld.CITY_ID or Overworld.isWorldReleased(id) then
            add(result.worlds,id,Overworld.getAreaName(id) .. ((id==Overworld.CITY_ID or Overworld.isWorldUnlocked(cleared,id)) and "" or " (locked)"))
        end
    end
    for _, id in ipairs(Repairs.ids()) do
        local d = Repairs.get(id)
        local worldId = Repairs.worldOf(d)
        if not worldId or worldId == Game.world() then add(result.repairs,id,d.label .. " [" .. id .. "]") end
    end
    for merchantId, merchant in pairs(Merchants.getAll()) do
        if Merchants.isOpen(merchant,workspace:GetServerTimeNow()) then
            for _, index in ipairs(Merchants.listedOffers(merchant.offers,cleared)) do
                local offer = merchant.offers[index]
                if not offer or not offer.itemId then continue end
                local shop=merchant.displayName:gsub(" Merchant$","")
                local price=offer.price>=1000 and string.format("%gk",offer.price/1000) or tostring(offer.price)
                local currency=Items.get(merchant.currencyId).displayName
                local label=shop .. " · " .. Items.get(offer.itemId).displayName .. " · " .. price .. (Merchants.isOfferUnlocked(offer,cleared) and "" or " (locked)")
                add(result.offers,merchantId .. ":" .. index,label)
                result.offers[#result.offers].description=merchant.displayName .. " · " .. Items.get(offer.itemId).displayName .. " · " .. offer.price .. " " .. currency
            end
        end
    end
    local equipped=Game.read("EquippedChampions") or {}
    local champions=Game.read("Champions") or {}
    local identifiers={}
    for uid in pairs(champions) do table.insert(identifiers,uid) end
    table.sort(identifiers)
    local copies={}
    local Level=require(R.Config.LevelConfig)
    for _,uid in ipairs(identifiers) do
        local champion=champions[uid]
        copies[champion.id]=(copies[champion.id] or 0)+1
        local slot=table.find(equipped,uid)
        local label=(slot and "Equipped "..slot.." · " or "")..Characters.get(champion.id).displayName.." #"..copies[champion.id].." · Lv "..Level.resolve(champion).level
        add(result.champions,uid,label)
        if slot or preferences and preferences.equippedOnly==false then add(result.feedChampions,uid,label) end
    end
    local Rarities=require(R.Config.RarityConfig)
    for _, id in ipairs(Rarities.ORDER) do add(result.rarities,id,Rarities.getDisplayName(id)) end
    local traitRanks = {}
    for _, id in ipairs(Traits.ids()) do
        local trait = Traits.get(id)
        local label = trait.displayName
        local rarity = type(trait.rarity) == "string" and trait.rarity:lower() or ""
        traitRanks[tostring(id)] = traitRarityOrder[rarity] or 0
        if rarity ~= "" then
            label ..= " · " .. rarity:gsub("%f[%a]%l", string.upper)
        end
        add(result.traits, id, label)
    end
    for _, id in ipairs(Traits.slotIds()) do add(result.slots,id,tostring(id)) end
    for id in pairs(Bosses.getAll()) do add(result.bosses,id,Bosses.getName(id)) end
    for _, id in ipairs(Raid.getBaseIds()) do add(result.raids,id,Raid.getBase(id).displayName) end
    for _, id in ipairs(Raid.getBoonIds()) do add(result.cards,id,Raid.getBoon(id).name) end
    for name, list in pairs(result) do
        if name == "traits" then
            table.sort(list, function(a, b)
                local aRank, bRank = traitRanks[a.id], traitRanks[b.id]
                if aRank ~= bRank then return aRank > bRank end
                if a.label ~= b.label then return a.label < b.label end
                return a.id < b.id
            end)
        else
            table.sort(list, function(a, b) return a.label < b.label end)
        end
    end
    result.holidayCurrencies=SummonPrice.options
    return result
end
function Game.new(state,settings)
    local self = { busy=false, message="Idle", nextCheck=0, sequence=0 }
    local function submit(label, callback, shopDelay)
        self.busy=true
        self.shopActive=shopDelay~=nil
        self.message=label
        task.spawn(function()
            if state.destroyed then return end
            local ok, success, reason=pcall(callback)
            if state.destroyed then return end
            self.busy=false
            local accepted=ok and success
            self.failures=accepted and 0 or (self.failures or 0)+1
            self.shopActive=accepted and shopDelay~=nil
            local delay=accepted and (shopDelay or 3) or math.min(30,3*2^self.failures)
            self.nextCheck=os.clock()+delay
            self.message=accepted and label .. " · completed" or label .. " · " .. tostring(ok and reason or success)
        end)
    end
    function self:travel(id)
        if self.busy then return false,"Another request is in progress" end
        if not table.find(Overworld.getTravelAreaIds(),id) then return false,"Select a world" end
        if id~=Overworld.CITY_ID and not Overworld.isWorldUnlocked(Game.read("ClearedBosses"),id) then return false,"World is locked" end
        submit("Travel",function()
            Travel.Travel(id)
            local deadline=os.clock()+12
            repeat task.wait(0.25) until state.destroyed or Game.world()==id or os.clock()>deadline
            return Game.world()==id,"World travel was not confirmed"
        end)
        return true
    end
    function self:summonPlan(v,items)
        if Fusion.peek(Globals.GamemodeId)~="overworld" then return nil,"Summoning waits for the current run to finish" end
        local id=v.banner
        local banner=Banners[id]
        if not banner then return nil,"Select a banner" end
        local context=bannerContext()
        if not BannerRules.isUnlocked(id,context) then return nil,"Selected banner is locked" end
        if not BannerRules.isOpen(banner,context.running,workspace:GetServerTimeNow()) then return nil,"Banner closed" end
        if BannerService.IsPulling() then return nil,"Waiting for current summon" end
        if not BannerRules.isPullCount(banner,v.pulls,Game.extraPulls()) then return nil,"Pull quantity exceeds your current capacity" end
        if Storage.room(Game.read("Champions") or {},Game.read("ChampionStorageCapacity"))<v.pulls then return nil,"Champion storage full" end
        local vip=(Fusion.peek(Purchase.OwnedPasses) or {})[Vip.KEY]==true
        local quote,reason=SummonPrice.quote(BannerRules,banner,v,vip,items,self.summonSpent or 0)
        if not quote then return nil,reason end
        local pulls=v.pulls
        local booster=v.booster~="" and v.booster~="none" and v.booster or nil
        if booster and (items[booster] or 0)<1 then return nil,"Selected booster is unavailable" end
        return function()
            if state.destroyed or not settings.values.summon then return false,"Cancelled" end
            -- An uncertain response may still have cost currency.
            self.summonSpent = (self.summonSpent or 0) + quote.cost
            local results=Network.PullFromBanner:InvokeServer(id,pulls,booster,quote.currency)
            if type(results)=="table" and next(results) and self.emit then self.emit("summon",results) end
            return type(results)=="table" and next(results)~=nil,"Summon was rejected"
        end
    end
    local function buy(v,items)
        for _, selection in ipairs(v.offers) do
            local merchantId,index=selection:match("^([^:]+):(%d+)$")
            local merchant=Merchants.get(merchantId)
            local offer=merchant and merchant.offers[tonumber(index)]
            local serverNow=workspace:GetServerTimeNow()
            if offer and offer.itemId and Merchants.isOpen(merchant,serverNow) and Merchants.isOfferUnlocked(offer,Game.read("ClearedBosses")) then
                local quantity=Merchants.getPackSize(offer)*v.shopQuantity
                local weekly=(Game.read("MerchantWeeklyBuys") or {})[Merchants.weeklyKey(merchantId,offer.itemId)]
                local left=Merchants.weeklyLeft(offer,weekly,Quests.dailyWeekOf(serverNow))
                local balance=items[merchant.currencyId] or 0
                local reserve=merchant.currencyId=="gold" and tonumber(v.keepGold) or 0
                local available=Merchants.getMaxAffordableQuantity(offer,math.max(0,balance-reserve),left)
                if quantity<=available and Merchants.isPurchaseQuantityValid(offer,quantity) then
                    submit(string.format("Buy %d × %s",quantity,Items.get(offer.itemId).displayName),function()
                        if not settings.values.buy then return false,"Cancelled" end
                        if Network.PurchaseMerchantOffer:InvokeServer(merchantId,tonumber(index),quantity) ~= true then
                            return false,"Purchase rejected"
                        end
                        if reserve>0 then
                            local expected=balance-Merchants.getTotalPrice(offer,quantity)
                            local deadline=os.clock()+2
                            while not state.destroyed and settings.values.buy do
                                local currentItems=Game.read("Items")
                                if currentItems and (currentItems.gold or 0)<=expected then break end
                                if os.clock()>=deadline then
                                    state.setOption("buy",false)
                                    return false,"Purchased, but Gold balance did not sync. Auto Buy paused."
                                end
                                task.wait(0.05)
                            end
                        end
                        return true
                    end,v.shopDelay)
                    return
                end
            end
        end
        self.shopActive=false
        self.message="Selected offers are unavailable at the requested quantity"
    end
    function self:tickShop(now)
        if not self.shopActive or self.busy or now<self.nextCheck then return end
        local v=settings.values
        if not v.buy or Fusion.peek(Globals.GamemodeId)~="overworld" then self.shopActive=false; return end
        -- The regular tick arbitrates other enabled world services.
        if v.newest or v.unlockBanners or v.repair or v.summon then return end
        buy(v,Game.read("Items") or {})
    end
    function self:tick(now,maximumRank,giftActive)
        if state.destroyed or self.busy or now<self.nextCheck then return end
        self.nextCheck=now+1
        local v=settings.values
        local items=Game.read("Items") or {}
        if Fusion.peek(Globals.GamemodeId)~="overworld" then self.message="World services wait for the current run to finish"; return end
        if self.failures and self.failures>=3 then self.message="Three requests failed. Toggle the feature to retry."; return end
        if v.newest and not giftActive then
            local newest=Overworld.latestWorldId(Game.read("ClearedBosses"))
            if newest and newest~=Game.world() then self:travel(newest); return end
        end
        if v.unlockBanners then
            for _, id in ipairs(BannerRules.orderedIds()) do
                if Banners[id] and Banners[id].world and Banners[id].world==Game.world() and BannerRules.canUnlock(id,bannerContext()) then
                    submit("Unlock banner",function() return Network.UnlockBanner:InvokeServer(id) end); return
                end
            end
        end
        if v.repair then
            for _, id in ipairs(v.repairs) do
                local plan=RepairRules.planRepair(Game.read("Repaired"),Game.read("ClearedBosses"),items,id)
                if plan then submit("Repair " .. id,function() return Network.RepairObject:InvokeServer(id) end); return end
            end
        end
        if v.summon and (table.find(v.priority,"Auto Summon") or 99)<=(maximumRank or math.huge) then
            local callback,reason=self:summonPlan(v,items)
            if callback then
                local selected,currency=v.banner,v.holidayCurrency
                submit("Summon",function()
                    local current=settings.values
                    if current.banner~=selected or (selected=="holiday" and current.holidayCurrency~=currency) then
                        return false,"Summon selection changed"
                    end
                    local fresh, why = self:summonPlan(settings.values,Game.read("Items") or {})
                    if not fresh then return false, why end
                    return fresh()
                end)
                return
            end
            self.message=reason
        end
        if v.buy then buy(v,items) end
    end
    return self
end
return Game

end
bundled.LiveProgression = function()
local R = game:GetService("ReplicatedStorage")
local Fusion = require(R.Packages.Fusion)
local Data = require(R.Client.services.ClientDataService).Fusion
local Network = require(R.Network)
local Rules = require(R.Shared.ChampionRules)
local Evolve = require(R.Shared.EvolveRules)
local Traits = require(R.Shared.TraitDefs)
local Characters = require(R.Shared.CharacterDefs)
local Feed = require(R.Config.ChampionFeedConfig)
local Caps = require(R.Shared.ChampionLevelCap)
local Storage = require(R.Config.ChampionStorageConfig)
local Merchant = require(R.Config.MerchantCatalog)
local UIGlobals = require(R.Client.services.ClientUIService.UIGlobals)
local Quests=require(R.Config.Quests)
local QuestLogic=require(R.Shared.QuestLogic)
local QuestContext=require(R.Client.services.ClientQuestContext)
local Policy=bundled.QuestPolicy()
local Localize=require(R.Packages.Localize)
local Progression = {}
local Lineup=bundled.LiveLineup()
local function read(key) return Fusion.peek(Data[key]) end
local function request(remote, ...)
    local result = remote:InvokeServer(...)
    if type(result)=="table" then return result.success==true,result.reason end
    return result==true,"Request was refused"
end
function Progression.plan(v)
    if Fusion.peek(UIGlobals.TeamChangeBlock) then return nil,Fusion.peek(UIGlobals.TeamChangeBlock) end
    local champions = read("Champions") or {}
    local items = read("Items") or {}
    local equipped = read("EquippedChampions") or {}
    local function isEquipped(uid) return table.find(equipped,uid)~=nil end
    local minorFeed=false
    if v.questTasks and (v.questEquip or v.questFeed) then
        local context=Fusion.peek(QuestContext)
        for questId,progress in pairs(context.questProgress) do
            if QuestLogic.getQuestState(questId,context)=="in_progress" then
                for index,objective in ipairs(Quests.getQuest(questId).objectives) do
                    if not QuestLogic.evaluateObjective(objective,context,QuestLogic.countOf(progress,index)).met then
                        if objective.kind=="event" and (objective.event=="champion_fed" or objective.event=="champion_level") then minorFeed=true end
                        if objective.kind=="equip" and Policy.canEquip(v) then
                            for uid,champion in pairs(champions) do
                                local definition=Characters.get(champion.id)
                                if not isEquipped(uid) and (not objective.element or definition.element==objective.element) and (not objective.shiny or champion.shiny) then
                                    local team=Lineup.forQuest(champions,equipped,uid,read("EquipSlots") or 1,Rules)
                                    if team then
                                        return {flag="questTasks",label="Equip quest champion",run=function(current)
                                            if not Policy.canEquip(current()) then return false,"Cancelled" end
                                            Network.SetEquippedChampions:FireServer(team)
                                            return true
                                        end}
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    local uid = v.questChampion
    if minorFeed and v.questFeed and champions[uid] then
        for _,fruit in ipairs(v.questFruits or {}) do
            if Policy.canFeed(v,uid,equipped,fruit) and (items[fruit] or 0)>0 then
                local selected = {[fruit]=1}
                if Feed.resolve(champions[uid],selected,Caps.hardForCleared(read("ClearedBosses"))).xpGranted>0 then
                    return {flag="questFeed",label="Quest feed: "..fruit,run=function(current,_,disarm)
                        return Policy.feedOnce(current(),uid,read("EquippedChampions") or {},fruit,disarm,function(id,fruitItems)
                            return request(Network.FeedChampion,id,fruitItems)
                        end)
                    end}
                end
            end
        end
    end
    if v.reroll then
        if #v.stopTraits == 0 then return nil, "Select a trait to stop on" end
        local uid = v.traitChampion
        local champion = champions[uid]
        local slot = v.traitSlot
        if champion and Traits.isSlotUnlocked(champion,slot) then
            local current = (champion.traits or {})[slot]
            if table.find(v.stopTraits,current) then return nil,"Desired trait reached" end
            if (items[Traits.REROLL_CURRENCY] or 0)>=Traits.REROLL_COST then
                return {flag = "reroll", label = "Rerolling trait", successDelay = 0, run = function(currentSettings, updateStatus)
                    local rateLimitFloor, nextRollAt, consecutiveLimits = 0, 0, 0
                    while true do
                        local delay = nextRollAt - os.clock()
                        if delay > 0 then task.wait(delay) end
                        local currentValues = currentSettings()
                        if not currentValues or not currentValues.reroll or currentValues.traitChampion ~= uid
                            or currentValues.traitSlot ~= slot or #currentValues.stopTraits == 0 then
                            return true, "Reroll stopped"
                        end
                        local balance = (read("Items") or {})[Traits.REROLL_CURRENCY] or 0
                        local before = (read("Champions") or {})[uid]
                        if not before or not Traits.isSlotUnlocked(before, slot) or Fusion.peek(UIGlobals.TeamChangeBlock) then
                            return false, "Champion or trait slot is unavailable"
                        end
                        local oldTrait = (before.traits or {})[slot]
                        if table.find(currentValues.stopTraits, oldTrait) then return true, "Desired trait reached" end
                        if balance < Traits.REROLL_COST then return true, "Out of trait tokens" end

                        updateStatus("Rerolling trait")
                        local result = Network.RerollChampionTrait:InvokeServer(uid, slot)
                        nextRollAt = os.clock() + math.max(currentValues.rerollDelay, rateLimitFloor)
                        if type(result) ~= "table" or result.success ~= true then
                            local reason = type(result) == "table" and result.reason or nil
                            local template = type(reason) == "table" and reason.template or reason
                            if type(template) == "string" and template:lower():match("^%s*slow down[%p%s]*$") then
                                consecutiveLimits += 1
                                if consecutiveLimits >= 3 then
                                    return false, "Game is still rate limiting rolls. Auto Reroll paused.", true
                                end
                                local backoff = 2 ^ consecutiveLimits
                                rateLimitFloor = math.max(rateLimitFloor, backoff)
                                local wait = math.max(currentValues.rerollDelay, rateLimitFloor)
                                nextRollAt = os.clock() + wait
                                updateStatus(string.format("Game rate limit. Waiting %gs", wait))
                                continue
                            end
                            if type(reason) == "table" then reason = Localize.PlayerText.show(reason) end
                            return false, type(reason) == "string" and reason or "Server rejected the roll", true
                        end
                        consecutiveLimits = 0
                        local rolled = result.traitId
                        if type(rolled) ~= "string" or rolled == "" then
                            return false, "Server did not report the rolled trait", true
                        end
                        local latest = currentSettings()
                        if not latest or not latest.reroll or latest.traitChampion ~= uid or latest.traitSlot ~= slot then
                            return true, "Reroll stopped"
                        end
                        if table.find(latest.stopTraits, rolled) then return true, "Desired trait reached" end

                        local deadline = os.clock() + 6
                        local confirmed = false
                        repeat
                            local updated = (read("Champions") or {})[uid]
                            local tokens = (read("Items") or {})[Traits.REROLL_CURRENCY] or 0
                            -- An identical trait does not require a replacement champion record.
                            if updated and (updated.traits or {})[slot] == rolled and tokens <= balance - Traits.REROLL_COST then
                                confirmed = true
                                break
                            end
                            task.wait(0.05)
                        until os.clock() >= deadline
                        if not confirmed then return false, "Roll accepted, but the trait or token balance did not sync", true end
                    end
                end}
            end
            return nil, "Out of trait tokens"
        end
    end
    for uid,champion in pairs(champions) do
        if v.ascend and (v.ascendMythic or Characters.get(champion.id).rarity~="Mythic") then
            local copies = Rules.autoFill(champions,uid,isEquipped)
            if Rules.planStarUp(champions,uid,copies,isEquipped) then
                return {flag="ascend",label="Ascend champion",run=function() return request(Network.FuseChampion,uid,copies) end}
            end
        end
        if v.evolve and Evolve.plan(champions,items,uid) then
            return {flag="evolve",label="Evolve champion",run=function() return request(Network.EvolveChampion,uid) end}
        end
        local feeding = v.feed and (not v.equippedOnly or isEquipped(uid)) and (#v.levelChampions>0 and table.find(v.levelChampions,uid) or #v.levelChampions==0 and isEquipped(uid))
        if feeding then
            for _,fruit in ipairs(v.fruits) do
                if (items[fruit] or 0)>0 then
                    local selected={[fruit]=1}
                    local preview=Feed.resolve(champion,selected,Caps.hardForCleared(read("ClearedBosses")))
                    if preview.xpGranted>0 then
                        return {flag="feed",label="Feed champion",run=function() return request(Network.FeedChampion,uid,selected) end}
                    end
                elseif v.feed and v.buyFruit then
                    local merchant=Merchant.get("GoldMerchant")
                    for index,offer in ipairs(merchant.offers) do
                        if offer.itemId==fruit and Merchant.isOfferUnlocked(offer,read("ClearedBosses")) and (items.gold or 0)-offer.price>=(tonumber(v.keepGold) or 0) then
                            return {flag="buyFruit",label="Buy feeding fruit",run=function() return request(Network.PurchaseMerchantOffer,"GoldMerchant",index,Merchant.getPackSize(offer)) end}
                        end
                    end
                end
            end
        end
    end
    if v.dismantle and (not v.onlyFull or Storage.room(champions,read("ChampionStorageCapacity"))<=0) then
        local selected={}
        for uid,champion in pairs(champions) do
            if table.find(v.dismantleRarities,Characters.get(champion.id).rarity) and not Rules.consumeBlock(champion,isEquipped(uid)) and (not v.keepAscended or (champion.stars or 0)==0) then
                table.insert(selected,uid)
            end
        end
        if #selected>0 then return {flag="dismantle",label="Dismantle selected rarities",run=function() return request(Network.DismantleChampions,selected) end} end
    end
    return nil,"No eligible champion actions"
end
return Progression

end
bundled.LiveLoot = function()
local R=game:GetService("ReplicatedStorage")
local Players=game:GetService("Players")
local Fusion=require(R.Packages.Fusion)
local Context=require(R.Client.services.ClientQuestContext)
local QuestLogic=require(R.Shared.QuestLogic)
local QuestItems=require(R.Config.QuestItems)
local Chest=require(R.Shared.ChestClaimants)
local Network=require(R.Network)
local world=require(R.Shared.ecs.world)
local C=require(R.Shared.Components)
local Data=require(R.Client.services.ClientDataService).Fusion
local Policy=bundled.QuestPolicy()
local Loot={}
local magnetized={}
function Loot.magnet(v)
    if not v.drops then return end
    local character=Players.LocalPlayer.Character
    if not character then return end
    local destination=character:GetPivot().Position+Vector3.new(0,1,0)
    local visible={}
    for entity,position,drop in world:query(C.Position,C.DropInfo):with(C.Drop) do
        if drop.id then visible[drop.id]=true end
        if drop.id and not magnetized[drop.id] and drop.state=="idle" and (drop.pickupAt or 0)<=os.clock() and (position-destination).Magnitude<=100 then
            local updated=table.clone(drop)
            updated.state="windup"
            updated.phaseStartedAt=os.clock()
            updated.windupStartPos=destination
            updated.bounceStartedAt=nil
            world:set(entity,C.Position,destination)
            world:set(entity,C.DropInfo,updated)
            magnetized[drop.id]=true
        end
    end
    for id in pairs(magnetized) do if not visible[id] then magnetized[id]=nil end end
end
function Loot.plans(v)
    local plans={}
    local player=Players.LocalPlayer
    local character=player.Character
    if not character then return plans end
    local origin=character:GetPivot().Position
    if v.questItems or Policy.collect(v) then
        local context=Fusion.peek(Context)
        for _,model in ipairs(workspace:QueryDescendants("Model[$" .. QuestItems.ID_ATTRIBUTE .. "]")) do
            local id=model:GetAttribute(QuestItems.ID_ATTRIBUTE)
            local reach=v.questItems and 1000 or 100
            if (model:GetPivot().Position-origin).Magnitude<reach then
                for _,quest in ipairs(QuestLogic.questsFinding(id)) do
                    if QuestLogic.getQuestState(quest,context)=="in_progress" and not QuestLogic.spotFound(quest,id,context) then
                        table.insert(plans,{activity="Quest Items",flag=v.questItems and "questItems" or "questTasks",label="Collect quest item",position=model:GetPivot().Position,run=function(current)
                            local latest=current()
                            if not latest or not (latest.questItems or Policy.collect(latest)) then return false,"Cancelled" end
                            return Network.FindQuestItem:InvokeServer(quest)
                        end})
                        break
                    end
                end
            end
        end
    end
    if v.chests or v.raidChests then
        local items=Fusion.peek(Data.Items) or {}
        for _,model in ipairs(workspace:QueryDescendants("Model.Chest, BasePart.Chest")) do
            local id=model:GetAttribute("ChestId")
            local key=model:GetAttribute(Chest.KEY_ATTRIBUTE)
            local free=Chest.mayClaim(model:GetAttribute(Chest.FREE_ATTRIBUTE),player.UserId) and model:GetAttribute(Chest.FREE_ATTRIBUTE)~=nil
            if id and Chest.mayClaim(model:GetAttribute(Chest.ATTRIBUTE),player.UserId) and (not key or free or v.useKeys and (items[key] or 0)>0) and (model:GetPivot().Position-origin).Magnitude<1000 then
                table.insert(plans,{activity="Chests",flag=v.chests and "chests" or "raidChests",key="chest/"..tostring(id),label="Open chest",position=model:GetPivot().Position,run=function()
                    Network.OpenChest:FireServer(id)
                    task.wait(2)
                    return not model:IsDescendantOf(workspace),"Waiting for chest confirmation"
                end})
            end
        end
    end
    return plans
end
return Loot

end
bundled.LiveRuns = function()
local R=game:GetService("ReplicatedStorage")
local Players=game:GetService("Players")
local Http=game:GetService("HttpService")
local F=require(R.Packages.Fusion)
local Data=require(R.Client.services.ClientDataService).Fusion
local Context=require(R.Client.services.ClientQuestContext)
local Globals=require(R.Client.services.ClientUIService.UIGlobals)
local Lobby=require(R.Client.services.ClientLobbyService)
local Results=require(R.Client.services.ClientMatchResultsService)
local Offers=require(R.Client.services.ClientRaidOfferService)
local Transition=require(R.Client.services.ClientTeleportTransitionService)
local Missions=require(R.Config.Missions)
local Party=require(R.Shared.PartyRules)
local Bosses=require(R.Config.Bosses)
local WorldBoss=bundled.WorldBoss()
local Warp=require(R.Client.services.ClientHubWarpService)
local HubWarp=require(R.Shared.HubWarp)
local warpTimeout=require(R.Config.HubWarp).TIMEOUT
local Overworld=require(R.Config.OverworldMode)
local Repairs=require(R.Config.Repairs)
local Level=require(R.Config.LevelConfig)
local Raid=require(R.Config.RaidRun)
local Network=require(R.Network)
local Localize=require(R.Packages.Localize)
local Runs={}
function Runs.new(state,settings,emit)
    local self={snapshot=nil,vote=nil,scene=false,connections={},seen={},message="Ready"}
    local function connect(signal,callback) table.insert(self.connections,signal:Connect(callback)) end
    connect(Network.MatchResults_Snapshot.OnClientEvent,function(value)
        self.snapshot=value
        if value and value.status~="ongoing" and not self.seen[value.runId] then
            self.seen[value.runId]=true
            self.finishedAt=os.clock()
            emit("run",value)
        end
    end)
    connect(Network.MatchResults_VoteState.OnClientEvent,function(value) self.vote=value end)
    connect(Network.StageScene_Talk.OnClientEvent,function() self.scene=true end)
    connect(Network.Gamemode_RunReset.OnClientEvent,function() self.snapshot=nil; self.vote=nil; self.scene=false; self.finishedAt=nil; self.bossVoteAt=nil end)
    function self:destroy() for _,connection in ipairs(self.connections) do connection:Disconnect() end end
    local function ready(level)
        local champions=F.peek(Data.Champions) or {}
        local equipped=F.peek(Data.EquippedChampions) or {}
        if #equipped==0 then return false end
        for _,uid in ipairs(equipped) do
            if not champions[uid] or Level.resolve(champions[uid]).level<level then return false end
        end
        return true
    end
    local function challenge(id,repeatBoss)
        local function valid()
            local v=settings.values
            return not state.destroyed and v.boss and v.bossRepeat==repeatBoss
                and (not repeatBoss or v.bossChoice==id) and not F.peek(Lobby.CurrentLobby)
                and F.peek(Globals.GamemodeId)=="overworld" and not F.peek(Transition.Active)
        end
        if not valid() then return false,"Boss selection changed" end
        local function atGate()
            local player=Players.LocalPlayer
            if player:GetAttribute(Overworld.CurrentWorldAttribute)~=id or F.peek(Warp.Busy) then return false end
            local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            if not root then return false end
            for _,gate in ipairs(game:GetService("CollectionService"):GetTagged("BossGate")) do
                if gate:GetAttribute("WorldId")~=id or not gate:IsDescendantOf(workspace) then continue end
                local anchor=gate:FindFirstChild("PromptAnchor",true)
                if not anchor or not anchor:IsA("BasePart") then continue end
                local distance=(anchor.Position-root.Position).Magnitude
                for _,prompt in ipairs(anchor:GetChildren()) do
                    if prompt:IsA("ProximityPrompt") and prompt.Enabled and distance<=prompt.MaxActivationDistance then
                        return true
                    end
                end
            end
            return false
        end
        if not atGate() then
            if not F.peek(Warp.Busy) and not Warp.Warp(HubWarp.bossGate(id)) then
                return false,"Waiting for boss gate travel"
            end
            local deadline=os.clock()+warpTimeout+2
            repeat task.wait(0.1) until atGate() or state.destroyed or not settings.values.boss or os.clock()>=deadline
        end
        if not valid() or not atGate() then return false,"Waiting for boss gate arrival" end
        return Network.ChallengeBoss:InvokeServer(id)
    end
    function self:plan()
        local v=settings.values
        local mode=F.peek(Globals.GamemodeId)
        local context=F.peek(Context)
        if mode=="defense" and v.defense then return nil end
        if mode~="overworld" then
            if v.skipScenes and F.peek(Globals.SceneHold) then
                return {activity="Missions",flag="skipScenes",label="Continue story scene",run=function() Network.StageScene_Continue:FireServer(); return true end}
            end
            if v.leaveJoined and self.snapshot and #self.snapshot.participantUserIds>1 and F.peek(Results.CanLeaveMatch) then
                return {activity="Missions",flag="leaveJoined",label="Leave joined run",run=function()
                    return Transition.Depart({kind="leave",send=function(ticket) Network.MatchResults_LeaveRun:FireServer(ticket) end})
                end}
            end
            local outcome=self.snapshot and self.snapshot.status or F.peek(Results.Outcome)
            if (outcome=="victory" or outcome=="defeat") and not self.finishedAt then self.finishedAt=os.clock() end
            local activity=self.snapshot and self.snapshot.activityId or F.peek(Globals.ActivityId)
            local bossWorld=mode=="stage" and activity and Bosses.worldOf(activity)
            local bossChoice=WorldBoss.vote(v,mode,bossWorld,self.snapshot and self.snapshot.noRetry)
            if bossChoice and (outcome=="victory" or outcome=="defeat") then
                if not F.peek(Results.HasMatchResults) or os.clock()-self.finishedAt<2 then return end
                if self.bossVoteAt then
                    if os.clock()-self.bossVoteAt<15 then return end
                    bossChoice="lobby"
                end
                return {activity="World Boss",flag="boss",label=bossChoice=="retry" and "Repeat world boss" or "Return to boss gate",
                    run=function()
                        if not WorldBoss.vote(settings.values,mode,bossWorld) or not F.peek(Results.HasMatchResults) then
                            return false,"Boss results changed"
                        end
                        Results.SetVote(bossChoice)
                        self.bossVoteAt=os.clock()
                        return true
                    end}
            end
            if v.vote and (outcome=="victory" or outcome=="defeat") and os.clock()-(self.finishedAt or os.clock())>=v.voteDelay then
                local action=mode=="raid" and v.afterRaid or v.afterMission
                local choice=({world="lobby",retry="retry",next="next"})[action]
                local key="vote/" .. (self.snapshot and self.snapshot.runId or "loaded/"..mode)
                if choice and not self.seen[key] then
                    return {activity=mode=="raid" and "Raid" or "Missions",flag="vote",label="Vote after run",key=key,run=function() Results.SetVote(choice); self.seen[key]=true; return true end}
                end
            end
            local raw=F.peek(Globals.RaidIntermission)
            if mode=="raid" and v.vote and raw and raw~="" then
                local ok,intermission=pcall(Http.JSONDecode,Http,raw)
                if ok and intermission then
                    local key="cards/"..tostring(intermission.startedAt)
                    if not self.seen[key] then
                        local selected,rank=nil,math.huge
                        for _,id in ipairs(intermission.cards) do
                            local position=table.find(v.cards,id) or #v.cards+1
                            if position<rank then selected,rank=id,position end
                        end
                        if selected then return {activity="Raid",flag="vote",label="Vote raid card",key=key,run=function()
                            Network.Raid_VoteCard:FireServer(selected)
                            Network.Raid_ReadyNextStage:FireServer()
                            self.seen[key]=true
                            return true
                        end} end
                    end
                end
            end
            return nil
        end
        local lobby=F.peek(Lobby.CurrentLobby)
        if v.defense then
            if lobby then
                if lobby.gamemodeId~="defense" then self.message="Waiting for existing lobby"; return end
                local readyState=F.peek(Lobby.ReadyStatus)
                if lobby.state~="selecting" or F.peek(Lobby.IsReady) or not readyState
                    or readyState.why_not and readyState.why_not~="" then return end
                return {activity="Defense",flag="defense",label="Ready for Defense",successDelay=5,run=function()
                    if F.peek(Lobby.CurrentLobby)~=lobby or F.peek(Lobby.IsReady) then return false,"Lobby changed" end
                    Lobby.ToggleReady()
                    return true
                end}
            end
            if not Party.chooseDefense(F.peek(Data.ClearedBosses)) then self.message="Defense locked"; return end
            return {activity="Defense",flag="defense",label="Start solo Defense",successDelay=10,run=function()
                if F.peek(Lobby.CurrentLobby) then return false,"Lobby changed" end
                Network.Lobby_SetChosenDefense:FireServer(nil)
                return true
            end}
        end
        if lobby and (v.missions or v.raids) then
            if v.leaveJoined and #lobby.memberUserIds>1 then
                return {activity="Missions",flag="leaveJoined",label="Leave joined lobby",run=function() Lobby.Leave(); return true end}
            end
            if lobby.gamemodeId == "raid" and not v.raids or lobby.gamemodeId ~= "raid" and not v.missions then return nil end
            if lobby.state=="selecting" and not self.readyFor then
                local readyStatus=F.peek(Lobby.ReadyStatus)
                if not readyStatus then self.message="Waiting for lobby readiness"; return nil end
                if readyStatus.why_not and readyStatus.why_not ~= "" then self.message=tostring(readyStatus.why_not); return nil end
                return {activity=lobby.gamemodeId=="raid" and "Raid" or "Missions",flag=lobby.gamemodeId=="raid" and "raids" or "missions",label="Ready for run",run=function()
                    local current = F.peek(Lobby.CurrentLobby)
                    local check = F.peek(Lobby.ReadyStatus)
                    if current ~= lobby or current.state ~= "selecting" or not check or check.why_not and check.why_not ~= "" then
                        return false, "Lobby readiness changed"
                    end
                    Lobby.ToggleReady()
                    self.readyFor=true
                    return true
                end}
            end
            return nil
        end
        self.readyFor=nil
        for _,activity in ipairs(v.priority) do
            if activity=="Missions" and v.missions then
                for _,mission in ipairs(Missions.getAll()) do
                    local standing=Party.missionStanding(mission.id,{clearedBosses=F.peek(Data.ClearedBosses),quests=context})
                    if standing=="own" and (not v.missionReady or ready(mission.level)) then
                        return {activity="Missions",flag="missions",label="Enter "..mission.title,run=function() Lobby.OpenMission(mission.id); return true end}
                    end
                end
                self.message="No eligible mission, or team levels below mission level"
            elseif activity=="Raid" and v.raids then
                local plan,reason=Party.chooseChallenge(v.raidChoice,v.raidTier,context,F.peek(Offers.Standing),F.peek(Offers.OfferedPairs))
                if plan then return {activity="Raid",flag="raids",label="Select raid",run=function() Lobby.SetChosenChallenge(v.raidChoice,v.raidTier); return true end} end
                self.message=type(reason)=="table" and Localize.PlayerText.show(reason) or reason
            elseif activity=="World Boss" and v.boss then
                if lobby then self.message="Waiting for existing lobby"; return end
                local id,reason=WorldBoss.select(v,Players.LocalPlayer:GetAttribute(Overworld.CurrentWorldAttribute),
                    Bosses.getAll(),F.peek(Data.ClearedBosses) or {},F.peek(Data.Repaired) or {},Repairs,ready)
                if id then
                    local repeatBoss=v.bossRepeat
                    return {activity="World Boss",flag="boss",label="Challenge "..Bosses.getName(id),
                        run=function() return challenge(id,repeatBoss) end}
                end
                self.message=reason
            end
        end
        return nil
    end
    return self
end
return Runs

end
bundled.LiveWebhook = function()
local Http=game:GetService("HttpService")
local R = game:GetService("ReplicatedStorage")
local Items = require(R.Shared.ItemDefs)
local Characters = require(R.Shared.CharacterDefs)
local Rarities = require(R.Config.RarityConfig)
local Raid = require(R.Config.RaidRun)
local Format = bundled.WebhookFormat()
local Webhook={}
function Webhook.normalizeAddress(value)
    if type(value) ~= "string" then return nil end
    local text = value:match("^%s*(.-)%s*$")
    text = text:match("^<([^<>]+)>$") or text
    local host, path = text:match("^https://([^/]+)(/.*)$")
    if host ~= "discord.com" and host ~= "discordapp.com" and host ~= "canary.discord.com" and host ~= "ptb.discord.com" then return nil end
    local endpoint, suffix = path:match("^(/api/webhooks/%d+/[%w_-]+)(.*)$")
    if not endpoint then endpoint, suffix = path:match("^(/api/v%d+/webhooks/%d+/[%w_-]+)(.*)$") end
    if not endpoint then return nil end
    if suffix:sub(1, 1) == "/" then suffix = suffix:sub(2) end
    local threadId
    if suffix ~= "" then
        local query = suffix:match("^%?(.+)$")
        if not query then return nil end
        for parameter in query:gmatch("[^&]+") do
            local key, argument = parameter:match("^(%w[%w_]*)=(%w+)$")
            if key == "thread_id" and argument:match("^%d+$") and not threadId then threadId = argument
            elseif key ~= "wait" or (argument ~= "true" and argument ~= "false") then return nil end
        end
    end
    return "https://discord.com" .. endpoint .. "?wait=true" .. (threadId and "&thread_id=" .. threadId or "")
end

function Webhook.new(state,settings)
    local self={queue={},seen={},busy=false,nextAt=0,message="Webhook off"}
    local environment = getgenv and getgenv() or {}
    local send=request or http_request or (http and http.request) or (syn and syn.request) or environment.request or environment.http_request
    local info = {
        item = function(id)
            local item = Items.tryGet(id)
            return item and item.displayName
        end,
        activity = function(result)
            if type(result.activityId) ~= "string" then return nil end
            if result.gamemodeId == "raid" then
                local base, tier = Raid.parseActivityId(result.activityId)
                if base then return Raid.getBase(base).displayName .. " · Tier " .. tostring(tier) end
            end
            return (result.activityId:gsub("_", " "):gsub("%f[%a]%l", string.upper)):sub(1, 160)
        end,
        champion = function(champion)
            if type(champion) ~= "table" or not champion.id then return nil end
            local definition = Characters.get(champion.id)
            if definition and table.find(settings.values.summonRarities, definition.rarity) then
                return definition.displayName, Rarities.getDisplayName(definition.rarity)
            end
            return nil
        end,
    }
    function self:setAddress(value)
        local address = Webhook.normalizeAddress(value)
        if self.address == address then return end
        self.address = address
        table.clear(self.queue)
        self.message = address and "Webhook ready" or "Enter a valid Discord webhook URL"
    end
    local recent,cursor={},1
    function self:enqueue(kind,data,key,manual)
        local v=settings.values
        if not manual and (not v.webhook or kind=="run" and not v.runResults or kind=="summon" and not v.rareSummons or kind=="stats" and not v.statsWebhook) then return end
        if self.seen[key] or #self.queue>=30 then return end
        if not self.address then self.message="Enter a valid Discord webhook URL"; return end
        if type(send)~="function" then self.message="Executor HTTP requests unavailable"; return end
        local ok, embed = pcall(Format.embed, kind, data, info)
        if not ok then self.message = "Could not format webhook report"; return end
        if not embed then return end
        -- Event IDs increase throughout the session. Keep only recent duplicates.
        if recent[cursor] then self.seen[recent[cursor]]=nil end
        recent[cursor]=key
        cursor=cursor%128+1
        self.seen[key]=true
        table.insert(self.queue,{kind=kind,embed=embed,attempts=0,manual=manual})
        self.message="Webhook queued"
    end
    function self:tick(now)
        if state.destroyed or self.busy or now<self.nextAt or #self.queue==0 then return end
        local event=table.remove(self.queue,1)
        if not event.manual and not settings.values.webhook then return end
        if not event.manual and event.kind=="stats" and not settings.values.statsWebhook then return end
        local v=settings.values
        local mentions={parse={},users={}}
        local prefix=""
        if v.everyone then table.insert(mentions.parse,"everyone"); prefix="@everyone " end
        if v.discordUser~="" and v.discordUser:match("^%d+$") then table.insert(mentions.users,v.discordUser); prefix..="<@"..v.discordUser.."> " end
        local payload = {embeds = {event.embed}, allowed_mentions = mentions}
        if prefix ~= "" then payload.content = prefix end
        local destination=self.address
        self.busy=true
        task.spawn(function()
            if state.destroyed then return end
            local ok,response=pcall(function()
                return send({Url=destination,Method="POST",Headers={["Content-Type"]="application/json"},Body=Http:JSONEncode(payload)})
            end)
            if state.destroyed then return end
            self.busy=false
            if self.address ~= destination then return end
            local status = ok and type(response) == "table" and tonumber(response.StatusCode)
            if status and status>=200 and status<300 then self.message="Webhook delivered"; self.nextAt=os.clock()+1; return end
            event.attempts+=1
            if status == 429 and event.attempts < 3 then
                local delay=2^event.attempts
                local decoded,body=pcall(Http.JSONDecode,Http,response.Body or "")
                if decoded and type(body) == "table" and type(body.retry_after)=="number" then delay=math.clamp(body.retry_after,1,300) end
                self.nextAt=os.clock()+delay
                table.insert(self.queue,1,event)
                self.message="Webhook retry queued"
            elseif not status or status >= 500 then
                self.message = "Webhook delivery unconfirmed"
            else
                self.message = "Webhook failed · " .. status
            end
        end)
    end
    return self
end
return Webhook

end
bundled.LiveController = function()
local Players=game:GetService("Players")
local R=game:GetService("ReplicatedStorage")
local F=require(R.Packages.Fusion)
local C=require(R.Shared.Components)
local world=require(R.Shared.ecs.world)
local Packs=require(R.Shared.combat.Packs)
local Network=require(R.Network)
local Controller={}
local function ownedPack()
    for id, player in world:query(C.Player) do
        if player == Players.LocalPlayer then return Packs.ownedPack(id) end
    end
end

function Controller.new(state,settings,Progression,Loot,Runs,emit)
    local self={busy=false,message="Ready",nextAt=0,completed={},failures={},connections={}}
    self.runs=Runs.new(state,settings,emit)
    function self:destroy() self.runs:destroy() end
    function self:collectDrops() Loot.magnet(settings.values) end
    function self:teamHealth()
        local pack=ownedPack()
        if not pack then return nil end
        local health,maximum=0,0
        for _,member in ipairs(Packs.members(pack)) do
            local hp, max = world:get(member,C.CurrentHealth), world:get(member,C.MaxHealth)
            if hp and max and max > 0 then
                health+=hp
                maximum+=max
            end
        end
        return maximum>0 and health/maximum*100 or nil
    end
    function self:teamNear(position)
        local pack = ownedPack()
        if not pack then return false end
        local alive = 0
        for _, member in ipairs(Packs.members(pack)) do
            if (world:get(member, C.CurrentHealth) or 1) > 0 then
                local memberPosition = world:get(member, C.Position)
                if typeof(memberPosition) ~= "Vector3" or (memberPosition - position).Magnitude > 24 then return false end
                alive += 1
            end
        end
        return alive > 0
    end
    function self:reset()
        table.clear(self.failures)
        self.nextAt=0
    end
    function self:tick(now,maximumRank)
        if state.destroyed or self.busy or now<self.nextAt then return end
        local values=settings.values
        local plans=Loot.plans(values)
        local run=self.runs:plan()
        if run then table.insert(plans,run) end
        local progression,reason=Progression.plan(values)
        if progression then progression.activity="Champions"; table.insert(plans,progression) end
        table.sort(plans,function(a,b)
            return (table.find(values.priority,a.activity) or 99)<(table.find(values.priority,b.activity) or 99)
        end)
        local selected
        for _,plan in ipairs(plans) do
            local record=self.failures[plan.key or plan.label]
            local rank=table.find(values.priority,plan.activity) or 99
            local allowed=plan.activity=="Defense" or plan.activity=="Champions" or rank<=(maximumRank or math.huge)
            if allowed and not (plan.key and self.completed[plan.key]) and not (record and ((record.attempts>=3 and plan.flag~="boss") or now<record.retryAt)) then selected=plan; break end
        end
        if not selected then
            self.message=self.runs.message or reason or "No eligible actions"
            if values.reroll and reason then self.traitMessage = reason end
            self.nextAt=now+1
            return
        end
        self.busy=true
        self.message=selected.label
        if selected.flag == "reroll" then self.traitMessage = selected.label end
        self.startedAt=now
        task.spawn(function()
            local ok,success,message,needsReview=pcall(function()
                if state.destroyed or not settings.values[selected.flag] then return false,"Cancelled" end
                if selected.position then
                    local character=Players.LocalPlayer.Character
                    if not character then return false,"Waiting for character" end
                    Network.RetreatUnits:FireServer()
                    local destination=selected.position+Vector3.new(0,3,5)
                    character:PivotTo(CFrame.lookAt(destination,selected.position))
                    task.wait(0.3)
                end
                if state.destroyed or not settings.values[selected.flag] then return false,"Cancelled" end
                return selected.run(function()
                    if not state.destroyed then return settings.values end
                end, function(message)
                    self.traitMessage = message
                end, function()
                    state.setOption("questFeed", false)
                end)
            end)
            if state.destroyed then return end
            self.busy=false
            if selected.flag == "reroll" and (not ok or needsReview) then
                state.setOption("reroll", false)
                self.traitMessage = ok and message or "Roll response unconfirmed, check the trait before retrying"
            elseif selected.flag == "reroll" then
                if success and (message == "Desired trait reached" or message == "Out of trait tokens") then
                    state.setOption("reroll", false)
                end
                self.traitMessage = success and message or "Server rejected the roll"
            end
            self.nextAt=os.clock()+(ok and success and (selected.successDelay or 2) or 5)
            if ok and success then
                self.failures[selected.key or selected.label]=nil
                if selected.key then self.completed[selected.key]=true end
                self.message=selected.label.." · completed"
            else
                local key=selected.key or selected.label
                local record=self.failures[key] or {attempts=0}
                record.attempts+=1
                record.retryAt=self.nextAt+(selected.flag=="boss" and math.min(25,record.attempts*2) or 0)
                self.failures[key]=record
                self.message=selected.label.." · "..tostring(ok and message or success)
            end
        end)
    end
    return self
end
return Controller

end
bundled.LiveGuard = function()
local R=game:GetService("ReplicatedStorage")
local world=require(R.Shared.ecs.world)
local C=require(R.Shared.Components)
local Packs=require(R.Shared.combat.Packs)
local Focus=require(R.Client.HostileFocus)
local Guard={}
function Guard.new()
    local previous={}
    local breaks={}
    local nextSample=0
    local self={}
    function self:update(now)
        if now<nextSample then return end
        nextSample=now+0.1
        local engaged=Focus.resolve()
        local active={}
        for pack in pairs(engaged and engaged.packSet or {}) do
            for _,member in ipairs(Packs.activeMembers(pack)) do
                active[member]=true
                local current=world:get(member,C.CurrentGuard)
                if world:has(member,C.GuardBroken) or type(current)=="number" and current<=0 and previous[member] and previous[member]>0 then
                    breaks[pack]=now+1
                end
                previous[member]=current
            end
        end
        for member in pairs(previous) do if not active[member] then previous[member]=nil end end
        for pack,untilTime in pairs(breaks) do if untilTime<now then breaks[pack]=nil end end
    end
    function self:canUse(pack,now)
        if breaks[pack] and breaks[pack]>=now then return true end
        local guarded=false
        for _,member in ipairs(Packs.activeMembers(pack)) do
            local maximum=world:get(member,C.MaxGuard) or 0
            local current=world:get(member,C.CurrentGuard)
            if maximum>0 or type(current)=="number" and current>0 then guarded=true end
            if world:has(member,C.GuardBroken) or maximum>0 and type(current)=="number" and current<=0 then return true end
        end
        return not guarded
    end
    return self
end
return Guard

end
bundled.LiveTargeting = function()
local Targeting = {}

function Targeting.giftWorld(standing, travel, cleared, current)
    local available = standing and standing.unclaimed
    if type(available) ~= "table" then return nil end
    if available[current] then return current end
    if not cleared then return nil end
    for _, area in ipairs(travel.getTravelAreaIds()) do
        if available[area] and travel.isWorldReleased(area) and travel.isWorldUnlocked(cleared,area) then
            return area
        end
    end
end

function Targeting.destination(selected, locations, current)
    local first
    for _, id in ipairs(selected) do
        for _, area in ipairs(locations[id] or {}) do
            if area == current then return current end
            first = first or area
        end
    end
    return first
end

function Targeting.shouldRetreat(active, hp, low, high)
    if not hp then return false end
    if active then return hp < math.max(low + 1, high) end
    return hp <= low
end

Targeting.modes = {
    { id = "nearest", label = "Nearest" },
    { id = "highest_hp", label = "Highest HP" },
    { id = "lowest_hp", label = "Lowest HP" },
    { id = "highest_level", label = "Highest Level" },
    { id = "lowest_level", label = "Lowest Level" },
}

Targeting.categories = {
    { id = "regular", label = "Regular Only" },
    { id = "special", label = "Bosses / Objectives Only" },
    { id = "all", label = "All Enemies" },
}

function Targeting.isSpecial(definition, championRank, overworldBoss)
    return overworldBoss or definition.object == true or definition.class == "Boss"
        or type(definition.enemyRank) == "number" and definition.enemyRank >= championRank
end

local metrics = {
    highest_hp = { field = "health", descending = true },
    lowest_hp = { field = "health", descending = false },
    highest_level = { field = "level", descending = true },
    lowest_level = { field = "level", descending = false },
}

function Targeting.groupEnemies(items)
    local groups = {}
    for _, item in ipairs(items) do
        local group = groups[item.label]
        if not group then
            group = { id = item.id, label = item.label, aliases = {} }
            groups[item.label] = group
        end
        if not table.find(group.aliases, item.id) then table.insert(group.aliases, item.id) end
    end
    local result = {}
    for _, group in pairs(groups) do
        table.sort(group.aliases)
        group.id = group.aliases[1]
        table.insert(result, group)
    end
    table.sort(result, function(a, b) return a.label < b.label end)
    return result
end

function Targeting.instanceCombat(mode,settings,farming)
    if mode=="raid" then return farming or settings.raids end
    if mode=="stage" then return farming or settings.missions or settings.boss end
    if mode=="defense" then return farming or settings.defense==true end
    return mode=="tower" and farming or false
end

function Targeting.allowed(enemy, settings, ignoreSelection)
    if not ignoreSelection then
        local category = settings.enemyCategory or "regular"
        if category == "regular" and enemy.special then return false end
        if category == "special" and not enemy.special then return false end
    end
    local selected = ignoreSelection or #settings.targets == 0 or table.find(settings.targets, enemy.selectionId or enemy.character) ~= nil
    local withinLevel = settings.maxLevel == 0 or enemy.level ~= nil and enemy.level <= settings.maxLevel
    return selected and withinLevel
end

function Targeting.gift(enemy, settings, mode)
    return mode == "overworld" and settings.christmasGifts == true and enemy.gift == true
end

function Targeting.less(a, b, settings, mode)
    if Targeting.gift(a,settings,mode) ~= Targeting.gift(b,settings,mode) then
        return Targeting.gift(a,settings,mode)
    end
    if mode=="overworld" and settings.biggerGroupsFirst and a.remaining~=b.remaining then
        return a.remaining>b.remaining
    end
    if mode == "raid" or mode == "defense" or mode == "tower" then
        if (a.santa == true) ~= (b.santa == true) then return a.santa == true end
        if (a.ranged == true) ~= (b.ranged == true) then return a.ranged == true end
    end
    if settings.raidBossFirst and mode == "raid" and a.boss ~= b.boss then return a.boss end
    if a.questTarget ~= b.questTarget then return a.questTarget end
    local ap = table.find(settings.preferred, a.selectionId or a.character) or math.huge
    local bp = table.find(settings.preferred, b.selectionId or b.character) or math.huge
    if ap ~= bp then return ap < bp end
    if settings.shiny and a.shiny ~= b.shiny then return a.shiny end
    local metric = metrics[settings.targetingMode]
    if metric then
        local av, bv = a[metric.field], b[metric.field]
        if type(av) == "number" and type(bv) == "number" and av ~= bv then
            if metric.descending then return av > bv end
            return av < bv
        end
    end
    if a.distance ~= b.distance then return a.distance < b.distance end
    return a.id < b.id
end

-- Finish the current group even as its live count drops. Gifts still preempt it.
function Targeting.pick(best, candidate, target, settings, mode)
    if candidate.remaining<=0 then return best end
    if not best then return candidate end
    if mode=="defense" and settings.defense and candidate.toCrystal and best.toCrystal then
        local chest = candidate.character=="defense_gem_chest"
        if chest ~= (best.character=="defense_gem_chest") then return chest and best or candidate end
        -- Keep the engaged group unless another lane is meaningfully closer.
        local a=candidate.toCrystal-(candidate.id==target and 24 or 0)
        local b=best.toCrystal-(best.id==target and 24 or 0)
        if a~=b then return a<b and candidate or best end
    end
    if Targeting.gift(best,settings,mode)==Targeting.gift(candidate,settings,mode) then
        if best.id==target then return best end
        if candidate.id==target then return candidate end
    end
    if Targeting.less(candidate,best,settings,mode) then return candidate end
    return best
end

-- Spawn metadata is a travel hint only. Combat always requires a live pack.
function Targeting.nextSpawn(markers, config, origin, settings, aliases, visited, now)
    if settings.enemyCategory == "special" then return end
    local best, bestSize, bestDistance
    for _, marker in ipairs(markers) do
        local tier = marker.Name
        local variants = config.packs[tier]
        local variant = variants and variants[marker:GetAttribute("PackVariant")]
        local ids = variant and variant.characterIds
        local level = config.levels[tier]
        if not ids or #ids == 0 or (visited[marker] or 0) > now then continue end
        if settings.maxLevel > 0 and (not level or level > settings.maxLevel) then continue end
        local distance = (marker.Position - origin).Magnitude
        if distance < config.enemyDrawDistance * 0.75 then
            visited[marker] = now + 20
            continue
        end
        if #settings.targets > 0 then
            local matches = false
            for _, id in ipairs(ids) do
                if table.find(settings.targets, aliases[id] or id) then matches = true break end
            end
            if not matches then continue end
        end
        local size = settings.biggerGroupsFirst and #ids or 0
        if not best or size > bestSize or size == bestSize and distance < bestDistance then
            best, bestSize, bestDistance = marker, size, distance
        end
    end
    if best then visited[best] = now + 20 end
    return best
end

return Targeting

end
bundled.LiveStats = function()
local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local Fusion = require(game.ReplicatedStorage.Packages.Fusion)
local Data = require(game.ReplicatedStorage.Client.services.ClientDataService).Fusion
local Items = require(game.ReplicatedStorage.Shared.ItemDefs)
local Stats = {}
local cellWidth, height = 125, 36
local muted = Color3.fromRGB(171, 181, 200)
local rates = {gems=Color3.fromRGB(117,223,255),gold=Color3.fromRGB(255,205,106)}
local function fit(text, maximum)
    text.TextScaled=true
    local limit=Instance.new("UITextSizeConstraint")
    limit.MaxTextSize=maximum
    limit.MinTextSize=8
    limit.Parent=text
end

local function compact(value)
    local magnitude = math.abs(value)
    if magnitude >= 1e12 then return string.format("%.1ft", value / 1e12) end
    if magnitude >= 1e9 then return string.format("%.1fb", value / 1e9) end
    if magnitude >= 1000000 then return string.format("%.1fm", value / 1000000) end
    if magnitude >= 1000 then return string.format("%.1fk", value / 1000) end
    return tostring(math.round(value))
end

local function label(parent, text, position, size, alignment)
    local item = Instance.new("TextLabel")
    item.BackgroundTransparency = 1
    item.Font = Enum.Font.Gotham
    item.TextSize = 12
    item.TextColor3 = Color3.fromRGB(231, 234, 239)
    item.TextXAlignment = alignment or Enum.TextXAlignment.Left
    item.TextTruncate = Enum.TextTruncate.AtEnd
    item.Position, item.Size, item.Text = position, size, text
    item.Parent = parent
    return item
end

function Stats.new(state, settings, Model, webhook)
    local self = { model = nil, nextSample = 0, lastReport = os.clock(), reportSequence = 0 }
    local connections, rows = {}, {}
    local gui = Instance.new("ScreenGui")
    gui.Name = "AnimeSessionStats"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 80
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
    local panel = Instance.new("Frame")
    panel.Name = "Tracker"
    panel.Position = UDim2.fromOffset(18, 90)
    panel.Size = UDim2.fromOffset(316, height)
    panel.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
    panel.BorderSizePixel = 0
    panel.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, height/2)
    corner.Parent = panel
    local border = Instance.new("UIStroke")
    border.Color = Color3.fromRGB(76, 81, 91)
    border.Thickness = 1
    border.Parent = panel
    local timer = label(panel, "00:00", UDim2.new(1,-58,0,0), UDim2.fromOffset(46,height), Enum.TextXAlignment.Right)
    timer.TextColor3 = muted
    timer.Font = Enum.Font.GothamBold
    fit(timer,12)
    local scroll = Instance.new("ScrollingFrame")
    scroll.Position = UDim2.fromOffset(8,0)
    scroll.Size = UDim2.fromOffset(2*cellWidth,height)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 2
    scroll.ScrollBarImageColor3 = muted
    scroll.ScrollingDirection = Enum.ScrollingDirection.X
    scroll.CanvasSize = UDim2.new()
    scroll.Parent = panel
    local empty = label(panel, "Choose Tracked Materials", UDim2.fromOffset(14,0), UDim2.new(1,-94,0,height))
    empty.TextColor3 = muted
    empty.Visible = false
    -- One hit surface above the icons, labels and ScrollingFrame.
    local handle=Instance.new("Frame")
    handle.Name="DragSurface"
    handle.BackgroundTransparency=1
    handle.Size=UDim2.fromScale(1,1)
    handle.Active=true
    handle.ZIndex=10
    handle.Parent=panel
    local pointer, origin, initial, axis, startScroll
    local function release()
        pointer, origin, initial, axis = nil, nil, nil, nil
    end
    local function scrollTo(x)
        local limit=math.max(0,scroll.CanvasSize.X.Offset-scroll.Size.X.Offset)
        scroll.CanvasPosition=Vector2.new(math.clamp(x,0,limit),0)
    end
    local function clampPosition(x, y)
        local viewport = gui.AbsoluteSize
        return math.clamp(x, 0, math.max(0, viewport.X - panel.Size.X.Offset)), math.clamp(y, 0, math.max(0, viewport.Y - panel.Size.Y.Offset))
    end
    function self:setPosition(value)
        if type(value) ~= "table" or type(value.x) ~= "number" or type(value.y) ~= "number" or value.x ~= value.x or value.y ~= value.y then return end
        local x, y = clampPosition(value.x, value.y)
        panel.Position = UDim2.fromOffset(x, y)
    end
    function self:position() return { x = panel.Position.X.Offset, y = panel.Position.Y.Offset } end
    table.insert(connections,handle.InputBegan:Connect(function(input)
        local touch=input.UserInputType==Enum.UserInputType.Touch
        if pointer or not (touch or input.UserInputType==Enum.UserInputType.MouseButton1) then return end
        pointer,origin,initial=input,input.Position,panel.Position
        startScroll=scroll.CanvasPosition.X
        if not touch or not scroll.ScrollingEnabled or origin.X>=timer.AbsolutePosition.X then
            axis="move"
        end
    end))
    table.insert(connections,handle.InputChanged:Connect(function(input)
        if input.UserInputType==Enum.UserInputType.MouseWheel and scroll.ScrollingEnabled then
            scrollTo(scroll.CanvasPosition.X-input.Position.Z*cellWidth)
        end
    end))
    table.insert(connections,Input.InputChanged:Connect(function(input)
        if not pointer then return end
        if pointer.UserInputType==Enum.UserInputType.Touch then
            if input~=pointer then return end
        elseif input.UserInputType~=Enum.UserInputType.MouseMovement then return end
        local delta=input.Position-origin
        if not axis then
            if math.max(math.abs(delta.X),math.abs(delta.Y))<5 then return end
            axis=math.abs(delta.X)>math.abs(delta.Y) and "scroll" or "move"
        end
        if axis=="scroll" then scrollTo(startScroll-delta.X); return end
        local x,y=clampPosition(initial.X.Offset+delta.X,initial.Y.Offset+delta.Y)
        panel.Position=UDim2.fromOffset(x,y)
    end))
    table.insert(connections,Input.InputEnded:Connect(function(input)
        if input==pointer or (pointer and pointer.UserInputType==Enum.UserInputType.MouseButton1
            and input.UserInputType==Enum.UserInputType.MouseButton1) then release() end
    end))
    table.insert(connections,Input.WindowFocusReleased:Connect(release))
    local display={elapsedSeconds=0,resources={}}
    local selected={}
    function self:snapshot(now, forDisplay)
        if not self.model then return { elapsedSeconds = 0, resources = {} } end
        local result = self.model:snapshot(settings.values.statsResources, now, forDisplay and display or nil)
        for _, resource in ipairs(result.resources) do resource.name = Items.get(resource.id).displayName end
        return result
    end
    function self:reset()
        if self.model then self.model:reset(os.clock()) end
        self.lastReport = os.clock()
    end
    function self:send(manual)
        self.reportSequence += 1
        webhook:enqueue("stats", self:snapshot(os.clock()), "stats/" .. self.reportSequence, manual)
    end
    function self:tick(now)
        local visible=settings.values.showTracker and not settings.values.blackScreen
        if gui.Enabled~=visible then release(); gui.Enabled=visible end
        if now < self.nextSample then return end
        self.nextSample = now + 1
        local balances = Fusion.peek(Data.Items)
        if not balances then return end
        if not self.model then self.model = Model.new(balances, now) else self.model:sample(balances) end
        if gui.Enabled then
            local snapshot = self:snapshot(now,true)
            table.clear(selected)
            for index, resource in ipairs(snapshot.resources) do
                selected[resource.id] = true
                local row = rows[resource.id]
                if not row then
                    local frame = Instance.new("Frame")
                    frame.Name = resource.id
                    frame.BackgroundTransparency = 1
                    frame.Size = UDim2.fromOffset(cellWidth,height)
                    frame.Parent = scroll
                    local divider=Instance.new("Frame")
                    divider.Size=UDim2.fromOffset(1,16)
                    divider.Position=UDim2.fromOffset(0,10)
                    divider.BorderSizePixel=0
                    divider.BackgroundColor3=border.Color
                    divider.Parent=frame
                    local icon = Instance.new("ImageLabel")
                    icon.BackgroundTransparency = 1
                    icon.Position = UDim2.fromOffset(6,9)
                    icon.Size = UDim2.fromOffset(18,18)
                    icon.ScaleType = Enum.ScaleType.Fit
                    local itemIcon = Items.get(resource.id).icon
                    if type(itemIcon)=="string" and itemIcon~="" then
                        icon.Image=itemIcon
                    else
                        label(frame,resource.name:sub(1,2),icon.Position,icon.Size,Enum.TextXAlignment.Center)
                    end
                    icon.Parent=frame
                    row = {
                        frame=frame, divider=divider,
                        earned=label(frame,"",UDim2.fromOffset(27,0),UDim2.fromOffset(45,height)),
                        rate=label(frame,"",UDim2.fromOffset(74,0),UDim2.fromOffset(47,height),Enum.TextXAlignment.Right),
                    }
                    row.earned.Font=Enum.Font.GothamBold
                    row.rate.TextColor3=rates[resource.id] or muted
                    fit(row.earned,13)
                    fit(row.rate,12)
                    rows[resource.id] = row
                end
                if row.index~=index then
                    row.index=index
                    row.frame.Position=UDim2.fromOffset((index-1)*cellWidth,0)
                    row.divider.Visible=index>1
                end
                row.earned.Text = "+" .. compact(resource.earned)
                row.rate.Text = compact(resource.perHour) .. "/h"
            end
            for id, row in pairs(rows) do if not selected[id] then row.frame:Destroy(); rows[id] = nil end end
            local count = #snapshot.resources
            local viewport=workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
            local elapsed=math.floor(snapshot.elapsedSeconds)
            local clockWidth=elapsed>=3600 and 78 or 58
            if count~=self.layoutCount or viewport~=self.viewport or clockWidth~=self.clockWidth then
                self.viewport,self.layoutCount,self.clockWidth=viewport,count,clockWidth
                empty.Visible=count==0
                scroll.Visible=count>0
                local desired=count==1 and cellWidth or 2*cellWidth
                local width=math.min(desired+8+clockWidth,viewport and viewport.X or 336)
                local visibleWidth=math.max(1,width-8-clockWidth)
                panel.Size=UDim2.fromOffset(width,height)
                timer.Position=UDim2.new(1,-clockWidth,0,0)
                timer.Size=UDim2.fromOffset(clockWidth-12,height)
                scroll.Size=UDim2.fromOffset(visibleWidth,height)
                scroll.CanvasSize=UDim2.fromOffset(count*cellWidth,0)
                scroll.ScrollingEnabled=count*cellWidth>visibleWidth
                scroll.CanvasPosition=Vector2.zero
                self:setPosition(self:position())
            end
            timer.Text=elapsed>=3600 and string.format("%02d:%02d:%02d",elapsed//3600,elapsed//60%60,elapsed%60)
                or string.format("%02d:%02d",elapsed//60,elapsed%60)
        end
        if settings.values.statsWebhook and settings.values.webhook then
            if now - self.lastReport >= settings.values.statsInterval then self:send(false); self.lastReport = now end
        else self.lastReport = now end
    end
    function self:destroy()
        for _, connection in ipairs(connections) do connection:Disconnect() end
        gui:Destroy()
    end
    return self
end

return Stats

end
bundled.LiveStatsModel = function()
local Model = {}

function Model.new(balances, now)
    local self = { baseline = table.clone(balances), current = table.clone(balances), earned = {}, startedAt = now }

    function self:sample(values)
        for id in pairs(self.current) do
            if values[id]==nil then self.current[id]=nil end
        end
        for id, balance in pairs(values) do
            local increase = balance - (self.current[id] or 0)
            if increase > 0 then self.earned[id] = (self.earned[id] or 0) + increase end
            self.current[id]=balance
        end
    end

    function self:reset(now)
        self.baseline = table.clone(self.current)
        table.clear(self.earned)
        self.startedAt = now
    end

    function self:snapshot(ids, now, buffer)
        local elapsed = math.max(0, now - self.startedAt)
        -- Only display callers supply a buffer. Reports keep independent snapshots.
        local result = buffer or {resources={}}
        local rows = result.resources
        for index, id in ipairs(ids) do
            local balance = self.current[id] or 0
            local net = balance - (self.baseline[id] or 0)
            local earned = self.earned[id] or 0
            local row=rows[index] or {}
            row.id,row.balance,row.net,row.earned=id,balance,net,earned
            row.perHour=elapsed>0 and earned*3600/elapsed or 0
            rows[index]=row
        end
        for index=#rows,#ids+1,-1 do rows[index]=nil end
        result.elapsedSeconds=elapsed
        return result
    end

    return self
end

return Model

end
bundled.LiveLineup = function()
local Lineup={}
function Lineup.forQuest(champions,equipped,candidate,slots,rules)
    local team=table.clone(equipped)
    if #team>=slots then table.remove(team)end
    table.insert(team,candidate)
    if not rules.teamBlock(champions,team) then return team end
    local preferred={candidate}
    for _,uid in ipairs(equipped)do if uid~=candidate then table.insert(preferred,uid)end end
    team=rules.legalLineup(champions,preferred)
    while #team>slots do table.remove(team)end
    if table.find(team,candidate) and not rules.teamBlock(champions,team) then return team end
    return nil
end
return Lineup

end
bundled.LiveZones = function()
local Zones = {}
local radius = 25

function Zones.select(zones, cursor, enemies)
    local count = #zones
    for offset = 0, count - 1 do
        local index = (cursor - 1 + offset) % count + 1
        local center = zones[index]
        local candidates = {}
        for _, enemy in ipairs(enemies) do
            local dx = enemy.position.X - center.X
            local dz = enemy.position.Z - center.Z
            if dx * dx + dz * dz <= radius * radius then
                table.insert(candidates, enemy)
            end
        end
        if #candidates > 0 then return index, candidates end
    end
    return nil, {}
end

function Zones.new()
    local folders = {}
    local visible, activeMarker
    local inactiveColor = Color3.fromRGB(91, 155, 242)
    local activeColor = Color3.fromRGB(75, 222, 121)
    local self = {worlds = {}}

    function self:highlight(marker)
        if marker == activeMarker then return end
        if activeMarker then activeMarker.Color = inactiveColor end
        activeMarker = marker
        if marker then marker.Color = activeColor end
    end

    function self:show(worldId)
        local folder = folders[worldId]
        if visible == folder then return end
        self:highlight(nil)
        if visible then visible.Parent = nil end
        visible = folder
        if folder then folder.Parent = workspace end
    end

    local function addCenter(worldId,center)
        local queue = self.worlds[worldId]
        if not queue then
            local folder = Instance.new("Folder")
            folder.Name = "NightfallFarmZones"
            folders[worldId] = folder
            queue = {centers = {}, markers = {}, cursor = 1}
            self.worlds[worldId] = queue
        end
        local number = #queue.centers + 1
        local marker = Instance.new("Part")
        marker.Name = "Zone " .. number
        marker.Shape = Enum.PartType.Cylinder
        marker.Size = Vector3.new(0.14, radius * 2, radius * 2)
        marker.CFrame = CFrame.new(center + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.pi / 2)
        marker.Anchored = true
        marker.CanCollide = false
        marker.CanTouch = false
        marker.CanQuery = false
        marker.CastShadow = false
        marker.Material = Enum.Material.Neon
        marker.Color = inactiveColor
        marker.Transparency = 0.72

        local badge = Instance.new("BillboardGui")
        badge.Size = UDim2.fromOffset(92, 27)
        badge.StudsOffsetWorldSpace = Vector3.new(0, 2, 0)
        badge.MaxDistance = 180
        badge.AlwaysOnTop = true
        local label = Instance.new("TextLabel")
        label.Size = UDim2.fromScale(1, 1)
        label.BackgroundTransparency = 1
        label.Text = "ZONE " .. number
        label.TextColor3 = Color3.new(1, 1, 1)
        label.TextStrokeTransparency = 0.2
        label.TextSize = 16
        label.Font = Enum.Font.GothamBold
        label.Parent = badge
        badge.Parent = marker
        marker.Parent = folders[worldId]
        queue.centers[number] = center
        queue.markers[number] = marker
        return number
    end

    function self:add(worldId,character,root)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {character, folders[worldId]}
        params.RespectCanCollide = true
        local floor = workspace:Raycast(root.Position, Vector3.new(0, -30, 0), params)
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        local height = root.Size.Y / 2 + (humanoid and humanoid.HipHeight or 2)
        local center = Vector3.new(root.Position.X, floor and floor.Position.Y or root.Position.Y - height, root.Position.Z)
        local number=addCenter(worldId,center)
        self:show(worldId)
        return number
    end

    function self:snapshot()
        local saved={}
        for id,q in pairs(self.worlds) do
            local centers={}
            for i,c in ipairs(q.centers) do centers[i]={c.X,c.Y,c.Z} end
            saved[id]={centers=centers,cursor=q.cursor}
        end
        return saved
    end

    function self:restore(saved)
        self:clear()
        for id,q in pairs(saved) do
            for _,xyz in ipairs(q.centers) do addCenter(id,Vector3.new(table.unpack(xyz))) end
            if self.worlds[id] then self.worlds[id].cursor=q.cursor end
        end
    end

    function self:reset()
        self:highlight(nil)
        for _, queue in pairs(self.worlds) do queue.cursor = 1 end
    end

    function self:clear()
        self:highlight(nil)
        for _, folder in pairs(folders) do folder:Destroy() end
        table.clear(folders)
        table.clear(self.worlds)
        visible = nil
    end

    return self
end

return Zones

end
bundled.Performance = function()
local Performance={}

function Performance.new(config,services,api,saved)
    local self={stopped=false,changes=setmetatable({},{__mode="k"}),connections={}}
    -- Touch devices process smaller batches of the same visual changes.
    local touch=api.touch==true
    local canSetFPS = config.FPSCap > 0
    local clock=api.clock or os.clock
    local batchSize=touch and 48 or 160
    local capacity=touch and 256 or 512
    local pending,pendingSet={},{}
    local head,tail,count=1,1,0
    local roots=config.BoostFPS and {services.world,services.lighting} or {}
    local rootIndex,stack=1,{}
    local effects={ParticleEmitter=true,Trail=true,Beam=true,Smoke=true,Fire=true,Sparkles=true}
    local function relevant(object)
        return effects[object.ClassName] or object:IsA("PostEffect") or object:IsA("Light")
            or object:IsA("BasePart") or object:IsA("Decal") or object:IsA("Texture")
            or object:IsA("Explosion") or object:IsA("Atmosphere")
    end
    local overflow=false
    local function enqueue(object)
        if self.stopped or pendingSet[object] or not relevant(object) then return end
        if count>=capacity then overflow=true;return end
        pending[tail]=object
        pendingSet[object]=true
        tail=tail%capacity+1
        count+=1
    end
    local function pop()
        if count==0 then return nil end
        local object=pending[head]
        pending[head]=nil
        pendingSet[object]=nil
        head=head%capacity+1
        count-=1
        return object
    end
    local function children(object)
        local ok,list=pcall(object.GetChildren,object)
        if ok and #list>0 then table.insert(stack,{items=list,index=1,count=#list}) end
    end
    local function nextExisting()
        while true do
            local cursor=stack[#stack]
            if not cursor then
                local root=roots[rootIndex]
                if not root then return nil end
                roots[rootIndex]=false
                rootIndex+=1
                children(root)
            elseif cursor.index>cursor.count then
                table.remove(stack)
            else
                local object=cursor.items[cursor.index]
                cursor.items[cursor.index]=nil
                cursor.index+=1
                if object.Parent then children(object) end
                return object
            end
        end
    end
    local function change(object,property,value)
        local ok,original=pcall(function()return object[property]end)
        if not ok or original==nil or value==nil or original==value then return end
        local properties=self.changes[object]
        if properties and properties[property] then return end
        if pcall(function()object[property]=value end) then
            properties=properties or {};self.changes[object]=properties
            properties[property]={original=original,applied=value}
        end
    end
    function self:apply(object)
        if self.stopped or not config.BoostFPS or not object.Parent then return end
        if not relevant(object) then return end
        if services.players then
            local parent=object.Parent
            while parent and parent~=services.world and parent~=services.lighting do
                if parent:IsA("Model") and services.players:GetPlayerFromCharacter(parent) then return end
                if parent:HasTag("Chest") then return end
                parent=parent.Parent
            end
            if object:HasTag("Chest") then return end
        end
        if object:IsA("BasePart") then
            change(object,"CastShadow",false)
            change(object,"Reflectance",0)
            if not object:IsA("Terrain") then change(object,"Material",api.smooth) end
            if object:IsA("MeshPart") then change(object,"RenderFidelity",api.meshPerformance) end
        elseif object:IsA("Decal") or object:IsA("Texture") then
            change(object,"Transparency",1)
        elseif object:IsA("Explosion") then
            change(object,"Visible",false)
        elseif object:IsA("Atmosphere") then
            change(object,"Density",0)
            change(object,"Haze",0)
            change(object,"Glare",0)
        elseif effects[object.ClassName] or object:IsA("PostEffect") then
            change(object,"Enabled",false)
        elseif object:IsA("Light") then change(object,"Shadows",false) end
    end
    if config.BoostFPS then
        change(services.lighting,"GlobalShadows",false)
        change(services.lighting,"FogEnd",9e9)
        if services.terrain then
            for _,field in ipairs({"WaterWaveSize","WaterWaveSpeed","WaterReflectance","WaterTransparency"}) do
                change(services.terrain,field,0)
            end
        end
        if api.quality then
            local ok,rendering,low=pcall(api.quality)
            if ok and rendering then
                self.rendering=rendering
                change(rendering,"QualityLevel",low)
            end
        end
        for _,root in ipairs({services.world,services.lighting})do
            table.insert(self.connections,root.DescendantAdded:Connect(enqueue))
        end
    end
    function self:step()
        if self.stopped or not config.BoostFPS then return 0 end
        if count==0 and not stack[1] and not roots[rootIndex] then
            if not overflow then return 0 end
            roots={services.world,services.lighting}
            rootIndex,overflow=1,false
        end
        local processed=0
        local deadline=clock()+(touch and 0.001 or 0.002)
        local preferPending=true
        while processed<batchSize and clock()<deadline do
            local object
            if preferPending then object=pop() or nextExisting() else object=nextExisting() or pop() end
            if not object then break end
            preferPending=not preferPending
            self:apply(object)
            processed+=1
        end
        return processed
    end
    function self:pendingCount()return count end
    if saved and type(saved.originalFPS)=="number" then self.originalFPS=saved.originalFPS end
    if canSetFPS and self.originalFPS==nil and type(api.getFPS)=="function" then
        local ok,value=pcall(api.getFPS)
        if ok and type(value)=="number" and value>=0 and value<math.huge then self.originalFPS=value end
    end
    if canSetFPS then
        if type(api.setFPS) == "function" then
            local ok, result = pcall(api.setFPS, config.FPSCap)
            if ok and result ~= false then
                self.appliedFPS = config.FPSCap
                if type(api.getFPS) == "function" then
                    local readOK, current = pcall(api.getFPS)
                    if readOK and type(current) == "number" and current ~= config.FPSCap then
                        self.appliedFPS = current ~= self.originalFPS and current or nil
                        self.warning = "FPS limit not confirmed"
                    end
                end
            else
                self.warning = "Executor refused the FPS limit"
            end
        else
            self.warning = "Executor FPS cap unavailable"
        end
    end
    function self:checkpoint()return {originalFPS=self.originalFPS}end
    function self:destroy()
        if self.stopped then return end
        self.stopped=true
        for _,connection in ipairs(self.connections)do connection:Disconnect()end
        table.clear(pending);table.clear(pendingSet);table.clear(stack);table.clear(roots)
        count=0
        local restored=0
        for object,properties in pairs(self.changes)do
            for property,values in pairs(properties)do
                pcall(function()
                    if object[property]==values.applied then object[property]=values.original end
                end)
            end
            restored+=1
            if restored%32==0 and api.pause then api.pause() end
        end
        table.clear(self.changes)
        self.rendering=nil
        if self.appliedFPS and type(api.setFPS)=="function" then
            local ok,current=false,nil
            if type(api.getFPS)=="function" then ok,current=pcall(api.getFPS)end
            if not ok or type(current)~="number" or current==self.appliedFPS then pcall(api.setFPS,self.originalFPS or 0)end
        end
    end
    return self
end

return Performance

end
bundled.Rendering = function()
local Rendering = {}

function Rendering.new(setEnabled)
    local self = {disabled = false, requested = false, uncertain = false, attempts = 0, retryAt = 0}

    function self:update(disabled, now, force)
        if disabled ~= self.requested or force then
            self.requested, self.attempts, self.retryAt = disabled, 0, 0
        end
        if self.disabled == disabled and not self.uncertain then return end
        if self.attempts >= 3 or now < self.retryAt then return end

        local ok, result = pcall(setEnabled, not disabled)
        if ok and result ~= false then
            self.disabled, self.uncertain, self.attempts = disabled, false, 0
        else
            self.uncertain = true
            self.attempts += 1
            self.retryAt = now + 0.5
        end
    end

    return self
end

return Rendering

end
bundled.FarmOverlay = function()
local Overlay = {}

local colors = {
    white = Color3.fromRGB(235, 240, 249), muted = Color3.fromRGB(159, 172, 191),
    orange = Color3.fromRGB(255, 180, 102), cyan = Color3.fromRGB(118, 217, 242),
    green = Color3.fromRGB(125, 225, 182), purple = Color3.fromRGB(193, 170, 245),
    gold = Color3.fromRGB(250, 212, 116),
}

local function amount(value)
    return string.format("%.0f", value):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

function Overlay.new(player, toggle, resolveReward)
    local destroyed=false
    local function set(object,property,value)
        if object[property]~=value then object[property]=value end
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = "NightfallFarmOverlay"
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 90
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local function frame(parent, name, x, y, width, height)
        local object = Instance.new("Frame")
        object.Name = name
        object.Position = UDim2.fromOffset(x, y)
        object.Size = UDim2.fromOffset(width, height)
        object.BackgroundTransparency = 1
        object.BorderSizePixel = 0
        object.Parent = parent
        return object
    end
    local function label(parent, name, text, x, y, width, height, size, color)
        local object = Instance.new("TextLabel")
        object.Name = name
        object.Position = UDim2.fromOffset(x, y)
        object.Size = UDim2.fromOffset(width, height)
        object.BackgroundTransparency = 1
        object.Font = Enum.Font.GothamMedium
        object.TextSize = size
        object.TextColor3 = color or colors.white
        object.TextXAlignment = Enum.TextXAlignment.Center
        object.TextWrapped = true
        object.Text = text
        object.Parent = parent
        return object
    end

    local background = frame(gui, "BlackScreen", 0, 0, 0, 0)
    background.Size = UDim2.fromScale(1, 1)
    background.BackgroundTransparency = 0
    background.BackgroundColor3 = Color3.new(0, 0, 0)
    local body = frame(background, "Summary", 0, 0, 680, 520)
    body.AnchorPoint = Vector2.new(0.5, 0.5)
    body.Position = UDim2.fromScale(0.5, 0.5)
    local scale = Instance.new("UIScale")
    scale.Parent = body
    local function resize()
        local camera = workspace.CurrentCamera
        if camera then
            local viewport = camera.ViewportSize
            scale.Scale = math.max(0.1, math.min(1.1, (viewport.X - 32) / 680, (viewport.Y - 130) / 520))
        end
    end
    resize()
    local camera = workspace.CurrentCamera
    local resizeConnection = camera and camera:GetPropertyChangedSignal("ViewportSize"):Connect(resize)

    label(body, "Title", "Nightfall · Auto Farm", 0, 0, 680, 38, 28, colors.orange)
    local status = label(body, "Status", "Initializing", 0, 80, 680, 48, 24, colors.green)
    local progress = label(body, "Progress", "", 0, 148, 680, 28, 20, colors.purple)
    label(body, "RewardHeading", "Session gains · approximate gains/hour", 0, 214, 680, 26, 18, colors.muted)

    local scroll = Instance.new("ScrollingFrame")
    scroll.Name = "RewardRows"
    scroll.Position = UDim2.fromOffset(160, 251)
    scroll.Size = UDim2.fromOffset(360, 178)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 2
    scroll.ScrollBarImageColor3 = colors.muted
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.CanvasSize = UDim2.new()
    scroll.Parent = body
    local list = Instance.new("UIListLayout")
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Padding = UDim.new(0, 6)
    list.Parent = scroll
    local rewardRows, selected = {}, {}
    local rewardColors = { gold=colors.gold, gems=colors.cyan, raid_medal=colors.purple }
    local function addReward(key, order)
        local color = rewardColors[key] or colors.green
        local row = frame(scroll, key:gsub("/", "_"), 0, 0, 352, 40)
        row.LayoutOrder = order
        local name, icon = resolveReward(key)
        if type(icon) == "string" and icon ~= "" then
            local picture = Instance.new("ImageLabel")
            picture.Name = "Icon"
            picture.Position = UDim2.fromOffset(4, 5)
            picture.Size = UDim2.fromOffset(30, 30)
            picture.BackgroundTransparency = 1
            picture.Image = icon
            picture.ScaleType = Enum.ScaleType.Fit
            picture.Parent = row
        else
            label(row, "Icon", "◆", 4, 5, 30, 30, 22, color)
        end
        local caption = label(row, "Name", name, 48, 0, 164, 40, 22, color)
        caption.TextXAlignment = Enum.TextXAlignment.Left
        caption.TextWrapped = false
        caption.TextTruncate = Enum.TextTruncate.AtEnd
        local value = label(row, "Value", "0", 216, 0, 132, 23, 23, colors.white)
        value.TextXAlignment = Enum.TextXAlignment.Right
        value.TextWrapped = false
        value.TextScaled = true
        local constraint = Instance.new("UITextSizeConstraint")
        constraint.MinTextSize = 16
        constraint.MaxTextSize = 23
        constraint.Parent = value
        local rate = label(row, "PerHour", "~ 0/h", 202, 23, 146, 17, 15, colors.muted)
        rate.TextXAlignment = Enum.TextXAlignment.Right
        rate.TextWrapped = false
        rate.TextScaled = true
        local rateConstraint = Instance.new("UITextSizeConstraint")
        rateConstraint.MinTextSize = 11
        rateConstraint.MaxTextSize = 15
        rateConstraint.Parent = rate
        rewardRows[key] = { value=value, rate=rate, row=row }
    end

    local timeRow = frame(body, "SessionTime", 218, 464, 244, 30)
    local clock = frame(timeRow, "ClockIcon", 2, 7, 16, 16)
    local circle = Instance.new("UICorner")
    circle.CornerRadius = UDim.new(1, 0)
    circle.Parent = clock
    local outline = Instance.new("UIStroke")
    outline.Color = colors.muted
    outline.Parent = clock
    local function hand(name, x, y, width, height)
        local object = frame(clock, name, x, y, width, height)
        object.BackgroundTransparency = 0
        object.BackgroundColor3 = colors.muted
    end
    hand("MinuteHand", 7, 3, 2, 6)
    hand("HourHand", 7, 8, 5, 2)
    local runtime = label(timeRow, "Runtime", "Session 00:00:00", 28, 0, 216, 30, 20, colors.muted)
    runtime.TextXAlignment = Enum.TextXAlignment.Left

    local controls = Instance.new("ScreenGui")
    controls.Name = "NightfallFarmOverlayControls"
    controls.ResetOnSpawn = false
    controls.IgnoreGuiInset = true
    controls.DisplayOrder = 1100
    controls.Enabled = false
    local button = Instance.new("TextButton")
    button.Name = "ToggleGameView"
    button.AnchorPoint = Vector2.new(1, 0)
    button.Position = UDim2.new(1, -20, 0, 54)
    button.Size = UDim2.fromOffset(240, 40)
    button.BackgroundColor3 = Color3.fromRGB(28, 31, 38)
    button.TextColor3 = colors.white
    button.Font = Enum.Font.GothamMedium
    button.TextSize = 15
    button.Text = "Show Game"
    button.Parent = controls
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = button
    local connection = button.Activated:Connect(toggle)
    local playerGui = player:WaitForChild("PlayerGui")
    gui.Enabled = false
    gui.Parent = playerGui
    controls.Parent = playerGui

    return {
        isVisible = function()
            return not destroyed and gui.Parent~=nil and gui.Enabled and background.Visible
        end,
        setView = function(_, blackScreen, needsRestore)
            set(gui, "Enabled", blackScreen)
            set(controls, "Enabled", blackScreen or needsRestore)
            set(button, "Text", needsRestore and "Show Game · Enable 3D" or "Show Game")
        end,
        update = function(self, activity, enemiesLeft, snapshot)
            if not self:isVisible() then return end
            set(status, "Text", "ϟ  " .. activity)
            set(progress, "Text", "Enemies left: " .. tostring(enemiesLeft or 0))
            local elapsed = math.floor(snapshot.elapsedSeconds)
            set(runtime, "Text", string.format("Session %02d:%02d:%02d", elapsed // 3600, elapsed // 60 % 60, elapsed % 60))
            table.clear(selected)
            for index, resource in ipairs(snapshot.resources) do
                local key = resource.id
                selected[key] = true
                if not rewardRows[key] then addReward(key, index) end
                local widgets = rewardRows[key]
                set(widgets.row, "LayoutOrder", index)
                set(widgets.value, "Text", amount(resource.earned))
                set(widgets.rate, "Text", "~ " .. amount(resource.perHour) .. "/h")
            end
            for key, widgets in pairs(rewardRows) do
                if not selected[key] then
                    widgets.row:Destroy()
                    rewardRows[key] = nil
                end
            end
        end,
        destroy = function()
            if destroyed then return end
            destroyed=true
            connection:Disconnect()
            if resizeConnection then resizeConnection:Disconnect() end
            controls:Destroy()
            gui:Destroy()
        end,
    }
end

return Overlay

end
bundled.WebhookFormat = function()
local Format = {}

local icons = {gold = "🪙", gems = "💎", raid_medal = "🏅"}

local function number(value)
    return (string.format("%.0f", tonumber(value) or 0):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function duration(value)
    local elapsed = math.max(0, math.floor(tonumber(value) or 0))
    return string.format("%02d:%02d:%02d", elapsed // 3600, elapsed // 60 % 60, elapsed % 60)
end

local function nameWithIcon(id, name)
    return (icons[id] and icons[id] .. " " or "") .. (name or tostring(id))
end

function Format.embed(kind, data, info)
    local embed = {color = 0xC99451, footer = {text = "Nightfall Hub · Anime Champions X"}}
    if kind == "stats" then
        embed.title = "Session Stats"
        embed.description = "Session time **" .. duration(data.elapsedSeconds) .. "**"
        local fields = {}
        for index, resource in ipairs(data.resources or {}) do
            if index > 18 then
                table.insert(fields, {name = "More materials", value = string.format("%d more in the hub tracker", #data.resources - index + 1)})
                break
            end
            table.insert(fields, {
                name = nameWithIcon(resource.id, resource.name),
                value = string.format("**%s** balance · **+%s** this session · **~%s/hr**",
                    number(resource.balance), number(resource.earned), number(resource.perHour)),
            })
        end
        if #fields > 0 then embed.fields = fields
        else embed.description ..= "\nChoose Tracked Materials in Farm → Performance." end
    elseif kind == "run" then
        local mode = ({raid = "Raid", stage = "Mission", defense = "Defense"})[data.gamemodeId] or "Run"
        embed.title = mode .. (({victory = " completed", defeat = " lost"})[data.status] or " ended")
        if data.status == "defeat" then embed.color = 0xC26464 end
        local activity = info.activity(data)
        local details = {}
        if activity then table.insert(details, activity) end
        if type(data.clearTimeSeconds) == "number" then table.insert(details, "Duration **" .. duration(data.clearTimeSeconds) .. "**") end
        if #details > 0 then embed.description = table.concat(details, " · ") end
        local totals, order = {}, {}
        for _, reward in ipairs(data.rewards or {}) do
            if type(reward.amount) == "number" and reward.amount > 0 then
                local id = reward.itemId or reward.kind or "Reward"
                if not totals[id] then table.insert(order, id) end
                totals[id] = (totals[id] or 0) + reward.amount
            end
        end
        local lines = {}
        for index, id in ipairs(order) do
            if index > 10 then table.insert(lines, string.format("+%d more", #order - index + 1)); break end
            table.insert(lines, nameWithIcon(id, info.item(id)) .. " · **+" .. number(totals[id]) .. "**")
        end
        embed.fields = {{name = "Rewards", value = #lines > 0 and table.concat(lines, "\n") or "None recorded"}}
    elseif kind == "summon" then
        embed.title = "Rare Summons"
        local lines = {}
        for _, champion in ipairs(data) do
            local label, rarity = info.champion(champion)
            if label then
                if #lines == 10 then table.insert(lines, "More summons in-game"); break end
                table.insert(lines, "**" .. label .. "** · " .. rarity .. (champion.shiny and " · Shiny" or ""))
            end
        end
        if #lines == 0 then return nil end
        embed.description = table.concat(lines, "\n")
    elseif kind == "test" then
        embed.title = "Webhook Test"
        embed.description = "Nightfall Hub is connected."
    else
        return nil
    end
    return embed
end

return Format

end
-- Bundled by build-live.ps1. Auto Farm directly controls execution.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local environment = getgenv()
while not game:IsLoaded() do task.wait(0.2) end
local placeConfig=require(ReplicatedStorage.Config.PlaceConfig)
assert(placeConfig.isProductionUniverse() or placeConfig.isPlaytestUniverse(), "This hub targets Anime Champions X and its subplaces")
local fusion=require(ReplicatedStorage.Packages.Fusion)
local dataService=require(ReplicatedStorage.Client.services.ClientDataService)
local dataDeadline=os.clock()+30
while fusion.peek(dataService.Status)~="ready" and os.clock()<dataDeadline do task.wait(0.2) end
assert(fusion.peek(dataService.Status)=="ready", "Waiting for player data timed out. Re-execute after the game finishes loading.")
if environment.NightfallRunner and environment.NightfallRunner.stop then environment.NightfallRunner.stop("Replaced by the hub") end
if environment.AnimeChampionsDashboard and environment.AnimeChampionsDashboard.unload then environment.AnimeChampionsDashboard.unload() end
local ui = bundled.VibeUI()
local Pages = bundled.Pages()
local Targeting=bundled.LiveTargeting()
local ZoneQueue=bundled.LiveZones()
local zones=ZoneQueue.new()
for _,page in ipairs(Pages) do
    if page.name=="Farm" then
        for _,section in ipairs(page.sections) do
            if section[1]=="Auto Farm" then
                for index=#section[3],1,-1 do
                    if section[3][index].id=="nearest" then table.remove(section[3],index) end
                end
                table.insert(section[3],3,{id="targetingMode",name="Targeting Mode",kind="Dropdown",catalog="targetingModes",default="nearest",info="Choose the next enemy group by remaining HP, level, or distance. Bigger Groups First ranks by living group size before other preferences in the overworld. Finish the current target before switching."})
                table.insert(section[3],4,{id="enemyCategory",name="Enemy Category",kind="Dropdown",catalog="enemyCategories",default="regular",info="Regular Only excludes objective objects, boss-class enemies and champion-rank or higher enemies. Applies to overworld farming. Required mission and raid enemies remain eligible."})
                for _,field in ipairs(section[3]) do
                    if field.id=="targets" then field.info="Select enemies to travel to their unlocked world. Leave empty to farm the current world. Zone Queue and newest-world travel take precedence." end
                end
            end
        end
    end
    if page.name=="Champions" then
        for _,section in ipairs(page.sections) do
            if section[1]=="Leveling" then
                table.insert(section[3],1,{id="equippedOnly",name="Equipped Only",kind="Toggle",default=true,info="Limit the leveling list and feeding to equipped champions."})
                for _,field in ipairs(section[3]) do if field.id=="levelChampions" then field.catalog="feedChampions" end end
            end
        end
        table.insert(page.sections,{"Champion Details",1,{
            {id="inspectChampion",name="Champion",kind="Dropdown",catalog="champions",default=""},
            {id="inspect",name="Show Unit Details",kind="Button"},
        }})
    end
end
local Settings = bundled.Settings()
local OrderList = bundled.OrderList()
local LiveGame = bundled.LiveGame()
local player = Players.LocalPlayer
local world = require(ReplicatedStorage.Shared.ecs.world)
local components = require(ReplicatedStorage.Shared.Components)
local packs = require(ReplicatedStorage.Shared.combat.Packs)
local Overworld = require(ReplicatedStorage.Config.OverworldMode)
local teams = require(ReplicatedStorage.Shared.utils.TeamUtils)
local characterDefs=require(ReplicatedStorage.Shared.CharacterDefs)
local replicator = require(ReplicatedStorage.Client.replicator)
local focus = require(ReplicatedStorage.Client.HostileFocus)
local network = require(ReplicatedStorage.Network)
local abilities = require(ReplicatedStorage.Client.services.ClientChampionAbilityService)
local roster=require(ReplicatedStorage.Client.services.ClientRosterService)
local guard=bundled.LiveGuard().new()
local globals=require(ReplicatedStorage.Client.services.ClientUIService.UIGlobals)
local transition=require(ReplicatedStorage.Client.services.ClientTeleportTransitionService)
local range = require(ReplicatedStorage.Config.CombatConfig).ATTACK_ORDER.MAX_DISTANCE
local state = { version="1.7.41", running = false, destroyed = false, active = nil, error = nil, attempts = 0, enemiesLeft = 0 }
environment.AnimeChampionsDashboard = state
local engineSettings = settings
local settings = Settings.new(Pages)
settings.fields.shopQuantity.max = LiveGame.shopQuantityLimit
local gameActions = LiveGame.new(state, settings)
local transactionFlags={"defense","summon","unlockBanners","buy","repair","newest","ascend","evolve","reroll","feed","buyFruit","dismantle","missions","raids","boss","questTasks","questFeed","questEquip","chests","raidChests","questItems","christmasGifts","drops"}
local catalogs, controls, orders = {}, {}, {}
local enemySelections={}
local enemyWorlds = {}
local nextFarmTravel = 0
local giftState, giftConfig
local function giftDestination(current)
    if not current or not settings.values.christmasGifts then return nil end
    if not giftState then
        local service = ReplicatedStorage.Client.services:FindFirstChild("ClientChristmasGiftState")
        local config = ReplicatedStorage.Config:FindFirstChild("ChristmasGifts")
        if not service or not config then return nil end
        giftConfig = require(config)
        giftState = require(service)
    end
    return Targeting.giftWorld(fusion.peek(giftState.Standing),Overworld,LiveGame.read("ClearedBosses"),current)
end
local target, targetSince, teamWaitUntil
for _, page in ipairs(Pages) do
    for _, section in ipairs(page.sections) do
        for _, field in ipairs(section[3]) do
            if field.catalog then catalogs[field.catalog] = {} end
        end
    end
end
catalogs.afterRun = { { id = "world", label = "Back To World" } }
local function enemies()
    local result = {}
    local inInstance = fusion.peek(globals.GamemodeId) ~= "overworld"
    local area = not inInstance and LiveGame.world()
    local giftId = area and giftConfig and giftConfig.CANES_BY_WORLD[area] and giftConfig.characterFor(area)
    local sizeFirst = not inInstance and state.running and settings.values.biggerGroupsFirst
    local requireTargetable = inInstance or state.running and settings.values.zoneQueue
    local entity
    for id, value in world:query(components.Player) do
        if value == player then entity = id break end
    end
    if not entity then return result end
    for id, summary in pairs(packs.activeSummaries()) do
        local member = summary.members[1]
        local inArea=inInstance and world:get(id,components.PackWorld)==nil or not inInstance and world:get(id,components.PackWorld)==area
        if (sizeFirst or inInstance and (settings.values.defense or settings.values.boss)) and inArea then
            member=nil
            for _,unit in ipairs(summary.members) do
                local hp=world:get(unit,components.CurrentHealth)
                if (hp==nil or hp>0) and world:has(unit,components.Targetable) and not world:has(unit,components.Sealed)
                    and not world:has(unit,components.OtherWorld) and teams.areEntitiesHostile(entity,unit) then
                    member=unit
                    break
                end
            end
        end
        local available=not requireTargetable or member and world:has(member,components.Targetable) and not world:has(member,components.Sealed) and not world:has(member,components.OtherWorld)
        if member and summary.centroid and inArea and available and teams.areEntitiesHostile(entity, member) then
            local character = world:get(member, components.Character)
            local health,level,remaining=0,0,0
            local special, ranged, santa = false, false, false
            local gift = false
            local selectedMember
            for _,activeMember in ipairs(summary.members) do
                local memberHealth = world:get(activeMember, components.CurrentHealth)
                if sizeFirst and activeMember~=member and (not world:has(activeMember,components.Targetable)
                    or world:has(activeMember,components.Sealed) or world:has(activeMember,components.OtherWorld)
                    or not teams.areEntitiesHostile(entity,activeMember)) then continue end
                health += math.max(0, memberHealth or 0)
                if memberHealth == nil or memberHealth > 0 then remaining += 1 end
                level=math.max(level,world:get(activeMember,components.CharacterLevel) or 0)
                local memberCharacter=world:get(activeMember,components.Character)
                if memberCharacter and (memberHealth == nil or memberHealth > 0) then
                    if not inInstance and not selectedMember and #settings.values.targets > 0
                        and table.find(settings.values.targets, enemySelections[memberCharacter] or memberCharacter) then
                        selectedMember = memberCharacter
                    end
                    if (memberCharacter == giftId or memberCharacter == "christmas_gift") and world:has(activeMember,components.Targetable)
                        and not world:has(activeMember,components.Sealed) and not world:has(activeMember,components.OtherWorld) then
                        gift = true
                    end
                    local def = characterDefs.get(memberCharacter)
                    if Targeting.isSpecial(def,characterDefs.ENEMY_RANK_LADDER.champion.powerRank,world:has(activeMember,components.OverworldBoss)) then special=true end
                    ranged = ranged or def.ranged == true or def.class == "Ranged"
                    local name = tostring(memberCharacter) .. " " .. tostring(def.displayName or "")
                    if name:lower():gsub("[%W_]", ""):find("evilsanta",1,true) then santa = true end
                end
            end
            table.insert(result, {
                id = id, position = summary.centroid,
                character = tostring(character or id),
                selectionId = selectedMember and (enemySelections[selectedMember] or selectedMember) or enemySelections[tostring(character or id)],
                label = world:get(member, components.DisplayName) or tostring(character or id),
                boss=world:has(member,components.BossFight) or world:has(member,components.OverworldBoss),
                special=special,
                ranged=ranged, santa=santa, gift=gift,
                level = level,
                health = health,
                remaining = remaining,
                shiny = world:has(member, components.Shiny),
            })
        end
    end
    return result
end
local syncing = true
local function refresh()
    for name, items in pairs(LiveGame.catalogs(settings.values)) do catalogs[name]=items end
    local maximum,extra=LiveGame.pullCapacity(settings.values.banner)
    settings.fields.pulls.max=maximum
    catalogs.summonCapacity={{id=tostring(maximum),label=tostring(extra)}}
    catalogs.defenseOptions={{id="might",label="Might"},{id="frenzy",label="Frenzy"},{id="finisher",label="Finisher"},
        {id="quickcast",label="Quickcast"},{id="fortitude",label="Fortitude"},{id="reinforcements",label="Reinforcements"}}
    catalogs.targetingModes=Targeting.modes
    catalogs.enemyCategories=Targeting.categories
    local seen, list = {}, {}
    local CharacterDefs = require(ReplicatedStorage.Shared.CharacterDefs)
    local locations = {}
    local cleared = LiveGame.read("ClearedBosses")
    for _, area in ipairs(Overworld.getTravelAreaIds()) do
        if area == Overworld.CITY_ID or not Overworld.isWorldReleased(area) then continue end
        local unlocked = cleared and Overworld.isWorldUnlocked(cleared, area)
        for _, id in ipairs(Overworld.getWorldEnemyIds(area) or {}) do
            if not seen[id] then
                seen[id]=true
                table.insert(list,{id=id,label=CharacterDefs.get(id).displayName})
                locations[id] = {}
            end
            if unlocked then table.insert(locations[id],area) end
        end
    end
    for _, enemy in ipairs(enemies()) do
        if not seen[enemy.character] then
            seen[enemy.character] = true
            table.insert(list, { id = enemy.character, label = enemy.label })
        end
    end
    catalogs.enemies = Targeting.groupEnemies(list)
    enemySelections={}
    enemyWorlds={}
    for _,group in ipairs(catalogs.enemies) do
        local areas = {}
        for _,alias in ipairs(group.aliases) do
            enemySelections[alias]=group.id
            for _, area in ipairs(locations[alias] or {}) do table.insert(areas, area) end
        end
        enemyWorlds[group.id] = areas
    end
end
-- A returning player may already have loaded enemy packs on the first catalog scan.
settings:restore({},catalogs,{})
refresh()
local function cardIds()
    local ids={} for _,item in ipairs(catalogs.cards) do table.insert(ids,item.id) end return ids
end
settings:restore({}, catalogs, cardIds())
for _,id in ipairs(transactionFlags) do settings.values[id]=false end
local rewards = bundled.LiveRewards().new(state, settings)
local webhook = bundled.LiveWebhook().new(state,settings)
local tracker=bundled.LiveStats().new(state,settings,bundled.LiveStatsModel(),webhook)
local eventSequence=0
local function emit(kind,data)
    eventSequence+=1
    webhook:enqueue(kind,data,kind.."/"..eventSequence)
end
local Defense=bundled.Defense()
local defense=Defense.new()
state.defense=defense
local controllers=bundled.LiveController().new(state,settings,bundled.LiveProgression(),bundled.LiveLoot(),bundled.LiveRuns(),emit)
gameActions.emit=emit
ui.Config.Rounded = true
ui.Config.Outlines = true
ui.Config.NotificationSound = ""
ui:SetTheme({ Background = Color3.fromRGB(18,20,23), ["Page Background"] = Color3.fromRGB(18,20,23),
    Inline = Color3.fromRGB(29,31,35), Element = Color3.fromRGB(40,42,47),
    Accent = Color3.fromRGB(255,143,24), Text = Color3.fromRGB(245,245,247),
    Border = Color3.fromRGB(59,63,72), Outline = Color3.fromRGB(76,81,91) })
local input = game:GetService("UserInputService")
if input.TouchEnabled then ui:SetScale(0.85) end
local window = ui:Window({ Title = "Anime Champions X", Layout = "Top", Size = UDim2.fromOffset(750,720), FitToScreen = input.TouchEnabled })
local function notify(message)
    ui:Notification({ Title = "Anime Champions X", Description = message, Type = "warning" })
end
window.Maid:GiveTask(player.Idled:Connect(function()
    if state.destroyed or not settings.values.antiAFK then return end
    local ok = pcall(function()
        local virtualUser = game:GetService("VirtualUser")
        virtualUser:CaptureController()
        virtualUser:ClickButton2(Vector2.zero)
    end)
    if not ok and not state.antiAFKUnavailable then
        notify("Anti-AFK input is unavailable on this client")
    end
    state.antiAFKUnavailable = not ok
end))
local function stop()
    state.running = false
    state.active = nil
    state.enemiesLeft = 0
    target = nil
    zones:reset()
    settings.values.farm = false
    if controls.farm then
        local previous = syncing
        syncing = true
        controls.farm:Set(false)
        syncing = previous
    end
    network.RetreatUnits:FireServer()
end
local function applyFarmToggle(value)
    if value then
        state.error = nil
        state.attempts = 0
        state.running = true
    else
        stop()
    end
end
local function map(value, items, reverse)
    local lookup = {}
    for _, item in ipairs(items) do
        if reverse then lookup[item.label] = item.id else lookup[item.id] = item.label end
    end
    if type(value) ~= "table" then return lookup[value] end
    local result = {}
    for _, selected in ipairs(value) do
        if lookup[selected] then table.insert(result, lookup[selected]) end
    end
    return result
end
local capacityLabel, updateView
local function sync()
    syncing = true
    if capacityLabel then
        local maximum,extra=LiveGame.pullCapacity(settings.values.banner)
        capacityLabel:SetText(string.format("Summon limit: %d · Extra pulls: %d",maximum,extra))
    end
    for id, control in pairs(controls) do
        local field = settings.fields[id]
        local value = settings.values[id]
        if id=="pulls" then control:SetRange(1,field.max)end
        if field.catalog then
            local labels = {}
            control.ItemTooltips={}
            for _, item in ipairs(catalogs[field.catalog]) do
                table.insert(labels, item.label)
                control.ItemTooltips[item.label]=item.description or item.label
            end
            control:Refresh(labels)
            value = map(value, catalogs[field.catalog])
        end
        control:Set(value)
    end
    local labels={}
    for _,item in ipairs(catalogs.cards) do labels[item.id]=item.label end
    for id, order in pairs(orders) do order:set(settings.values[id], id=="cards" and labels or {}) end
    syncing = false
    if updateView then updateView() end
end
local connected = { summon=true, banner=true, holidayCurrency=true, booster=true, pulls=true, unlockBanners=true, world=true, newest=true,
    repair=true, repairs=true, offers=true, buy=true, keepGold=true,
    accept=true, claim=true, daily=true, milestones=true, pass=true, freeRewards=true, equip=true, questFirst=true,
    farm=true, targets=true, preferred=true, shiny=true, maxLevel=true,
    abilities=true, guardBreak=true, retreat=true, retreatBelow=true, returnAt=true }
for id in pairs(settings.fields) do connected[id]=true end
local actions = {
    refresh = function() refresh(); settings:restore(settings.values, catalogs, cardIds()); sync() end,
    travel = function() local ok,message=gameActions:travel(settings.values.world); if not ok then notify(message) end end,
}
actions.addZone = function()
    local worldId = LiveGame.world()
    if fusion.peek(globals.GamemodeId) ~= "overworld" or not worldId then
        notify("Add zones in the overworld")
        return
    end
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then notify("Wait for your character to spawn"); return end
    local number = zones:add(worldId, character, root)
    notify("Added Zone " .. number)
end
actions.clearZones = function()
    zones:clear()
    if settings.values.zoneQueue then target = nil end
    notify("Cleared all zones")
end
actions.refreshTrait=actions.refresh
actions.refreshFeed=actions.refresh
actions.resetStats=function() tracker:reset() end
local webhookInput
local function readWebhookField()
    if webhookInput then webhook:setAddress(webhookInput:GetText()) end
end
actions.sendStats=function()
    readWebhookField()
    tracker:send(true)
    notify(webhook.message)
end
actions.inspect=function()
    local uid=settings.values.inspectChampion
    local champion=(LiveGame.read("Champions") or {})[uid]
    if not champion then notify("Select a champion first"); return end
    local slot=table.find(LiveGame.read("EquippedChampions") or {},uid)
    local name=require(ReplicatedStorage.Shared.CharacterDefs).get(champion.id).displayName
    ui:Prompt({Title="Unit details",Default=name.."\nUnit ID "..uid.."\n"..(slot and "Equipped in slot "..slot or "Unequipped"),ConfirmText="Done"})
end
actions.testWebhook = function()
    readWebhookField()
    eventSequence+=1
    webhook:enqueue("test",{message="Anime Champions X connection test"},"test/"..eventSequence,true)
    notify(webhook.message)
end
local farmTab, status, rewardStatus, webhookStatus, performanceStatus, traitStatus
local serviceLabels={}
for _, page in ipairs(Pages) do
    local tab = window:Tab({ Name = page.name, Columns = page.columns or 2 })
    if page.name == "Farm" then farmTab = tab end
    for _, definition in ipairs(page.sections) do
        local section = tab:Section({ Name = definition[1], Side = definition[2] })
        if page.name == "Farm" and definition[1] == "Auto Farm" then status = section:Label("Stopped") end
        if page.name == "Farm" and definition[1] == "Performance" then performanceStatus = section:Label("Off") end
        if page.name == "Champions" and definition[1] == "Traits" then traitStatus = section:Label("Ready") end
        if page.name == "Quests" and definition[1] == "Quests" then rewardStatus = section:Label("Checking quests and rewards") end
        if page.name == "Webhook" and definition[1] == "Discord Connection" then webhookStatus = section:Label(webhook.message) end
        if (page.name=="Summon" and definition[1]=="Auto Summon") or page.name=="Shops" then table.insert(serviceLabels,section:Label("Ready")) end
        if page.name=="Summon" and definition[1]=="Auto Summon" then
            local maximum,extra=LiveGame.pullCapacity(settings.values.banner)
            capacityLabel=section:Label(string.format("Summon limit: %d · Extra pulls: %d",maximum,extra))
        end
        local order = definition[4]
        if order then
            section:Label(order == "priority" and "Highest eligible activity controls movement." or "Highest ranked available card wins the vote.")
            orders[order] = OrderList.new(section.Content, window.Maid, function(value) settings.values[order] = value end)
            local labels={} for _,item in ipairs(catalogs.cards) do labels[item.id]=item.label end
            orders[order]:set(settings.values[order],order=="cards" and labels or {})
        end
        for _, field in ipairs(definition[3]) do
            if field.kind == "Button" then
                section:Button():Add(field.name, function()
                    if actions[field.id] then actions[field.id]() end
                end)
            elseif field.kind == "WebhookAddress" then
                webhookInput = section:Textbox({ Name = field.name, Flag = "live.webhookAddress", Default = "",
                    Placeholder = "Paste your Discord webhook URL", Callback = function(value) webhook:setAddress(value) end })
            else
                local config = { Name = field.name, Flag = "live." .. field.id, Default = settings.values[field.id],
                    Min = field.min, Max = field.max, Decimals = field.step, Finished = field.kind == "Textbox", Placeholder = field.placeholder,
                    Tooltip = field.info }
                if field.id=="bossReady" or field.id=="missionReady" then config.Tooltip="Wait until every equipped champion reaches the displayed enemy level." end
                if field.id=="pulls" then config.Tooltip="Maximum follows your purchased summon capacity.";config.Decimals=1 end
                if field.catalog then
                    config.Multi, config.Items, config.ItemTooltips = field.multi, {}, {}
                    for _, item in ipairs(catalogs[field.catalog]) do
                        table.insert(config.Items, item.label)
                        config.ItemTooltips[item.label]=item.description or item.label
                    end
                    config.Default = map(config.Default, catalogs[field.catalog])
                    if field.id == "statsResources" or field.id == "stopTraits" then config.Search = true end
                end
                config.Callback = function(value)
                    if syncing or state.destroyed then return end
                    if field.catalog then value = map(value, catalogs[field.catalog], true) end
                    local ok, message = settings:set(field.id, value, catalogs)
                    if not ok then notify(message); sync(); return end
                    if field.id == "questTasks" and not value and settings.values.questFeed then state.setOption("questFeed",false) end
                    if field.id == "farm" then applyFarmToggle(value) end
                    if updateView and field.id == "blackScreen" then updateView(true) end
                    if field.id == "zoneQueue" then target=nil; zones:reset() end
                    if field.id=="targetingMode" or field.id=="enemyCategory" or field.id=="biggerGroupsFirst" then target=nil end
                    if field.id=="equippedOnly" then actions.refresh() end
                    if field.id=="banner" then actions.refresh()end
                    if connected[field.id] then rewards:reset() end
                    if field.kind=="Toggle" or field.id=="bossChoice" then controllers:reset(); gameActions.failures=0 end
                end
                controls[field.id] = section[field.kind](section, config)
            end
        end
    end
end
local heartbeat
local Performance = bundled.Performance()
local lighting = game:GetService("Lighting")
local optimizer, performanceKey, performanceError
local performanceBusy = false
local rendering = bundled.Rendering().new(function(enabled) return RunService:Set3dRenderingEnabled(enabled) end)
local itemDefs = require(ReplicatedStorage.Shared.ItemDefs)
local function showGame()
    local wasSyncing = syncing
    syncing = true
    settings.values.blackScreen = false
    controls.blackScreen:Set(false)
    syncing = wasSyncing
    updateView(true)
end
local overlay = bundled.FarmOverlay().new(player, showGame, function(id)
    local item = itemDefs.get(id)
    return item.displayName, item.icon
end)

updateView = function(force)
    local values = settings.values
    rendering:update(values.blackScreen, os.clock(), force)
    overlay:setView(values.blackScreen, rendering.disabled or rendering.uncertain)

    local warning
    if rendering.uncertain then
        if rendering.attempts < 3 then warning = "Retrying 3D rendering…"
        elseif rendering.requested then warning = "Could not disable 3D rendering"
        else warning = "Could not restore 3D · try Show Game again" end
    end
    performanceStatus:SetText(warning or performanceError or (optimizer and optimizer.warning)
        or (optimizer and optimizer.appliedFPS and ("FPS limit: " .. optimizer.appliedFPS))
        or (rendering.disabled and "3D rendering off")
        or (optimizer and "Boost FPS active") or "Off")
end

local function updatePerformance(mainTick)
    if not mainTick and not optimizer then return end
    if performanceBusy then return end
    performanceBusy = true
    local ok, message = pcall(function()
        if not mainTick then optimizer:step(); return end
        local values = settings.values
        local limit = values.limitFPS and values.fpsCap or 0
        local key = tostring(values.boostFPS) .. "/" .. limit
        if key ~= performanceKey then
            performanceKey, performanceError = key, nil
            if optimizer then optimizer:destroy(); optimizer = nil end
            if state.destroyed then return end
            if values.boostFPS or limit > 0 then
                optimizer = Performance.new({ BoostFPS = values.boostFPS, FPSCap = limit }, { world = workspace, lighting = lighting,
                    players = Players, terrain = workspace:FindFirstChildOfClass("Terrain") }, {
                    touch = input.TouchEnabled,
                    setFPS = setfpscap or environment.setfpscap or environment.set_fps_cap,
                    getFPS = getfpscap or environment.getfpscap or environment.get_fps_cap,
                    meshPerformance = Enum.RenderFidelity.Performance,
                    smooth = Enum.Material.SmoothPlastic, pause = task.wait,
                    quality = function() return engineSettings().Rendering, Enum.QualityLevel.Level01 end,
                })
            end
        end

        if optimizer then optimizer:step() end
    end)
    if not ok then
        if optimizer then pcall(optimizer.destroy, optimizer); optimizer = nil end
        performanceError = "Performance mode stopped"
        if not state.destroyed then performanceStatus:SetText(performanceError) end
        state.performanceError = tostring(message)
    end
    performanceBusy = false
end

local unloadUI = ui.Unload
function state.unload()
    if state.destroyed then return end
    if state.reconnect then state.reconnect:close() end
    if state.teleportConnection then state.teleportConnection:Disconnect() end
    stop()
    state.destroyed = true
    if heartbeat then heartbeat:Disconnect() end
    rendering:update(false, os.clock(), true)
    for _ = 1, 2 do
        if not rendering.uncertain then break end
        task.wait(0.1)
        rendering:update(false, os.clock(), true)
    end
    while performanceBusy do task.wait() end
    if optimizer then optimizer:destroy(); optimizer = nil end
    controllers:destroy()
    zones:clear()
    tracker:destroy()
    overlay:destroy()
    unloadUI(ui)
    if environment.AnimeChampionsDashboard == state then environment.AnimeChampionsDashboard = nil end
end
local profiles = farmTab:Section({ Name = "Preferences", Side = 2 })
profiles:Button():Add("Unload", function() task.defer(state.unload) end)
profiles:Button():Add("Export JSON", function()
    ui:Prompt({ Title = "Copy preferences", Default = HttpService:JSONEncode(settings.values), ConfirmText = "Done" })
end)
profiles:Button():Add("Import JSON", function()
    ui:Prompt({ Title = "Paste preferences", Confirm = function(raw)
        local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
        if not ok or type(value) ~= "table" then notify("Enter a JSON object"); return end
        stop(); settings:restore(value, catalogs, cardIds()); settings.values.farm = false
        for _,id in ipairs(transactionFlags) do settings.values[id]=false end
        sync()
    end })
end)
local retreating = false
local lastOrder, nextTick, cooldown = 0, 0, 0
local lastCatalogCheck=0
local catalogSignature=""
local function castAbilities(now)
    local values=settings.values
    if not values.abilities then return end
    local engaged=focus.resolve()
    for pack in pairs(engaged and engaged.packSet or {}) do
        if not values.guardBreak or guard:canUse(pack,now) then
            for slot,uid in ipairs(fusion.peek(roster.ActiveRoster) or {}) do
                if abilities.IsReady(uid) then abilities.ActivateBySlotIndex(slot) end
            end
            return
        end
    end
end
local visitedSpawns = setmetatable({}, {__mode = "k"})
local nextSearch = 0
local function searchWorld(now, area, root, character, values)
    if not area or area == Overworld.CITY_ID or now < nextSearch then return end
    nextSearch = now + 1.6
    local config = Overworld.getWorld(area)
    if not config or not config.enemyDrawDistance or not config.packs or not config.levels then return end
    local maps = workspace:FindFirstChild("Maps")
    local map = maps and maps:FindFirstChild(area)
    local folder = map and map:FindFirstChild("Enemies")
    if not folder then return end
    local marker = Targeting.nextSpawn(folder:QueryDescendants("BasePart[$PackVariant]"), config,
        root.Position, values, enemySelections, visitedSpawns, now)
    if not marker then return end
    state.lastSearch = {area = area, region = marker.Parent.Name, distance = math.floor((marker.Position-root.Position).Magnitude), at = now}
    state.overlayActivity = "Searching " .. marker.Parent.Name
    status:SetText(state.overlayActivity)
    character:PivotTo(CFrame.new(marker.Position + Vector3.new(0, 4, 0)))
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    return true
end
local function tick(now)
    if syncing then return end
    state.enemiesLeft = 0
    local mode = fusion.peek(globals.GamemodeId)
    local worldId = mode == "overworld" and LiveGame.world() or nil
    local giftWorld = giftDestination(worldId)
    zones:show(worldId)
    local useZones = mode == "overworld" and state.running and settings.values.zoneQueue and not giftWorld
    if not useZones then zones:highlight(nil) end
    -- World drops are collected by the game at any distance.
    if mode ~= "overworld" then controllers:collectDrops() end
    webhookStatus:SetText(webhook.message)
    if fusion.peek(transition.Active) then status:SetText("Waiting for instance transition"); return end
    local defending=mode=="defense" and settings.values.defense
    local defenseLabel,goal,farmEnemies
    if defending then
        local ended
        farmEnemies=enemies()
        defenseLabel,ended=defense:update(settings.values,now,controllers.runs,#farmEnemies>0)
        state.defenseLabel=defenseLabel
        state.overlayActivity=defenseLabel
        local maps=workspace:FindFirstChild("Maps")
        goal=Defense.crystal(maps and maps:FindFirstChild("primary"))
        if ended then target=nil; state.active=nil; status:SetText(defenseLabel); return end
    else
        state.defenseLabel=nil
        defense:reset()
    end
    castAbilities(now)
    if now-lastCatalogCheck>=3 then
        lastCatalogCheck=now
        refresh()
        local signature=HttpService:JSONEncode(catalogs)
        if signature~=catalogSignature then
            catalogSignature=signature
            settings:restore(settings.values,catalogs,cardIds())
            sync()
            target=nil
        end
    end
    if not defending and not gameActions.busy and not controllers.busy then rewards:tick(now) end
    rewardStatus:SetText(rewards.message)
    if rewards.moving then status:SetText(rewards.message); return end
    local maximumRank=math.huge
    local zoneIndex, zoneEnemies
    local queue = useZones and zones.worlds[worldId] or nil
    if useZones then
        if queue then zoneIndex, zoneEnemies = ZoneQueue.select(queue.centers, queue.cursor, enemies()) end
        if zoneIndex then maximumRank = table.find(settings.values.priority, "Auto Farm") or 99 end
    elseif (state.running or settings.values.christmasGifts) and mode=="overworld" then
        farmEnemies=enemies()
        for _,enemy in ipairs(farmEnemies) do
            if Targeting.gift(enemy,settings.values,mode) or state.running and Targeting.allowed(enemy,settings.values) then
                maximumRank=table.find(settings.values.priority,"Auto Farm") or 99
                break
            end
        end
    end
    local destination = giftWorld
    if giftWorld then
        maximumRank = table.find(settings.values.priority,"Auto Farm") or 99
    elseif state.running and worldId and not useZones and not settings.values.newest and maximumRank == math.huge then
        destination = Targeting.destination(settings.values.targets, enemyWorlds, worldId)
        if destination and destination ~= worldId then maximumRank = table.find(settings.values.priority,"Auto Farm") or 99 end
    end
    local controllerRank=maximumRank
    if settings.values.summon then
        local summon=gameActions:summonPlan(settings.values,LiveGame.read("Items") or {})
        if summon then controllerRank=math.min(controllerRank,(table.find(settings.values.priority,"Auto Summon") or 99)-0.5) end
    end
    if not defending and not rewards.busy and not gameActions.busy then controllers:tick(now,controllerRank) end
    traitStatus:SetText(controllers.traitMessage or "Ready")
    if controllers.busy then status:SetText(controllers.message); return end
    if not rewards.busy then gameActions:tick(now,maximumRank,giftWorld ~= nil) end
    for _,label in ipairs(serviceLabels) do label:SetText(gameActions.message) end
    if gameActions.busy then status:SetText(gameActions.message); return end
    if destination and destination ~= worldId and not rewards.busy and (giftWorld or not settings.values.newest) then
        target = nil
        if now >= nextFarmTravel then
            nextFarmTravel = now + 12
            local ok, reason = gameActions:travel(destination)
            if not ok then status:SetText(reason); return end
        end
        status:SetText((giftWorld and "Traveling to Christmas gift · " or "Traveling to selected enemies · ") .. Overworld.getAreaName(destination))
        return
    end
    local giftMode = mode=="overworld" and settings.values.christmasGifts
    if not defending and not giftMode and not state.running and not settings.values.missions and not settings.values.raids and not settings.values.boss then status:SetText(controllers.message); return end
    local values = settings.values
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not humanoid or not root or humanoid.Health <= 0 then
        state.active = nil; target = nil; status:SetText("Waiting for respawn"); return
    end
    if values.retreat and not defending then
        local health = controllers:teamHealth()
        local waiting = Targeting.shouldRetreat(retreating, health, values.retreatBelow, values.returnAt)
        if waiting and not retreating then network.RetreatUnits:FireServer(); target = nil end
        retreating = waiting
        if waiting then status:SetText("Waiting for health recovery"); return end
    else
        retreating = false
    end
    local best
    local questTargets = values.questFirst and rewards:questTargets() or {}
    local instanceCombat=Targeting.instanceCombat(mode,values,state.running)
    if useZones then
        if not zoneIndex then
            zones:highlight(queue and queue.markers[queue.cursor])
            state.active = nil
            target = nil
            status:SetText(queue and "Zone Queue · Waiting for enemies" or "Zone Queue · Add a zone to start")
            return
        end
        if zoneIndex ~= queue.cursor then target = nil end
        queue.cursor = zoneIndex
        zones:highlight(queue.markers[zoneIndex])
    end
    for _, enemy in ipairs(useZones and zoneEnemies or farmEnemies or enemies()) do
        enemy.questTarget = questTargets[enemy.character] or questTargets["*"] or false
        if useZones or Targeting.gift(enemy,values,mode) or defending or (instanceCombat or state.running) and Targeting.allowed(enemy,values,instanceCombat) then
            enemy.distance = (enemy.position - root.Position).Magnitude
            if goal then enemy.toCrystal=(enemy.position-goal).Magnitude end
            best=Targeting.pick(best,enemy,target,values,mode)
            state.enemiesLeft += enemy.remaining
        end
    end
    local enemy=best
    if not enemy and giftMode and not state.running then
        state.active=nil; target=nil; status:SetText("Waiting for a Christmas gift in this world"); return
    end
    if not enemy then
        state.active, target = nil, nil
        if state.running and worldId and not useZones and not giftWorld and not rewards.busy
            and searchWorld(now, worldId, root, character, values) then return end
        status:SetText(defenseLabel or (values.boss and not state.running and controllers.message) or "Waiting for eligible enemies. Check category, selected types and level cap.")
        return
    end
    if enemy.id ~= target then target, targetSince, teamWaitUntil = enemy.id, now, nil end
    if now - targetSince > 90 then
        target = nil; network.RetreatUnits:FireServer(); cooldown = now + 5
        state.error = "Target timed out. Retrying in 5 seconds"; return
    end
    state.active = defending and "Defense" or "Auto Farm"
    local activity = defenseLabel or useZones and string.format("Zone %d/%d", zoneIndex, #queue.centers) or "Auto Farm"
    if Targeting.gift(enemy,values,mode) then activity="Christmas gift" end
    local waitForTeam = mode == "raid" and values.raidWaitForTeam or mode == "overworld" and values.waitForTeam
    state.overlayActivity = activity .. " · " .. enemy.label
    status:SetText(activity .. " · " .. enemy.label .. " · " .. math.floor(enemy.distance) .. " studs")
    if enemy.distance > 12 then
        local checkAt = defending and Defense.settle(enemy.distance,targetSince,now,lastOrder)
        local destination = enemy.position + Vector3.new(0, 3, 8)
        character:PivotTo(CFrame.lookAt(destination, enemy.position))
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
        enemy.distance = (enemy.position - root.Position).Magnitude
        if waitForTeam then teamWaitUntil = teamWaitUntil or now + 6 end
        if checkAt then nextTick=checkAt; return end
    end
    local engaged = focus.resolve()
    if enemy.distance <= range and not (engaged and engaged.packSet[enemy.id]) and now - lastOrder >= 1 then
        if waitForTeam and teamWaitUntil and now < teamWaitUntil and not controllers:teamNear(root.Position) then
            state.overlayActivity = activity .. " · Waiting for team"
            status:SetText(state.overlayActivity)
            return
        end
        local serverId = replicator:get_server_entity(enemy.id)
        if serverId then
            network.EngagePack:FireServer(serverId)
            lastOrder, teamWaitUntil = now, now
        end
    end
end
local nextOverlay = 0
syncing = false
heartbeat = RunService.Heartbeat:Connect(function()
    local now = os.clock()
    if state.destroyed then return end
    if state.reconnect and state.reconnect.due then return end
    guard:update(now)
    local mainTick = now >= nextTick
    if mainTick then
        nextTick = now + 0.4
        updateView()
    end
    updatePerformance(mainTick)
    if state.destroyed then return end
    if not mainTick and (not gameActions.shopActive or syncing or now < cooldown or controllers.busy
        or rewards.busy or rewards.moving or fusion.peek(transition.Active)) then
        return
    end
    local ok, message = xpcall(function()
        if not mainTick then gameActions:tickShop(now); return end
        tracker:tick(now)
        if overlay:isVisible() and now >= nextOverlay then
            local activity = state.defenseLabel or state.enemiesLeft > 0 and state.overlayActivity
                or (state.running and "Waiting for enemies" or "Auto Farm idle")
            overlay:update(activity, state.enemiesLeft, tracker:snapshot(now,true))
            nextOverlay = now + 1
        end
        webhook:tick(now)
        if now < cooldown then status:SetText(state.error or "Retry cooldown"); return end
        tick(now)
    end, debug.traceback)
    if ok then
        if mainTick then state.attempts = 0 end
    else
        state.attempts += 1
        state.error = tostring(message)
        cooldown = now + math.min(15, 2 ^ state.attempts)
        status:SetText("Error · " .. state.error)
        if state.attempts >= 3 then stop(); if settings.values.defense then state.setOption("defense",false) end; notify(state.error) end
    end
end)
state.status = function() return { running = state.running, active = state.active, error = state.error,
    rewards = rewards.message, claimed = rewards.claimed, failures = rewards.failures, gameActions=gameActions.message,controllers=controllers.message,webhook=webhook.message } end
state.catalogs = function() return catalogs end
state.summonCapacity=function()local maximum,extra=LiveGame.pullCapacity(settings.values.banner);local _,sliderMaximum=controls.pulls:GetRange();return {maximum=maximum,extraPulls=extra,sliderMaximum=sliderMaximum}end
state.stats = function() return tracker:snapshot(os.clock()) end
state.audit = function()
    local pending={}
    for _,page in ipairs(Pages) do
        for _,section in ipairs(page.sections) do
            for _,field in ipairs(section[3]) do
                if field.kind=="Toggle" and not connected[field.id] then table.insert(pending,field.name) end
            end
        end
    end
    return {pending=pending,world=LiveGame.world(),mode=fusion.peek(globals.GamemodeId),placeId=game.PlaceId}
end
state.setOption = function(id, value)
    if id == "blackOverlay" or id == "disable3D" then id = "blackScreen" end
    local ok, message = settings:set(id, value, catalogs)
    if not ok then error(message) end
    if id == "blackScreen" then updateView(true) end
    if id == "questTasks" and not value then settings.values.questFeed=false end
    if id == "farm" then applyFarmToggle(settings.values.farm) end
    if id == "zoneQueue" then target=nil; zones:reset() end
    if id=="targetingMode" or id=="enemyCategory" or id=="biggerGroupsFirst" then target=nil end
    if connected[id] then rewards:reset() end
    if settings.fields[id].kind=="Toggle" or id=="bossChoice" then controllers:reset(); gameActions.failures=0 end
    sync()
end
state.start = function() state.setOption("farm", true) end
state.stop = stop
-- Native Settings actions share the dashboard's cleanup and profile guards.
local getConfig, loadConfig = ui.GetConfig, ui.LoadConfig
function ui:GetConfig()
    local profile = HttpService:JSONDecode(getConfig(self))
    profile.__HubAutoExecute = nil
    profile["live.webhookAddress"] = nil
    profile.__ActivityPriority = settings.values.priority
    profile.__RaidCards = settings.values.cards
    profile.__Preferences=table.clone(settings.values)
    profile.__TrackerPosition=tracker:position()
    return HttpService:JSONEncode(profile)
end
function ui:LoadConfig(raw)
    local decodedOk, profile = pcall(HttpService.JSONDecode, HttpService, raw)
    if not decodedOk or type(profile) ~= "table" then return false, "Enter a JSON object" end
    profile.__HubAutoExecute = nil
    stop()
    profile["live.farm"] = false
    for _,id in ipairs(transactionFlags) do profile["live." .. id]=false end
    profile["live.webhookAddress"] = nil
    if profile["live.blackScreen"] == nil and (profile["live.blackOverlay"] ~= nil or profile["live.disable3D"] ~= nil) then
        profile["live.blackScreen"] = profile["live.blackOverlay"] == true or profile["live.disable3D"] == true
    end
    syncing = true
    local ok, message = loadConfig(self, HttpService:JSONEncode(profile))
    if ok then
        local values = type(profile.__Preferences)=="table" and profile.__Preferences or table.clone(settings.values)
        if type(profile.__Preferences)~="table" then
            for id, field in pairs(settings.fields) do
                local value = self:GetFlag("live." .. id)
                if field.catalog then value = map(value, catalogs[field.catalog], true) end
                values[id] = value
            end
        end
        values.priority = profile.__ActivityPriority or values.priority
        values.cards = profile.__RaidCards or values.cards
        values.farm = false
        for _,id in ipairs(transactionFlags) do values[id]=false end
        settings:restore(values, catalogs, cardIds())
        rewards:reset()
    end
    sync()
    if ok then tracker:setPosition(profile.__TrackerPosition) end
    return ok, message
end
function ui:Unload() state.unload() end
ui.SkipAutoLoad=environment.NightfallHubStarting==true
local settingsTab = ui:CreateSettingsPage(window)
do
    local queue = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
    local startup = bundled.AutoExecute().new(game.GameId, queue, bundled.loader)
    local section = settingsTab:Section({ Name = "Startup", Side = 2 })
    local toggle
    toggle = section:Toggle({
        Name = "Auto Execute", Flag = "__HubAutoExecute", Default = startup.enabled,
        Tooltip = "Reopen Nightfall Hub after teleports within Anime Champions X. Defaults on each launch.",
        Callback = function(value)
            if value and not startup.available then
                if toggle then toggle:Set(false) end
                notify("Auto Execute requires teleport queue support.")
                return
            end
            startup.enabled = value
        end,
    })
    local cfg={AutoReconnect=startup.available,ReconnectDelay=10,MaxReconnectAttempts=5}
    local enabled=section:Toggle({
        Name="Auto Reconnect",Flag="__HubReconnect",Default=cfg.AutoReconnect,
        Tooltip="Rejoin on connection loss or timeout. Requires Auto Execute.",
        Callback=function(value) cfg.AutoReconnect=value end,
    })
    local delayControl=section:Slider({Name="Reconnect delay (seconds)",Flag="__HubReconnectDelay",
        Min=1,Max=120,Decimals=1,Default=10,Callback=function(value) cfg.ReconnectDelay=value end})
    local attempts=section:Slider({Name="Max reconnect attempts",Flag="__HubReconnectTries",
        Min=1,Max=10,Decimals=1,Default=5,Callback=function(value) cfg.MaxReconnectAttempts=value end})
    function state.resumeConnection(raw)
        local saved=HttpService:JSONDecode(raw)
        enabled:Set(saved.config.AutoReconnect)
        delayControl:Set(saved.config.ReconnectDelay)
        attempts:Set(saved.config.MaxReconnectAttempts)
        if not saved.values then return end
        gameActions.summonSpent=saved.summonSpent or 0
        settings.fields.pulls.max=LiveGame.pullCapacity(saved.values.banner)
        settings:restore(saved.values,catalogs,cardIds())
        if saved.zones then zones:restore(saved.zones) end
        if saved.position then tracker:setPosition(saved.position) end
        if settings.values.farm then applyFarmToggle(true) end
        sync()
        if saved.rejoining then notify("Reconnected to Anime Champions X.") end
    end
    local function depart(rejoining)
        if state.destroyed or not startup.enabled or startup.queued then return startup.queued end
        local saved=bundled.AutoExecute().snapshot(settings.values,cfg,gameActions.summonSpent)
        saved.rejoining=rejoining
        saved.zones=zones:snapshot()
        saved.position=tracker:position()
        local resume=string.format([[
local reopened=getgenv().AnimeChampionsDashboard
if reopened and reopened.resumeConnection then reopened.resumeConnection(%q) end
]],HttpService:JSONEncode(saved))
        local message=startup:depart(resume)
        if message then notify(message) end
        return startup.queued
    end
    if startup.available then
        state.reconnect=bundled.Reconnect().watch(cfg,player,function() return depart(true) end,function() return startup.enabled end)
        state.teleportConnection = player.OnTeleport:Connect(function(phase)
            if state.destroyed then return end
            if phase == Enum.TeleportState.Failed then startup.queued = false end
            if phase == Enum.TeleportState.Started or phase == Enum.TeleportState.InProgress then
                depart(false)
            end
        end)
    end
end
notify("Loaded. Choose a targeting mode and enable Auto Farm. Enemy selection is optional.")
~~~~
