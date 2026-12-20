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
