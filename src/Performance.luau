local Performance={}

function Performance.new(config,services,api,saved)
    local self={stopped=false,changes=setmetatable({},{__mode="k"}),connections={}}
    local safe=api.safeMode==true
    local canSetFPS = (not safe or api.allowFPS == true) and config.FPSCap > 0
    local clock=api.clock or os.clock
    local batchSize=safe and 16 or 48
    local capacity=safe and 256 or 512
    local pending,pendingSet={},{}
    local head,tail,count=1,1,0
    local roots=config.BoostFPS and {services.world,services.lighting} or {}
    local rootIndex,stack=1,{}
    local effects={ParticleEmitter=true,Trail=true,Beam=true,Smoke=true,Fire=true,Sparkles=true}
    local function relevant(object)
        return effects[object.ClassName] or object:IsA("PostEffect") or object:IsA("Light") or not safe and object:IsA("BasePart")
    end
    local function enqueue(object)
        if self.stopped or count>=capacity or pendingSet[object] or not relevant(object) then return end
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
        if not ok or original==value then return end
        local properties=self.changes[object]
        if properties and properties[property] then return end
        if pcall(function()object[property]=value end) then
            properties=properties or {};self.changes[object]=properties
            properties[property]={original=original,applied=value}
        end
    end
    function self:apply(object)
        if self.stopped or not config.BoostFPS or not object.Parent then return end
        if not safe and object:IsA("BasePart") then change(object,"CastShadow",false) end
        if not safe and object:IsA("MeshPart") then change(object,"RenderFidelity",api.meshPerformance) end
        if object:IsA("ParticleEmitter") then
            change(object,"Enabled",false)
            if not safe then
                change(object,"Transparency",api.hiddenParticles)
                pcall(function()object:Clear()end)
            end
        elseif object:IsA("Trail") or object:IsA("Beam") or object:IsA("Smoke") or object:IsA("Fire") or object:IsA("Sparkles") or object:IsA("PostEffect") then
            change(object,"Enabled",false)
        elseif object:IsA("Light") then change(object,"Shadows",false) end
    end
    if config.BoostFPS then
        change(services.lighting,"GlobalShadows",false)
        for _,root in ipairs({services.world,services.lighting})do
            table.insert(self.connections,root.DescendantAdded:Connect(enqueue))
        end
    end
    function self:step()
        if self.stopped then return 0 end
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
                    if property=="Transparency" or object[property]==values.applied then object[property]=values.original end
                end)
            end
            restored+=1
            if restored%32==0 and api.pause then api.pause() end
        end
        table.clear(self.changes)
        if self.appliedFPS and type(api.setFPS)=="function" then
            local ok,current=false,nil
            if type(api.getFPS)=="function" then ok,current=pcall(api.getFPS)end
            if not ok or type(current) ~= "number" or current == self.appliedFPS then
                pcall(api.setFPS, self.originalFPS or 0)
            end
        end
    end
    return self
end

return Performance
