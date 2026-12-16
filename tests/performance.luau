local Performance=require("../src/Performance")
local function signal()
    local self={listeners={}}
    function self:Connect(fn)
        local entry={fn=fn,active=true};table.insert(self.listeners,entry)
        return {Disconnect=function()entry.active=false end}
    end
    function self:fire(object)for _,entry in ipairs(self.listeners)do if entry.active then entry.fn(object)end end end
    return self
end
local reads=0
local function object(class,properties)
    local self=properties or {}
    self.ClassName=class
    self.Parent=true
    self.children={}
    function self:IsA(name)return class==name or class=="MeshPart" and name=="BasePart" end
    function self:GetChildren()reads+=1;return table.clone(self.children)end
    function self:Clear()self.cleared=true end
    function self:Destroy()error("Performance mode must not destroy instances")end
    function self:QueryDescendants()error("Startup must not request a full descendant scan")end
    return self
end
local mesh=object("MeshPart",{CastShadow=true,RenderFidelity="Precise",CanCollide=true,MeshId="asset",Transparency=0})
local particle=object("ParticleEmitter",{Enabled=true,Transparency="original"})
local post=object("PostEffect",{Enabled=true})
local ui=object("TextLabel",{Visible=true})
local world=object("Workspace",{DescendantAdded=signal()})
world.children={mesh,particle,ui}
local lighting=object("Lighting",{GlobalShadows=true,DescendantAdded=signal()})
lighting.children={post}
local cap=144
local api={getFPS=function()return cap end,setFPS=function(value)cap=value end,meshPerformance="Performance",hiddenParticles="hidden",clock=function()return 0 end,
    defer=function()error("Spawn work must not create individual deferred tasks")end}
local function drain(mode)
    for _=1,1000 do if mode:step()==0 then return end end
    error("Optimization queue did not drain")
end
local settings={BoostFPS=true,FPSCap=30}
api.smooth="SmoothPlastic"
local quality={QualityLevel="Auto"}
api.quality=function()return quality,"Low" end
local terrain={WaterWaveSize=1,WaterWaveSpeed=5,WaterReflectance=0.5,WaterTransparency=0.6}
lighting.FogEnd=400
mesh.Material="Metal"
mesh.Reflectance=0.5
local mode=Performance.new(settings,{world=world,lighting=lighting,terrain=terrain},api)
assert(reads==0 and mesh.RenderFidelity=="Precise" and particle.Enabled,"Startup work must be incremental")
assert(cap==30 and mode:checkpoint().originalFPS==144)
drain(mode)
assert(mesh.RenderFidelity=="Performance" and not mesh.CastShadow)
assert(mesh.CanCollide and mesh.MeshId=="asset" and mesh.Transparency==0 and ui.Visible)
assert(not particle.Enabled and particle.Transparency=="original" and not particle.cleared)
assert(mesh.Material=="SmoothPlastic" and mesh.Reflectance==0 and terrain.WaterWaveSize==0)
assert(quality.QualityLevel=="Low" and lighting.FogEnd>400)
local atmosphere=object("Atmosphere",{Density=0.4,Glare=1,Haze=2})
local decal=object("Decal",{Transparency=0.1})
local explosion=object("Explosion",{Visible=true})
lighting.DescendantAdded:fire(atmosphere)
world.DescendantAdded:fire(decal)
world.DescendantAdded:fire(explosion)
drain(mode)
assert(atmosphere.Density==0 and atmosphere.Haze==0 and decal.Transparency==1 and not explosion.Visible)
decal.Transparency=0.7
assert(not post.Enabled and not lighting.GlobalShadows)
local beam=object("Beam",{Enabled=true})
world.DescendantAdded:fire(beam)
assert(beam.Enabled,"Spawned objects must wait for a bounded step")
mode:step()
assert(not beam.Enabled)
mode:destroy()
assert(mesh.Material=="Metal" and mesh.Reflectance==0.5 and quality.QualityLevel=="Auto")
assert(terrain.WaterWaveSize==1 and terrain.WaterTransparency==0.6 and lighting.FogEnd==400)
assert(atmosphere.Density==0.4 and explosion.Visible and decal.Transparency==0.7)
assert(cap==144 and lighting.GlobalShadows and mesh.CastShadow and mesh.RenderFidelity=="Precise")
assert(particle.Enabled and particle.Transparency=="original" and beam.Enabled and post.Enabled)
local later=object("Beam",{Enabled=true})
world.DescendantAdded:fire(later)
assert(later.Enabled and mode:step()==0)
local unchanged=Performance.new({BoostFPS=false,FPSCap=0},{world=world,lighting=lighting},api)
assert(cap==144 and lighting.GlobalShadows and unchanged:step()==0)
unchanged:destroy()
local changed=Performance.new(settings,{world=world,lighting=lighting},api)
cap=75
changed:destroy()
assert(cap==75)
local resumed=Performance.new(settings,{world=world,lighting=lighting},api,{originalFPS=144})
resumed:destroy()
assert(cap==144)
local missing=Performance.new({BoostFPS=false,FPSCap=30},{world=world,lighting=lighting},{})
assert(missing.warning=="Executor FPS cap unavailable")
missing:destroy()

