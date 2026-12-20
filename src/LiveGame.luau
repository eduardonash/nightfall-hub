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
                    return state.withSlot(v.summonTeamSlot,false,function()
                        local current=settings.values
                        if current.banner~=selected or (selected=="holiday" and current.holidayCurrency~=currency) then
                            return false,"Summon selection changed"
                        end
                        local fresh, why = self:summonPlan(settings.values,Game.read("Items") or {})
                        if not fresh then return false, why end
                        return fresh()
                    end)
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
