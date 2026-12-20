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
