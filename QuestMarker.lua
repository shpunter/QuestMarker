local addon = CreateFrame("Frame")
addon:RegisterEvent("PLAYER_TARGET_CHANGED")

-- This client (16001) hands addons "secret" values for hostile units in
-- combat and inside instances: unit names, tooltip text, some booleans.
-- Reading or comparing a secret value throws a Lua error, so every unit
-- read below is checked with issecretvalue first, and the whole check runs
-- under pcall as a last line of defence.
local function IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

local function CheckTargetInner()
    if not UnitExists("target") then return end

    local isDead = UnitIsDead("target")
    local canAttack = UnitCanAttack("player", "target")
    if IsSecret(isDead) or IsSecret(canAttack) then return end
    if isDead or not canAttack then return end

    local targetName = UnitName("target")
    if IsSecret(targetName) or type(targetName) ~= "string" then return end

    local isNeeded = false

    -- Method 1: Check Tooltip text safely
    if C_TooltipInfo and C_TooltipInfo.GetUnit then
        local data = C_TooltipInfo.GetUnit("target")
        if data and data.lines and not IsSecret(data.lines) then
            for _, line in ipairs(data.lines) do
                local text = line.leftText
                if text and not IsSecret(text) and type(text) == "string" and text:find("/") then
                    -- Extract current and required counts (e.g., "5/10" -> cur=5, req=10)
                    local cur, req = text:match("(%d+)%s*/%s*(%d+)")
                    if cur and req then
                        if tonumber(cur) < tonumber(req) then
                            isNeeded = true
                            break
                        end
                    elseif not text:lower():find("complete") then
                        -- If it doesn't have standard numbers but is tracked and not marked complete
                        isNeeded = true
                        break
                    end
                end
            end
        end
    end

    -- Method 2: Check active quest log objectives
    if not isNeeded then
        local numQuests = (C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries()) or (GetNumQuestLogEntries and GetNumQuestLogEntries()) or 0
        for i = 1, numQuests do
            local qInfo = C_QuestLog.GetInfo and C_QuestLog.GetInfo(i)
            local qID = qInfo and qInfo.questID
            if qID and not qInfo.isHeader then
                -- Check if the whole quest is complete
                local questComplete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(qID)
                if not questComplete then
                    local objs = C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(qID)
                    if objs then
                        for _, obj in ipairs(objs) do
                            if obj.text and not IsSecret(obj.text) and obj.text:lower():find(targetName:lower(), 1, true) then
                                -- Check if this specific objective is already done
                                if not obj.finished then
                                    local cur, req = obj.text:match("(%d+)%s*/%s*(%d+)")
                                    if not cur or (tonumber(cur) < tonumber(req)) then
                                        isNeeded = true
                                        break
                                    end
                                end
                            end
                        end
                    end
                end
            end
            if isNeeded then break end
        end
    end

    -- Play chime and print only if the mob is still needed
    if isNeeded then
        PlaySound(8959, "Master")
        print("|cff00ff00[Quest Mob Needed]|r " .. targetName)
    end
end

local function CheckTarget()
    pcall(CheckTargetInner)
end

addon:SetScript("OnEvent", function()
    C_Timer.After(0.05, CheckTarget)
end)
