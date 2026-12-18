local Policy = {}

function Policy.canFeed(v, uid, equipped, fruit)
    return v ~= nil and v.questTasks == true and v.questFeed == true
        and uid ~= nil and uid ~= "" and uid == v.questChampion
        and table.find(equipped, uid) ~= nil
        and type(v.questFruits) == "table" and table.find(v.questFruits, fruit) ~= nil
end

function Policy.feedOnce(v, uid, equipped, fruit, disarm, send)
    if not Policy.canFeed(v, uid, equipped, fruit) then return false, "Cancelled" end
    -- A lost response may still mean the server consumed the fruit.
    disarm()
    return send(uid, {[fruit]=1})
end

function Policy.canEquip(v)
    return v ~= nil and v.questTasks == true and v.questEquip == true
end

function Policy.collect(v)
    return v ~= nil and v.questTasks == true and v.questCollect == true
end

return Policy
