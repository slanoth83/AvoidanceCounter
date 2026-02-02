-- =============================================================
-- AVOIDANCE MASTER - FINAL VOMIT MODE (ATH CHANNEL SELECT)
-- =============================================================

-- SAVED VARIABLES
if not AvoidanceDB then AvoidanceDB = { minimapPos = 45, channel = "SAY" } end
if not AvoidanceHistoryDB then AvoidanceHistoryDB = {} end

-- ATH (All Time High) Database
if not AvoidanceATH_DB then 
    AvoidanceATH_DB = {
        maxDodgeStreak = 0, maxParryStreak = 0, maxMissStreak = 0,
        maxBlockStreak = 0, maxTotalStreak = 0, maxHitsTaken = 0, longestFight = 0
    }
end

-- Varmistetaan oletuskanava
if not AvoidanceDB.channel then AvoidanceDB.channel = "SAY" end

-- =============================================================
-- WINDOW SETTINGS
-- =============================================================
local frame = CreateFrame("Frame", "AvoidanceUI", UIParent)
frame:SetSize(240, 280)
frame:SetPoint("CENTER")
frame:SetClampedToScreen(true)

frame:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8", 
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", 
    tile = false, tileSize = 0, edgeSize = 16, 
    insets = { left = 4, right = 4, top = 4, bottom = 4 }
})
frame:SetBackdropColor(0, 0, 0, 0.9)
frame:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)

