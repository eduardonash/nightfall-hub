local Http=game:GetService("HttpService")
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
    function self:setAddress(value)
        local address = Webhook.normalizeAddress(value)
        if self.address == address then return end
        self.address = address
        table.clear(self.queue)
        self.message = address and "Webhook ready" or "Enter a valid Discord webhook URL"
    end
    function self:enqueue(kind,data,key,manual)
        local v=settings.values
        if not manual and (not v.webhook or kind=="run" and not v.runResults or kind=="summon" and not v.rareSummons or kind=="stats" and not v.statsWebhook) then return end
        if self.seen[key] or #self.queue>=30 then return end
        if not self.address then self.message="Enter a valid Discord webhook URL"; return end
        if type(send)~="function" then self.message="Executor HTTP requests unavailable"; return end
        if kind=="summon" and not manual then
            local Characters=require(game.ReplicatedStorage.Shared.CharacterDefs)
            local eligible=false
            for _,champion in ipairs(data) do
                if champion.id and table.find(v.summonRarities,Characters.get(champion.id).rarity) then eligible=true end
            end
            if not eligible then return end
        end
        self.seen[key]=true
        table.insert(self.queue,{kind=kind,data=data,attempts=0,manual=manual})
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
        local body=Http:JSONEncode(event.data):sub(1,1600)
        if event.kind=="stats" then
            local elapsed=math.floor(event.data.elapsedSeconds or 0)
            local lines={string.format("Session %02d:%02d:%02d",elapsed//3600,elapsed//60%60,elapsed%60)}
            for index,resource in ipairs(event.data.resources or {}) do
                if index>18 then table.insert(lines,"Additional resources are visible in the stats panel."); break end
                table.insert(lines,string.format("%s · %.0f balance · +%.0f earned · ~%.0f earned/hr",resource.name or resource.id,resource.balance,resource.earned,resource.perHour))
            end
            body=table.concat(lines,"\n"):sub(1,1800)
        end
        local content=prefix.."Anime Champions X · "..event.kind.."\n"..body
        local destination=self.address
        self.busy=true
        task.spawn(function()
            if state.destroyed then return end
            local ok,response=pcall(send,{Url=destination,Method="POST",Headers={["Content-Type"]="application/json"},Body=Http:JSONEncode({content=content,allowed_mentions=mentions})})
            if state.destroyed then return end
            self.busy=false
            if self.address ~= destination then return end
            local status = ok and type(response) == "table" and tonumber(response.StatusCode)
            if status and status>=200 and status<300 then self.message="Webhook delivered"; self.nextAt=os.clock()+1; return end
            event.attempts+=1
            if (not status or status==429 or status>=500) and event.attempts<3 then
                local delay=2^event.attempts
                if status==429 then
                    local decoded,body=pcall(Http.JSONDecode,Http,response.Body or "")
                    if decoded and type(body.retry_after)=="number" then delay=math.clamp(body.retry_after,1,300) end
                end
                self.nextAt=os.clock()+delay
                table.insert(self.queue,1,event)
                self.message="Webhook retry queued"
            else self.message="Webhook failed · "..tostring(status or "request error") end
        end)
    end
    return self
end
return Webhook
