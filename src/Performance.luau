local Performance={}

function Performance.new(config,services,api,saved)
    local self={stopped=false,changes=setmetatable({},{__mode="k"}),connections={}}
    local safe=api.safeMode==true
    local canSetFPS = (not safe or api.allowFPS == true) and config.FPSCap > 0
    local clock=api.clock or os.clock
    local batchSize=safe and 48 or 160
    local capacity=safe and 256 or 512
    local pending,pendingSet={},{}
    local head,tail,count=1,1,0
    local roots=config.BoostFPS and {services.world,services.lighting} or {}
    local rootIndex,stack=1,{}
    local effects={ParticleEmitter=true,Trail=true,Beam=true,Smoke=true,Fire=true,Sparkles=true}
    local function relevant(object)
        return effects[object.ClassName] or object:IsA("PostEffect") or object:IsA("Light")
            or (not safe and object:IsA("BasePart")) or object:IsA("Decal") or object:IsA("Texture")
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
            if not safe and object:IsA("MeshPart") then change(object,"RenderFidelity",api.meshPerformance) end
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
        if api.quality and not safe then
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
        local deadline=clock()+(safe and 0.001 or 0.002)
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