frame:EnableMouse(true)
frame:SetMovable(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

-- UI: Header
local titleHeader = frame:CreateTexture(nil, "ARTWORK")
titleHeader:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
titleHeader:SetWidth(280)
titleHeader:SetHeight(64)
titleHeader:SetPoint("TOP", 0, 12)

local titleText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
titleText:SetPoint("TOP", titleHeader, "TOP", 0, -14)
titleText:SetText("Avoidance Master")

-- CLOSE BUTTON (X)
local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
closeBtn:SetScript("OnClick", function()
    frame:Hide()
end)

local statText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
statText:SetPoint("TOPLEFT", 15, -40)
statText:SetJustifyH("LEFT")
statText:SetSpacing(4)
statText:SetText("Waiting for combat...")

-- 2. LOGIC VARIABLES
local bit_band = bit.band
local COMBATLOG_OBJECT_AFFILIATION_MINE = 0x00000001
local COMBATLOG_OBJECT_TYPE_PLAYER      = 0x00000400

local stats = { 
    dodge = 0, parry = 0, miss = 0, block = 0, hits = 0, total = 0,
    dS = 0, pS = 0, mS = 0, bS = 0, aS = 0,
    maxDS = 0, maxPS = 0, maxMS = 0, maxBS = 0, maxAS = 0,
    startTime = 0, endTime = 0, duration = 0
}

local sessionHistory = {} 
local viewIndex = 0 
local isViewRecords = false 

-- Helper: Time Format
local function FormatDuration(seconds)
    if not seconds then return "00:00" end
    local m = math.floor(seconds / 60)
    local s = math.floor(seconds % 60)
    return string.format("%02d:%02d", m, s)
end

-- =============================================================
-- RECORD CHECKING
-- =============================================================
local function CheckRecords(currentStats)
    local db = AvoidanceATH_DB
    if currentStats.maxDS > db.maxDodgeStreak then db.maxDodgeStreak = currentStats.maxDS end
    if currentStats.maxPS > db.maxParryStreak then db.maxParryStreak = currentStats.maxPS end
    if currentStats.maxMS > db.maxMissStreak  then db.maxMissStreak  = currentStats.maxMS end
    if currentStats.maxBS > db.maxBlockStreak then db.maxBlockStreak = currentStats.maxBS end
    if currentStats.maxAS > db.maxTotalStreak then db.maxTotalStreak = currentStats.maxAS end
    if currentStats.hits  > db.maxHitsTaken   then db.maxHitsTaken   = currentStats.hits  end
    
    if currentStats.duration and currentStats.duration > db.longestFight then 
        db.longestFight = currentStats.duration 
    end
end

-- =============================================================
-- DISPLAY UPDATE
-- =============================================================
local function UpdateDisplay()
    -- VIEW 1: RECORDS PAGE
    if isViewRecords then
        local db = AvoidanceATH_DB
        statText:SetText(string.format(
            "|cffffd100ALL TIME RECORDS|r\n\n" ..
            "Max Dodge Streak: |cff00ff00%d|r\n" ..
            "Max Parry Streak: |cff00ff00%d|r\n" ..
            "Max Miss Streak:  |cff00ff00%d|r\n" ..
            "Max Block Streak: |cff00ff00%d|r\n" ..
            "----------------------------\n" ..
            "Longest Avoid Streak: |cff55ccff%d|r\n" ..
            "Most Hits Taken:      |cffff0000%d|r\n" ..
            "Longest Fight:        |cffffffff%s|r\n\n" ..
            "|cff888888(Saved permanently)|r",
            db.maxDodgeStreak,
            db.maxParryStreak,
            db.maxMissStreak,
            db.maxBlockStreak,
            db.maxTotalStreak,
            db.maxHitsTaken,
            FormatDuration(db.longestFight)
        ))
        return
    end

    -- VIEW 2: LIVE / HISTORY
    local data = (viewIndex == 0) and stats or sessionHistory[viewIndex]
    local headerText = (viewIndex == 0) and "|cff00ff00LIVE DATA|r" or string.format("|cffaaaaaaHISTORY (%d/%d)|r", viewIndex, #sessionHistory)
    
    if viewIndex == 0 and data.startTime > 0 then
        data.duration = GetTime() - data.startTime
    end

    if not data or data.total == 0 then 
        statText:SetText(headerText .. "\n\n|cff888888No recorded hits.|r")
        return 
    end
    
    local function perc(val) return (val / data.total) * 100 end
    local avoidCount = data.dodge + data.parry + data.miss + data.block
    local realAvoid = (avoidCount / data.total) * 100
    
    statText:SetText(string.format(
        "%s\n" ..
        "Duration: |cffffffff%s|r\n" ..
        "Total Hits: |cffffffff%d|r\n" ..
        "--------------------------------------\n" ..
        "Dodge:   |cff00ff00%.1f%%|r  (Streak: %d | Max: %d)\n" ..
        "Parry:   |cff00ff00%.1f%%|r  (Streak: %d | Max: %d)\n" ..
        "Miss:    |cff00ff00%.1f%%|r  (Streak: %d | Max: %d)\n" ..
        "Block:   |cff00ff00%.1f%%|r  (Streak: %d | Max: %d)\n" ..
        "--------------------------------------\n" ..
        "Hits Taken:  |cffff0000%d|r\n" ..
        "Avoidance:   |cff00ffff%.1f%%|r\n" ..
        "Streak (Total): |cff55ccff%d|r (Record: %d)",
        headerText,
        FormatDuration(data.duration),
        data.total,
        perc(data.dodge), data.dS, data.maxDS,
        perc(data.parry), data.pS, data.maxPS,
        perc(data.miss), data.mS, data.maxMS,
        perc(data.block), data.bS, data.maxBS,
        data.hits,
        realAvoid,
        data.aS, data.maxAS
    ))
end

local function SaveFight()
    if stats.total > 0 then
        local entry = {}
        for k,v in pairs(stats) do entry[k] = v end
        if stats.endTime > 0 and stats.startTime > 0 then
            entry.duration = stats.endTime - stats.startTime
        end
        
        CheckRecords(entry)
        
        table.insert(sessionHistory, 1, entry)
        if #sessionHistory > 5 then table.remove(sessionHistory, 6) end

        local logEntry = string.format(
            "[%s] Duration: %s | Total: %d | Avoid: %.1f%% | Hits: %d",
            date("%Y-%m-%d %H:%M:%S"), FormatDuration(entry.duration), entry.total,
            ((entry.dodge + entry.parry + entry.miss + entry.block) / entry.total * 100),
            entry.hits
        )
        table.insert(AvoidanceHistoryDB, 1, logEntry)
        if #AvoidanceHistoryDB > 50 then table.remove(AvoidanceHistoryDB, 51) end
    end
end

-- =============================================================
-- BUTTONS & CONTROLS
-- =============================================================
local controls = CreateFrame("Frame", nil, frame)
controls:SetSize(240, 40)
controls:SetPoint("BOTTOM", 0, 0)

-- ATH Buttons (Hidden by default)
local athReportBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
athReportBtn:SetSize(60, 22)
athReportBtn:SetPoint("BOTTOMLEFT", 10, 10)
athReportBtn:SetText("Report")
athReportBtn:Hide()

local athChannelBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
athChannelBtn:SetSize(60, 22)
athChannelBtn:SetPoint("BOTTOMLEFT", 72, 10) -- Sijainti Raportti-napin vieressä
athChannelBtn:SetText(AvoidanceDB.channel)
athChannelBtn:Hide()

local channelBtn -- Forward declaration for sync

local function ToggleControls(show)
    if show then 
        controls:Show() 
        athReportBtn:Hide()
        athChannelBtn:Hide()
    else 
        controls:Hide() 
        athReportBtn:Show()
        athChannelBtn:Show()
        athChannelBtn:SetText(AvoidanceDB.channel) -- Sync text when showing
    end
end

-- SHARED FUNCTION: Cycle Channels
local function CycleChannel()
    local c = AvoidanceDB.channel
    if c == "SAY" then return "PARTY"
    elseif c == "PARTY" then return "RAID"
    elseif c == "RAID" then return "GUILD"
    elseif c == "GUILD" then return "SAY"
    else return "SAY" end
end

-- Previous/Next Buttons (Main View)
local prevBtn = CreateFrame("Button", nil, controls, "UIPanelButtonTemplate")
prevBtn:SetSize(25, 22)
prevBtn:SetPoint("BOTTOMLEFT", 10, 10)
prevBtn:SetText("<")
prevBtn:SetScript("OnClick", function() if viewIndex < #sessionHistory then viewIndex = viewIndex + 1 UpdateDisplay() end end)

local nextBtn = CreateFrame("Button", nil, controls, "UIPanelButtonTemplate")
nextBtn:SetSize(25, 22)
nextBtn:SetPoint("BOTTOMLEFT", 38, 10)
nextBtn:SetText(">")
nextBtn:SetScript("OnClick", function() if viewIndex > 0 then viewIndex = viewIndex - 1 UpdateDisplay() end end)

-- MAIN CHANNEL BUTTON
channelBtn = CreateFrame("Button", nil, controls, "UIPanelButtonTemplate")
channelBtn:SetSize(60, 22)
channelBtn:SetPoint("BOTTOMLEFT", 68, 10)
channelBtn:SetText(AvoidanceDB.channel)
channelBtn:SetScript("OnClick", function()
    AvoidanceDB.channel = CycleChannel()
    channelBtn:SetText(AvoidanceDB.channel)
    athChannelBtn:SetText(AvoidanceDB.channel) -- Sync both
    print("|cff00ff00Avoidance:|r Report Channel set to: " .. AvoidanceDB.channel)
end)

-- ATH CHANNEL BUTTON (The new one)
athChannelBtn:SetScript("OnClick", function()
    AvoidanceDB.channel = CycleChannel()
    channelBtn:SetText(AvoidanceDB.channel) -- Sync both
    athChannelBtn:SetText(AvoidanceDB.channel)
    print("|cff00ff00Avoidance:|r Report Channel set to: " .. AvoidanceDB.channel)
end)

-- REPORT BUTTON (VOMIT MODE)
local reportBtn = CreateFrame("Button", nil, controls, "UIPanelButtonTemplate")
reportBtn:SetSize(50, 22)
reportBtn:SetPoint("BOTTOMLEFT", 130, 10)
reportBtn:SetText("Send")
reportBtn:SetScript("OnClick", function()
    local data = (viewIndex == 0) and stats or sessionHistory[viewIndex]
    if not data or data.total == 0 then print("No data.") return end
    
    local channel = AvoidanceDB.channel
    local function p(val) return (val / data.total) * 100 end
    local avoid = (data.dodge + data.parry + data.miss + data.block) / data.total * 100

    local lines = {
        string.format("Avoidance Master: Report for %s (Duration: %s)", UnitName("player"), FormatDuration(data.duration)),
        string.format("1. Total Avoidance: %.1f%% (Hits Taken: %d)", avoid, data.hits),
        string.format("2. Dodge: %.1f%%", p(data.dodge)),
        string.format("3. Parry: %.1f%%", p(data.parry)),
        string.format("4. Block: %.1f%%", p(data.block)),
        string.format("5. Miss: %.1f%%", p(data.miss))
    }

    print("|cff00ff00[Avoidance Master]|r Sending report to: "..channel.." (Spam Incoming!)")
    for _, line in ipairs(lines) do SendChatMessage(line, channel) end
end)

-- ATH REPORT BUTTON
athReportBtn:SetScript("OnClick", function()
    local db = AvoidanceATH_DB
    local channel = AvoidanceDB.channel

    local lines = {
        "Avoidance Master: All-Time Records",
        string.format("Max Dodge Streak: %d", db.maxDodgeStreak),
        string.format("Max Parry Streak: %d", db.maxParryStreak),
        string.format("Max Block Streak: %d", db.maxBlockStreak),
        string.format("Longest Fight: %s", FormatDuration(db.longestFight))
    }

    print("|cff00ff00[Avoidance Master]|r Sending records to: "..channel.." (Spam Incoming!)")
    for _, line in ipairs(lines) do SendChatMessage(line, channel) end
end)

-- RECORDS BUTTON
local recordsBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
recordsBtn:SetSize(50, 22)
recordsBtn:SetPoint("BOTTOMRIGHT", -10, 10)
recordsBtn:SetText("Rec")
recordsBtn:SetScript("OnClick", function() 
    isViewRecords = not isViewRecords
    if isViewRecords then
        recordsBtn:SetText("Back")
        ToggleControls(false)
    else
        recordsBtn:SetText("Rec")
        ToggleControls(true)
    end
    UpdateDisplay()
end)

-- 3. COMBAT LOG HANDLER
frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("ADDON_LOADED") 

frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local addonName = select(1, ...)
        if addonName == "AvoidanceCounter" then
            if not AvoidanceDB then AvoidanceDB = { minimapPos = 45, channel = "SAY" } end
            -- Varmista että kanava on olemassa jos DB on vanha
            if not AvoidanceDB.channel then AvoidanceDB.channel = "SAY" end
            
            if not AvoidanceHistoryDB then AvoidanceHistoryDB = {} end
            if not AvoidanceATH_DB then 
                AvoidanceATH_DB = { maxDodgeStreak=0, maxParryStreak=0, maxMissStreak=0, maxBlockStreak=0, maxTotalStreak=0, maxHitsTaken=0, longestFight=0 } 
            end
            
            -- Päivitä nappien teksti
            channelBtn:SetText(AvoidanceDB.channel)
            athChannelBtn:SetText(AvoidanceDB.channel)
            AvoidanceMinimapButton_UpdatePos()
        end
        
    elseif event == "PLAYER_REGEN_DISABLED" then
        stats = { 
            dodge = 0, parry = 0, miss = 0, block = 0, hits = 0, total = 0, 
            dS = 0, pS = 0, mS = 0, bS = 0, aS = 0, 
            maxDS = 0, maxPS = 0, maxMS = 0, maxBS = 0, maxAS = 0,
            startTime = GetTime(), endTime = 0, duration = 0
        }
        viewIndex = 0
        if isViewRecords then 
            isViewRecords = false 
            recordsBtn:SetText("Rec")
            ToggleControls(true)
        end
        UpdateDisplay()

    elseif event == "PLAYER_REGEN_ENABLED" then
        stats.endTime = GetTime()
        stats.duration = stats.endTime - stats.startTime
        SaveFight()
        UpdateDisplay()
        
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        local timestamp, eventType, sourceGUID, sourceName, sourceFlags, destGUID, destName, destFlags = select(1, ...)
        local isMe = (bit_band(destFlags, COMBATLOG_OBJECT_AFFILIATION_MINE) ~= 0) and (bit_band(destFlags, COMBATLOG_OBJECT_TYPE_PLAYER) ~= 0)

        if isMe then
            if stats.startTime == 0 then stats.startTime = GetTime() end

            local isAvoid, isHit, finalType = false, false, ""
            local prefix = eventType:sub(1, 5) 
            
            if eventType:find("_MISSED") then
                local missType = (prefix == "SWING") and select(9, ...) or select(12, ...)
                finalType = missType
                isAvoid = true
            elseif eventType:find("_DAMAGE") then
                local blocked = 0
                if prefix == "SWING" then
                    blocked = select(13, ...) or 0
                    if blocked > 0 then finalType = "BLOCK" isAvoid = true else isHit = true end
                elseif prefix == "SPELL" or prefix == "RANGE" then
                    blocked = select(16, ...) or 0
                    if blocked > 0 then finalType = "BLOCK" isAvoid = true end
                end
            end

            if isAvoid or isHit then
                stats.total = stats.total + 1
                if isAvoid then
                    stats.aS = stats.aS + 1
                    if stats.aS > stats.maxAS then stats.maxAS = stats.aS end
                    
                    if finalType == "DODGE" then stats.dodge = stats.dodge + 1 stats.dS = stats.dS + 1 if stats.dS > stats.maxDS then stats.maxDS = stats.dS end stats.pS, stats.mS, stats.bS = 0, 0, 0
                    elseif finalType == "PARRY" then stats.parry = stats.parry + 1 stats.pS = stats.pS + 1 if stats.pS > stats.maxPS then stats.maxPS = stats.pS end stats.dS, stats.mS, stats.bS = 0, 0, 0
                    elseif finalType == "MISS" or finalType == "ABSORB" then stats.miss = stats.miss + 1 stats.mS = stats.mS + 1 if stats.mS > stats.maxMS then stats.maxMS = stats.mS end stats.dS, stats.pS, stats.bS = 0, 0, 0
                    elseif finalType == "BLOCK" then stats.block = stats.block + 1 stats.bS = stats.bS + 1 if stats.bS > stats.maxBS then stats.maxBS = stats.bS end stats.dS, stats.pS, stats.mS = 0, 0, 0
                    end
                else
                    stats.hits = stats.hits + 1
                    stats.dS, stats.pS, stats.mS, stats.bS, stats.aS = 0, 0, 0, 0, 0
                end
                if viewIndex == 0 and not isViewRecords then UpdateDisplay() end
            end
        end
    end
end)

-- 5. MINIMAP BUTTON
local mmBtn = CreateFrame("Button", "AvoidanceMinimapButton", Minimap)
mmBtn:SetFrameStrata("MEDIUM")
mmBtn:SetSize(31, 31)
mmBtn:SetFrameLevel(8)
mmBtn:RegisterForClicks("AnyUp")
mmBtn:RegisterForDrag("LeftButton")
mmBtn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

local overlay = mmBtn:CreateTexture(nil, "OVERLAY")
overlay:SetSize(53, 53)
overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
overlay:SetPoint("TOPLEFT")

local icon = mmBtn:CreateTexture(nil, "BACKGROUND")
icon:SetSize(20, 20)
icon:SetTexture("Interface\\Icons\\Ability_Warrior_DefensiveStance")
icon:SetPoint("CENTER", 0, 1)

function AvoidanceMinimapButton_UpdatePos()
    local angle = AvoidanceDB.minimapPos or 45
    mmBtn:SetPoint("TOPLEFT", Minimap, "TOPLEFT", 52 - (80 * math.cos(math.rad(angle))), (80 * math.sin(math.rad(angle))) - 52)
end

mmBtn:SetScript("OnDragStart", function(self)
    self:LockHighlight()
    self:SetScript("OnUpdate", function(self)
        local xpos, ypos = GetCursorPosition()
        local xmin, ymin = Minimap:GetLeft(), Minimap:GetBottom()
        xpos = xmin - xpos / UIParent:GetScale() + 70
        ypos = ypos / UIParent:GetScale() - ymin - 70
        local angle = math.deg(math.atan2(ypos, xpos))
        AvoidanceDB.minimapPos = angle
        AvoidanceMinimapButton_UpdatePos()
    end)
end)

mmBtn:SetScript("OnDragStop", function(self) self:UnlockHighlight() self:SetScript("OnUpdate", nil) end)
mmBtn:SetScript("OnClick", function() if frame:IsShown() then frame:Hide() else frame:Show() end end)
mmBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Avoidance Master")
    GameTooltip:AddLine("Left Click: Toggle Window", 1, 1, 1)
    GameTooltip:AddLine("Drag: Move Button", 1, 1, 1)
    GameTooltip:Show()
end)
mmBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

SLASH_AVOID1 = "/avoid"
SlashCmdList["AVOID"] = function() if frame:IsShown() then frame:Hide() else frame:Show() end end

print("|cff00ff00Avoidance Master: Loaded (Vomit Mode + ATH Channel).|r")