particle.cleared=false
local hookCalls,pauses=0,0
local touchAPI=table.clone(api)
touchAPI.touch=true
touchAPI.getFPS=function()hookCalls+=1;return cap end
touchAPI.setFPS=function(value)hookCalls+=1;cap=value end
touchAPI.pause=function()pauses+=1 end
local mobile=Performance.new(settings,{world=world,lighting=lighting},touchAPI)
local burst={}
for index=1,2000 do
    burst[index]=object("Beam",{Enabled=true})
    world.DescendantAdded:fire(burst[index])
end
assert(mobile:pendingCount()==256,"Spawn backlog must stay bounded")
world.DescendantAdded:fire(burst[1])
assert(mobile:pendingCount()==256,"Duplicate events must not expand the queue")
assert(mobile:step()==48,"Mobile work must stay within the batch limit")
drain(mobile)
assert(hookCalls>0 and mobile.appliedFPS==30 and cap==30)
assert(mesh.RenderFidelity=="Performance" and not mesh.CastShadow and mesh.Material=="SmoothPlastic" and quality.QualityLevel=="Low")
assert(not particle.Enabled and particle.Transparency=="original" and not particle.cleared,"Mobile mode must avoid particle clearing and transparency rewrites")
local detached=object("Beam",{Enabled=true})
world.DescendantAdded:fire(detached)
detached.Parent=nil
mobile:step()
assert(detached.Enabled,"Detached objects must be skipped")
mobile:destroy()
assert(pauses>0 and mobile:pendingCount()==0 and cap==144,"Cleanup must batch restoration and release queued work")
assert(particle.Enabled and post.Enabled and lighting.GlobalShadows)

assert(mesh.RenderFidelity=="Precise" and mesh.CastShadow and mesh.Material=="Metal" and quality.QualityLevel=="Auto")
touchAPI.quality=function() error("unsupported quality") end
local ticks=0
touchAPI.clock=function()ticks+=0.0006;return ticks end
local timed=Performance.new(settings,{world=world,lighting=lighting},touchAPI)
assert(timed:step()==1,"The time budget must stop a batch before its object limit")
drain(timed)
assert(mesh.Material=="SmoothPlastic" and not particle.Enabled and cap==30)
timed:destroy()
local scene=object("Workspace",{DescendantAdded=signal()})
local character=object("Model")
local chest=object("Model")
character.Parent=scene
chest.Parent=scene
function chest:HasTag(name) return name=="Chest" end
local players={GetPlayerFromCharacter=function(_,model) return model==character end}
local protected=Performance.new(settings,{world=scene,lighting=object("Lighting",{DescendantAdded=signal()}),players=players},touchAPI)
local face=object("Decal",{Transparency=0})
face.Parent=character
local marker=object("Beam",{Enabled=true})
marker.Parent=chest
protected:apply(face)
protected:apply(marker)
assert(face.Transparency==0 and marker.Enabled)
protected:destroy()

touchAPI.clock=function()return 0 end
local overflow=Performance.new(settings,{world=scene,lighting=lighting},touchAPI)
drain(overflow)
for i=1,600 do
    local effect=object("Beam",{Enabled=true})
    table.insert(scene.children,effect)
    scene.DescendantAdded:fire(effect)
end
assert(overflow:pendingCount()==256)
drain(overflow)
assert(not scene.children[600].Enabled,"A burst must trigger a catch-up pass")
overflow:destroy()
assert(scene.children[600].Enabled)
print("Incremental optimization, bounded spawn work, mobile graphics parity, time budgets and restoration checks passed")

local optIn=table.clone(api)
optIn.touch=true
local limited=Performance.new({BoostFPS=false,FPSCap=45},{world=world,lighting=lighting},optIn)
assert(cap==45 and limited.appliedFPS==45 and lighting.GlobalShadows)
limited:destroy()
assert(cap==144)
optIn.setFPS=function()return false end
local denied=Performance.new({BoostFPS=false,FPSCap=45},{world=world,lighting=lighting},optIn)
assert(not denied.appliedFPS and denied.warning=="Executor refused the FPS limit")
denied:destroy()
print("Hub mobile opt-in cap, independent FPS limit and refusal handling passed")
