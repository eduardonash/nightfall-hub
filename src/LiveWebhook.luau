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
