local R=require("../src/Reconnect")
local c={AutoReconnect=true,ReconnectDelay=10,MaxReconnectAttempts=2}
R.validate(c)
for _,key in {"ReconnectDelay","MaxReconnectAttempts"} do
    for _,bad in {0,-1,1.2,121} do
        local invalid=table.clone(c)
        invalid[key]=bad
        assert(not pcall(R.validate,invalid))
    end
end
local calls,prepares=0,0
local function prepare() prepares+=1 return true end
local function travel(place) assert(place==78266264678775) calls+=1 end
local r=R.controller(c,prepare,travel)
for _,code in {0,264,267,268,273,279,999} do
    r:step(0,code)
    r:step(15,code)
    assert(not r.due and calls==0)
end
r:step(16,277)
r:step(25,277)
assert(calls==0)
r:step(26,277)
r:step(40,277)
assert(calls==1 and prepares==1)
r:phase("Failed",41)
r:step(50,277)
assert(calls==1)
r:step(51,277)
r:phase("Failed",52)
r:step(100,277)
assert(calls==2 and prepares==2 and r.status=="Retry limit reached")
local a=R.controller(c,prepare,travel)
a:phase("Started",0)
a:step(2,266)
assert(not a.due)
a:phase("Failed",4)
a:step(5,266)
a:step(6,267)
assert(not a.due)
a:step(10,266)
c.AutoReconnect=false
a:step(21,266)
assert(calls==2)
c.AutoReconnect=true
a:step(22,266)
a:step(32,266)
assert(calls==3)
a.closed=true
a:step(99,266)
assert(calls==3)
local blocked=R.controller(c,function() return false end,travel)
blocked:step(1,277)
blocked:step(11,277)
assert(blocked.status=="Resume unavailable" and calls==3)
local failed=R.controller(c,prepare,function() error("offline") end)
failed:step(1,277)
failed:step(11,277)
failed:step(21,277)
assert(failed.attempts==2 and not failed.busy)
local label={Text="Lost connection (Error Code: 277)",IsA=function(_,class) return class=="TextLabel" end}
local function child(name,value)
    return {FindFirstChild=function(_,key) if key==name then return value end end}
end
local prompt=child("ErrorMessage",label)
prompt.Visible=true
local overlay=child("promptOverlay",child("ErrorPrompt",prompt))
overlay.Enabled=true
local core=child("RobloxPromptGui",overlay)
local gui={GetErrorCode=function() error("unavailable") end}
assert(R.errorCode(gui,core)==277)
prompt.Visible=false
assert(R.errorCode(gui,core)==nil)
prompt.Visible=true
label.Text="Kicked (Error Code: 267)"
assert(not R.allowed(R.errorCode(gui,core)))
gui.GetErrorCode=function() return {Value=266} end
assert(R.errorCode(gui,core)==266)
local stalled=R.controller(c,prepare,travel)
stalled:step(0,277)
stalled:step(10,277)
stalled:phase("InProgress",11)
stalled:step(55,277)
assert(stalled.attempts==1)
stalled:step(56,277)
assert(stalled.attempts==2)
