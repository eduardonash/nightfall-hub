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
