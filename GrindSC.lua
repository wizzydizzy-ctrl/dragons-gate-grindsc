local options = ...
local say = options.say
local grind = {}
local session, timer, sending, resumeTimer
local handlers = {}
local preferences = {}

local shop, garden, trainer = 1637, 9803, 1635
-- Links walked in the player logs, with room IDs from the map and room records.
local routes = {
    [1295] = {{9800, "south"}},
    [9800] = {{1295, "north"}, {9801, "south"}, {9804, "go gate"}},
    [9801] = {{9800, "north"}, {9802, "south"}, {6259, "go door"}},
    [9802] = {{9801, "north"}, {garden, "south"}, {shop, "go door"}},
    [garden] = {{9802, "north"}, {1638, "go door"}},
    [1638] = {{garden, "go door"}},
    [shop] = {{9802, "go door"}},
    [6258] = {{6259, "go curt"}},
    [6259] = {{6258, "go curt"}, {9801, "go door"}},
    [9804] = {{9800, "go gate"}, {1636, "go arch"}},
    [1636] = {{9804, "go arch"}, {trainer, "south"}},
    [trainer] = {{1636, "north"}},
}
local actions = {
    strike = {name = "Chi Strike", rune = "disruption", delay = 5},
    heal = {name = "Healer's Touch", rune = "heal", delay = 5},
    vigor = {name = "Spirit Vigor", rune = "vigor", delay = 12},
    touch = {name = "Vigor Touch", rune = "vigor", delay = 8},
}
local rotations = {
    heal = {primary = "heal", recovery = "touch", runes = {"heal", "vigor"}, rank = 1},
    strike = {primary = "strike", recovery = "vigor", runes = {"disruption", "vigor"}, rank = 2},
}
local fatigueThreshold, spellCost = 20, 3
local topUpAt = 10
local movement = {
    n=true, s=true, e=true, w=true, ne=true, nw=true, se=true, sw=true, u=true, d=true, ["in"]=true,
    north=true, south=true, east=true, west=true, northeast=true, northwest=true,
    southeast=true, southwest=true, up=true, down=true, out=true, go=true, teleport=true,
}

local function game()
    local char = gmcp and gmcp.Char or {}
    local room = gmcp and gmcp.Room or {}
    return char.Status or {}, tonumber(room.Info and room.Info.num), char.Vitals or {}, room.Players
end

local function characterPreferences(player)
    if type(player) ~= "string" or not player:match("^[A-Za-z][A-Za-z'%-]*$") then return end
    local key = player:lower()
    if not preferences[key] then
        preferences[key] = options.loadPreferences(player) or {share = false, autoTrain = true}
    end
    return preferences[key]
end

local function stop(reason)
    session = nil
    if timer then killTimer(timer); timer = nil end
    if reason then say(reason) end
end

local function issue(command, kind, value, timeout)
    session.pending = {kind = kind, value = value, untilAt = getEpoch() + (timeout or 7)}
    sending = true
    send(command)
    sending = false
end

local function finish(now)
    session.pending = nil
    session.readyAt = math.max(session.readyAt, now + 0.2)
end

local function hasPair(report, rotation)
    local first, second = report[rotation.primary], report[rotation.recovery]
    return first and second and first ~= second
end

local function setCorridors(report, now)
    local heart, hand = hasPair(report, rotations.heal), hasPair(report, rotations.strike)
    if heart and hand then return stop("Two practice pairs detected. Prepare only one pair.") end
    if not heart and not hand then
        return stop("Prepare Healer's Touch and Vigor Touch, or Chi Strike and Spirit Vigor.")
    end
    session.rotation = heart and rotations.heal or rotations.strike
    local rotation = session.rotation
    if session.rank < rotation.rank then
        return stop(actions[rotation.recovery].name .. " requires Spellcasting rank " .. rotation.rank .. ".")
    end
    session.corridors = report
    say(("Using %s (%d) and %s (%d)."):format(actions[rotation.primary].name, report[rotation.primary],
        actions[rotation.recovery].name, report[rotation.recovery]))
    finish(now)
end

local function hasRunes(counts)
    for _, rune in ipairs(session.rotation.runes) do
        if counts[rune] == nil then return false end
    end
    return true
end

local function roundtime(vitals, now)
    local delay = tonumber(vitals.roundtime)
    if delay and delay >= 0 and session.gmcpDelay ~= delay then
        session.gmcpDelay, session.gmcpReadyAt = delay, now + delay
    end
end

local function canAct(now)
    return now >= math.max(session.readyAt, session.gmcpReadyAt or 0, session.textReadyAt or 0)
end

local function playerNames(players)
    local names = {}
    for key, player in pairs(type(players) == "table" and players or {}) do
        local name
        if type(player) == "table" then name = player.name or player.Name
        elseif type(player) == "string" then name = player
        elseif type(key) == "string" and player == true then name = key end
        local first = type(name) == "string" and name:lower():match("^%s*([^%s]+)")
        if first and first ~= session.name:lower() then names[first] = true end
    end
    return names
end

local function inCompany(players)
    return next(playerNames(players)) ~= nil
end

-- Only read the player listing of a room view, never names in chat or descriptions.
local function recordPlayers(view, line)
    local list = line:match("^in the %a+ is (.+)") or line:match("^in the %a+ are (.+)")
    if not list then return end
    view.names = view.names or {}
    list = list:gsub("%b()", ""):gsub(",?%s+and%s+", ", ")
    for entry in list:gmatch("[^,]+") do
        local first = entry:gsub("%.$", ""):match("^%s*(%S+)")
        if first and first ~= session.name:lower() then view.names[first] = true end
    end
end

local function circleWait(players)
    local target = session.preferences.target
    if not target then return "Set a circle target" end
    local names = playerNames(players)
    local partner = target:lower()
    local recentView = getEpoch() <= (session.viewUntil or 0) and session.viewNames or {}
    for name in pairs(recentView) do names[name] = true end
    if session.partnerLeft and not recentView[partner] then return "Waiting for " .. target end
    if not names[partner] then return "Waiting for " .. target end
    names[partner] = nil
    if not session.preferences.share and next(names) then return "Waiting for other players to leave" end
end

local function blockedRoom(now, mobPresent)
    session.private = false
    if mobPresent then session.roomHasMob = true end
    if session.roomHasMob or not session.preferences.share then session.checkRoomAt = now + 10 end
end

local function acceptRoomView(view, players, now)
    session.roomChecked, session.roomHasMob = true, view.mobPresent == true
    session.viewNames, session.viewUntil = view.names, now + 30
    local target = session.preferences.target
    if view.names and target and view.names[target:lower()] then session.partnerLeft = nil end
    session.private = not view.occupied and not inCompany(players)
    if not session.private then blockedRoom(now) end
    if session.preferences.circle and (session.roomHasMob or circleWait(players)) then session.checkRoomAt = now + 10 end
end

local function walk(room, destination)
    local queue, seen, step = {room}, {[room] = true}, {}
    local index = 1
    while queue[index] and not step[destination] do
        local from = queue[index]
        for _, link in ipairs(routes[from] or {}) do
            local to = link[1]
            if not seen[to] then
                seen[to], step[to] = true, step[from] or link
                queue[#queue + 1] = to
            end
        end
        index = index + 1
    end
    step = step[destination]
    if not step then return stop("No verified route to the next room.") end
    if session.stage == "return" and step[1] == session.home then session.returnView = {} end
    issue(step[2], "walk", step[1])
end

local function currentHud()
    local hud = DGHUD and DGHUD.controller
    local state = hud and hud.last_state
    local name = state and state.character and state.character.name
    if type(name) == "string" and name:lower() == session.name:lower() then return hud end
end

local function hudReport(hud, command, section, now, maxAge)
    local refresh = hud and hud.quiet_refresh
    local snapshot = hud and hud.collector and hud.collector.snapshot
    local report = snapshot and snapshot[section]
    local stamp = refresh and refresh.updated and refresh.updated[command]
    if type(stamp) == "number" and stamp <= now and now - stamp <= maxAge
        and report and type(report.items) == "table" then return report, stamp end
end

local function requestReport(hud, command, kind, now)
    local refresh = hud and hud.quiet_refresh
    local batch = refresh and refresh.active
    local capture = hud and hud.collector and hud.collector.active
    if (batch and batch.wanted and batch.wanted[command]) or (capture and capture.command == command) then
        if session.waitingReport ~= kind then
            session.waitingReport, session.waitingUntil = kind, now + 8
        end
        if now < session.waitingUntil then return end
    end
    session.waitingReport = nil
    issue(command, kind)
end

local function readHudRunes(hud, now)
    local report, stamp = hudReport(hud, "info magick", "runes", now, 60)
    if not report or report == session.hudRunes then return end
    local renewal = session.runeRenewal
    if renewal then
        if report == renewal.oldReport or stamp < math.floor(renewal.at) then return end
    elseif stamp <= math.floor(session.runeAt or -1) then return end

    local counts = {}
    for _, row in ipairs(report.items) do
        if type(row.name) == "string" then counts[row.name:lower()] = tonumber(row.remaining) end
    end
    if not hasRunes(counts) then return end
    if renewal then
        -- A report collected in the receipt's second must show the actual refill.
        if counts[renewal.rune] <= renewal.before then return end
    elseif session.runesEstimated and session.runes then
        -- The HUD may finish an earlier request after a cast. Keep the local debit.
        for _, rune in ipairs(session.rotation.runes) do
            if counts[rune] > session.runes[rune] then return end
        end
    end
    session.runes, session.runesEstimated, session.runeRenewal = counts, nil, nil
    session.hudRunes, session.runeAt, session.waitingReport = report, stamp, nil
end

local function acceptSkill(uses, rank, now)
    if rank < 1 then return stop("Spellcasting rank 1 or higher is required.") end
    if session.stage == "verify training" then
        if uses == 0 or rank <= session.trainingRank then
            if now >= session.trainingDeadline then return stop("The new Spellcasting rank has not been confirmed.") end
            session.stage, session.trainingCheckAt = "training", now + 4
            return
        end
        session.stage, session.trainingRank = "return", nil
        session.corridors, session.runes, session.rotation = nil, nil, nil
        session.runeAt = now
        if not options.saveTraining(session.name, nil) then say("Could not clear the saved training return.") end
        say("Spellcasting is now rank " .. rank .. ". Returning to practice.")
    elseif uses == 0 then
        session.trainReady = true
    end
    session.uses, session.rank, session.skillAt, session.weaves = uses, rank, now, 0
end

local function readHudSkill(hud, now)
    local report, stamp = hudReport(hud, "skill", "skills", now, 90)
    if not report or report == session.hudSkill or stamp <= math.floor(session.skillAt or -1) then return end
    for _, row in ipairs(report.items) do
        if type(row.name) == "string" and row.name:lower() == "spellcasting" then
            local uses, rank = tonumber(row.remain), tonumber(row.level)
            if not uses or not rank then return end
            if session.stage == "verify training" and (uses == 0 or rank <= session.trainingRank) then return end
            if session.stage ~= "verify training" and uses ~= 0 and session.lastWeaveAt
                and stamp <= math.floor(session.lastWeaveAt) then return end
            session.hudSkill, session.waitingReport = report, nil
            acceptSkill(uses, rank, stamp)
            return
        end
    end
end

local function renewOrReturn(room)
    if room ~= shop then return stop("Rune renewal requires Ragarn's Runes.") end
    local nextRune
    for _, rune in ipairs(session.rotation.runes) do
        local count = session.runes[rune]
        if count == 0 and session.renewed[rune] then
            return stop("The shop reported success, but " .. rune .. " is still empty.")
        end
        if count <= topUpAt and not session.renewed[rune]
            and (not nextRune or count < session.runes[nextRune]) then nextRune = rune end
    end
    if nextRune then return issue("shop renew " .. nextRune, "renew", nextRune, 15) end
    session.stage = "return"
end

local function cast(kind, partner)
    local slot = session.corridors[kind]
    issue(("invoke %d at %s"):format(slot, partner or session.name), kind, partner, 20)
end

local function practice(fatigue, players, now, hud)
    local rotation = session.rotation
    if session.runes[rotation.runes[1]] == 0 or session.runes.vigor == 0 then
        -- Confirm estimated exhaustion against a complete report before leaving or spending.
        if session.runesEstimated then return requestReport(hud, "info magick", "runes", now) end
        session.stage, session.renewed = "shop", {}
        say("A practice rune is empty. Going to Ragarn's Runes.")
        return
    end
    local settings = session.preferences
    local waiting = settings.circle and circleWait(players)
    local occupied = not settings.circle and not settings.share and (not session.private or inCompany(players))
    if not session.roomChecked or session.roomHasMob or waiting or occupied then
        if now >= (session.checkRoomAt or 0) then
            session.checkRoomAt = now + 10
            return issue("look", "room")
        end
        return
    end
    if session.weaves >= math.max(3, math.min(48, session.uses - 5)) or now >= session.skillAt + 240 then
        return requestReport(hud, "skill", "skill", now)
    end
    if not fatigue or fatigue < spellCost then return end
    if settings.circle then
        return cast(session.nextVigor == settings.target and "touch" or "heal", settings.target)
    end
    if fatigue < fatigueThreshold then return cast(rotation.recovery) end
    cast(rotation.primary)
end

local function tick()
    local status, room, vitals, players = game()
    local now, pending = getEpoch(), session.pending
    if status.name ~= session.name then return stop("Character changed.") end
    if not room or not tonumber(vitals.hp) or tonumber(vitals.hp) <= 0 then
        return stop("Character or room is unavailable.")
    end
    roundtime(vitals, now)
    local hud = currentHud()

    if session.stage == "training" then
        if now >= session.trainingDeadline then return stop("Waiting for training to finish. Restart when back at the Mages Guild.") end
        if not canAct(now) or not session.trainingCheckAt or now < session.trainingCheckAt or room ~= trainer then return end
        session.stage, session.room = "verify training", room
    elseif pending and pending.kind == "walk" and room == pending.value then
        session.room = room
        if session.returnView then session.returnView.waitUntil = now + 0.75 end
        finish(now)
        pending = nil
    elseif room ~= session.room then
        return stop("The room changed outside the verified route.")
    end
    if pending then
        if pending.kind == "corridors" and pending.rowsUntil and now >= pending.rowsUntil then
            return setCorridors(pending.report, now)
        end
        if not canAct(now) and pending.kind ~= "walk" then return end
        if pending.doneAt and now >= pending.doneAt then
            finish(now)
        elseif now >= pending.untilAt then
            return stop("No confirmed " .. pending.kind .. " response. Check the game output and restart.")
        end
        return
    end
    if DGAutoLight and DGAutoLight.waiting and session.waitingForLight then
        local waiting, success = DGAutoLight.waiting(session)
        if waiting then return end
        if not success then return stop("Ready a light source before resuming.") end
        session.waitingForLight = nil
    end
    if not canAct(now) then return end
    if vitals.weapon_readied ~= false then return stop("Free your weapon hand before casting. A shield can stay ready.") end
    if session.stage == "practice" or session.stage == "verify training" or not session.skillAt then
        readHudSkill(hud, now)
        if not session then return end
        if session.stage == "verify training" then
            if now >= session.trainingDeadline then return stop("The new Spellcasting rank has not been confirmed.") end
            return requestReport(hud, "skill", "skill", now)
        end
        if not session.skillAt then return requestReport(hud, "skill", "skill", now) end
    end
    if (session.trainReady or session.stage == "trainer") and not session.preferences.autoTrain then
        return stop("Spellcasting is ready to train. Auto-train is off. Train manually or enable it before restarting.")
    end
    if session.trainReady then
        session.stage, session.trainReady = "trainer", nil
        say("Spellcasting is ready. Going to the Mages Guild trainer.")
    end
    if session.stage == "trainer" then
        if room ~= trainer then return walk(room, trainer) end
        return issue("train raise 54", "train", nil, 15)
    end
    if not session.corridors then return issue("info runespells", "corridors") end
    if session.preferences.circle then
        if session.rotation ~= rotations.heal then
            return stop("Circle needs Healer's Touch and Vigor Touch. Use grindsc circle off for solo practice.")
        end
        if not session.preferences.target and session.stage == "practice" then return end
    end
    readHudRunes(hud, now)
    if not session.runes then
        -- DGHUD normally refreshes after the merchant receipt. Give it time to publish.
        if hud and session.runeRenewal and now < session.runeRenewal.at + 4 then return end
        return requestReport(hud, "info magick", "runes", now)
    end

    if session.stage == "shop" then
        if room == shop then return renewOrReturn(room) end
        return walk(room, shop)
    end
    if session.stage == "return" then
        if room ~= session.home then return walk(room, session.home) end
        local view = session.returnView
        if view and not view.complete and now < (view.waitUntil or 0) then return end
        session.returnView = nil
        session.stage, session.private, session.checkRoomAt = "practice", false, nil
        session.roomChecked, session.roomHasMob, session.viewNames = nil, nil, nil
        local roomInfo = gmcp.Room and gmcp.Room.Info
        local roomName = roomInfo and roomInfo.name
        -- The move usually supplies the same complete view as a separate look.
        if view and view.complete and type(roomName) == "string" and roomName:lower():gsub("%.$", "") == view.title then
            acceptRoomView(view, players, now)
        end
        say("Back at the practice spot.")
    end
    practice(tonumber(vitals.fatigue), players, now, hud)
end

local function prompt(line)
    return line == ">" or line:match("^%[%d+%].*>$")
end

local function observeReport(pending, line, now)
    if pending.kind == "skill" then
        local remaining, rank = line:match("^%*?spellcasting%s+(%d+)%s+(%d+)$")
        if not remaining then return end
        acceptSkill(tonumber(remaining), tonumber(rank), now)
        if session then return finish(now) end
    end
    if pending.kind == "corridors" then
        if line == "you have prepared the following corridors..." then pending.report = {}; return end
        if not pending.report then return end
        local number, name = line:match("^(%d+)%s+(.-)%s+%(%s*[%w_%-]+%s*%)%s*%[[%a]%]%s*%d+$")
        if number then
            for kind, spell in pairs(actions) do
                if name == spell.name:lower() then pending.report[kind] = tonumber(number) end
            end
            if hasPair(pending.report, rotations.strike) or hasPair(pending.report, rotations.heal) then
                pending.rowsUntil = now + 0.5
            end
        elseif prompt(line) then
            return setCorridors(pending.report, now)
        end
        return
    end
    if line == "you have the following elemental runes available to you..." then pending.report = {}; return end
    if not pending.report then return end
    if line:match("^you may use ") or line:match("^see info runespells") or prompt(line) then
        if not hasRunes(pending.report) then
            return stop("Your rune report must include " .. table.concat(session.rotation.runes, " and ") .. ".")
        end
        local renewal = session.runeRenewal
        if renewal and pending.report[renewal.rune] > 0 and pending.report[renewal.rune] <= renewal.before then
            return stop("The shop reported success, but the " .. renewal.rune .. " count did not increase.")
        end
        session.runes, session.runesEstimated, session.runeRenewal = pending.report, nil, nil
        session.runeAt = now
        return finish(now)
    end
    for rune, count in line:gmatch("([%a][%a %-]-)%s+%-%s+(%d+)%s+weaves?%s+remain") do
        pending.report[rune] = tonumber(count)
    end
end

local function observeCast(pending, line, now)
    local spell = actions[pending.kind]
    if pending.value and not pending.woven and (line == "i don't see what you are referring to."
        or line:match("^i see no ") or line:match("^you don't see ") or line:match("^you do not see ")) then
        session.roomChecked, session.viewNames, session.checkRoomAt, session.partnerLeft = nil, nil, now + 3, true
        return finish(now)
    end
    if line:find("don't have the required runes or charges", 1, true) then
        if session.runeRejected then return stop("The game still reports missing runes. Check your prepared spells.") end
        session.runes, session.runeRejected = nil, true
        session.runeAt = now
        return finish(now)
    end
    if line:match("^weaving those runes cost you %d+ fps?%.$") and not pending.woven then
        pending.woven, session.runeRejected = true, nil
        -- Bind the step to the actual cast, even when settings change during roundtime.
        if pending.value and session.preferences.circle and pending.value == session.preferences.target then
            session.nextVigor = pending.kind == "heal" and pending.value or nil
        end
        session.weaves = session.weaves + 1
        session.lastWeaveAt, session.runeAt = now, now
        session.runesEstimated = true
        session.runes[spell.rune] = math.max(0, session.runes[spell.rune] - 1)
        pending.untilAt = now + spell.delay + 12
        if pending.kind == session.rotation.primary then
            pending.doneAt = now + spell.delay + 0.2
        else
            -- The spell's delayed response can vary by skill and stance.
            pending.doneAt = now + spell.delay + 3
        end
    elseif pending.woven and pending.kind == session.rotation.recovery
        and (line == "the prismatic aura about you slowly fades away."
            or line == "the bluish glow upon your fingertips slowly fades away."
            or line == "the runespell loses integrity and dissipates!") then
        pending.doneAt = now + 0.4
    end
end

local function observe(text)
    if not session then return end
    local line = text:lower():match("^[%s%c]*(.-)[%s%c]*$")
    local now, pending = getEpoch(), session.pending
    if line:match("^%*+%s*type%-ahead queue full") or line:find("command queue cleared", 1, true)
        or line == "you must stand up first!" or line:match("^your .+ takes %d+ points? of .+ damage!") then
        return stop(text)
    end
    if session.stage == "practice" and (line == "you now feel prepared to train further in spellcasting."
        or line == "you are ready to train your skill in spellcasting.") then
        session.trainReady = true
        return
    end
    if session.stage == "training" then
        if line:match("^as this character is out%-of%-play until ") then
            return stop("Training started. GrindSC will return to practice when you log back in on this character.")
        end
        if line:match("^because you are still a relative novice ") then
            session.trainingCheckAt = now + 2
        elseif session.trainingCheckAt and prompt(line) then
            session.trainingCheckAt = math.min(session.trainingCheckAt, now + 0.5)
        end
        return
    end
    local delay = tonumber(line:match("^%[([%d.]+) sec%. delay%]$"))
    if delay then
        session.textReadyAt = math.max(session.textReadyAt or 0, now + delay + 0.15)
        if pending and pending.woven then
            pending.doneAt = session.textReadyAt + (pending.kind == session.rotation.recovery and 3 or 0)
        end
        if pending then pending.untilAt = math.max(pending.untilAt, session.textReadyAt + 7) end
        return
    end

    local someoneEntered = line:match("^[%a][%w' %-]+ just entered ")
    local leaving = line:match("^([a-z'%-]+) just went ") or line:match("^([a-z'%-]+) just left")
        or line:match("^([a-z'%-]+) leaves ") or line:match("^%*%*%s+([a-z'%-]+) .-has left the world%.")
    if session.preferences.circle and session.stage == "practice" then
        local departed = leaving and session.preferences.target and leaving == session.preferences.target:lower()
        if departed then
            session.partnerLeft = true
            if pending and pending.kind == "room" then pending.names = nil end
        end
        if departed or someoneEntered then
            session.roomChecked, session.viewNames, session.checkRoomAt = nil, nil, now + 0.5
        end
    end
    local occupants = line:match("^in the room [ia]") or line:match("^in the area [ia]")
    local mobPresent = line:match("^you see the %d") ~= nil
    local exits = line:match("^obvious exits:") or line:match("^obvious paths:")
    local view = session.returnView
    if view then
        local title = line:match("^%[([%a][^%]]*)%]$")
        if title then
            view.title, view.complete, view.occupied, view.mobPresent, view.names = title:gsub("%.$", ""), nil, nil, nil, nil
        elseif line:match("^it's too dark to see") or line:match("^it is too dark to see") then
            view.title, view.complete = nil, nil
        elseif view.title then
            if occupants then recordPlayers(view, line) end
            if someoneEntered or occupants or mobPresent then view.occupied = true end
            if mobPresent then view.mobPresent = true end
            if exits then view.complete = true end
        end
    end
    if session.stage == "practice" and (someoneEntered or occupants or mobPresent) then
        if not session.preferences.circle or mobPresent then blockedRoom(now, mobPresent) end
        if pending and pending.kind == "room" then
            pending.occupied = true
            if occupants then recordPlayers(pending, line) end
            if mobPresent then pending.mobPresent = true end
        end
    end
    if not pending then return end

    local kind = pending.kind
    if kind == "runes" or kind == "corridors" or kind == "skill" then return observeReport(pending, line, now) end
    if kind == "train" then
        if line == "there you are given advanced instruction in the spellcasting skill until your return." then
            session.stage, session.trainingRank = "training", session.rank
            session.trainingDeadline = now + 30
            if not options.saveTraining(session.name, session.home, session.rank, session.nextVigor) then
                say("Could not save the return route if training logs you out.")
            end
            return finish(now)
        end
        if line:find("while in combat", 1, true) then
            session.readyAt = now + 5
            return finish(now)
        end
        if line:match("^you .-must wait") or line:match("^come back ") or line:match("^you .-recently trained")
            or line:match("^you .-locked out") then
            session.readyAt = now + 60
            say("Training is locked. Checking again in 60 seconds.")
            return finish(now)
        end
        if line == "we do not offer that skill here." or line:match("^there is no training hall here")
            or line:match("^you are not ready to advance") or line:match("^you cannot afford")
            or line:match("^you don't have .- coins?") or line:match("^you don't have .- fee") then return stop(text) end
        return
    end
    if actions[kind] then return observeCast(pending, line, now) end
    if kind == "room" and DGAutoLight and DGAutoLight.waitForLocalLight
        and DGAutoLight.waitForLocalLight(session, text) then
        session.waitingForLight = true
        return finish(now)
    end
    if kind == "room" and (line:match("^it is too dark to see") or line:match("^it's too dark to see")) then
        return stop("Ready a light source before resuming.")
    end
    if kind == "room" and exits then
        local _, _, _, players = game()
        acceptRoomView(pending, players, now)
        return finish(now)
    end
    if kind == "renew" then
        local rune = line:match("^the ([%a%-]+) rune has been renewed as requested%.$")
        if rune == pending.value then
            local hud = currentHud()
            local snapshot = hud and hud.collector and hud.collector.snapshot
            session.runeRenewal = {rune = rune, before = session.runes[rune], at = now,
                oldReport = snapshot and snapshot.runes}
            session.renewed[rune], session.runes = true, nil
            return finish(now)
        end
        if line:find("cannot afford", 1, true) or line:find("not enough", 1, true)
            or line:find("closed", 1, true) and line:find("shop", 1, true)
            or line:find("no shop here", 1, true) then return stop(text) end
    elseif kind == "walk" and (line:find("blocks you from leaving", 1, true)
        or line == "you cannot move in that direction.") then return stop(text) end
end

local function begin(state)
    for key, entry in pairs(DGCombatPackages.entries) do
        if key ~= "GrindSC" and entry.isRunning() then return say("Stop " .. key .. " first.") end
    end
    if DGItemTools and DGItemTools.isRunning() then return say("Stop the active item script first.") end
    if OldCemeteryHunt and OldCemeteryHunt.running then return say("Stop TheHunt first.") end
    if GrindShield and GrindShield.isRunning and GrindShield.isRunning() then return say("Stop GrindShield first.") end
    state.preferences = characterPreferences(state.name)
    session = state
    timer = tempTimer(0.2, tick, true)
end

local function start()
    local status, room, vitals = game()
    if type(status.name) ~= "string" or not status.name:match("^[A-Za-z][A-Za-z'%-]*$")
        or not room or not tonumber(vitals.hp) or tonumber(vitals.hp) <= 0 then
        return say("Wait for live character and room data.")
    end
    if not tostring(status.class):lower():find("cleric", 1, true) then
        return say("GrindSC currently supports Heart and Hand Clerics.")
    end
    if not routes[room] then return say("Start in a mapped room near Ragarn's Runes on Magick Lane.") end
    local settings = characterPreferences(status.name)
    if settings.circle and not settings.target then return say("Set a partner with grindsc target <name> before starting.") end
    local saved = room == trainer and options.savedTraining(status.name)
    if saved and routes[saved.home] and saved.rank then
        local now = getEpoch()
        begin({name = status.name, room = room, home = saved.home, stage = "training",
            trainingRank = saved.rank, nextVigor = saved.nextVigor, trainingCheckAt = now + 0.75, trainingDeadline = now + 30,
            readyAt = now + 0.2, weaves = 0, renewed = {}})
        if session then say("Checking the completed Spellcasting training before returning to practice.") end
        return
    end
    local home = room == shop and garden or room
    local stage = room == home and "practice" or room == shop and "shop" or "return"
    begin({name = status.name, room = room, home = home, stage = stage,
        readyAt = getEpoch() + 0.2, weaves = 0, renewed = {}})
    if session then say("Started. Checking Spellcasting, prepared spells, and runes.") end
end

local function event(name, callback)
    handlers[#handlers + 1] = registerAnonymousEventHandler(name, callback)
end

local function resumeTraining(name, attempts)
    resumeTimer = nil
    if session or not options.savedTraining(name) then return end
    local status, room, vitals = game()
    if type(status.name) == "string" and status.name:lower() == name:lower() and room == trainer
        and (tonumber(vitals.hp) or 0) > 0 then return start() end
    if attempts < 10 then resumeTimer = tempTimer(1, function() resumeTraining(name, attempts + 1) end) end
end

local output = tempRegexTrigger("^(.+)$", function()
    local line = matches[2]
    if session then return observe(line) end
    local name = line:match("^Welcome to Dragon's Gate, ([A-Za-z][A-Za-z'%-]*)!")
    if name and options.savedTraining(name) then
        if resumeTimer then killTimer(resumeTimer) end
        resumeTimer = tempTimer(1, function() resumeTraining(name, 1) end)
    end
end)
event("sysDisconnectionEvent", function() if session then stop("Disconnected.") end end)
event("gmcp.Room.WrongDir", function()
    if session and session.pending and session.pending.kind == "walk" then stop("The game rejected the route.") end
end)
event("gmcp.Room.Players", function()
    if not session or session.stage ~= "practice" then return end
    local _, room, _, players = game()
    if room ~= session.home then return end
    if session.preferences.circle then
        -- Repeated player reports must not cause a stream of look commands.
        session.viewNames = nil
        local partner = session.preferences.target
        if partner and playerNames(players)[partner:lower()] then session.partnerLeft = nil end
        if session.pending and session.pending.kind == "room" then session.pending.names = nil end
        return
    end
    if not inCompany(players) then return end
    if session.pending and session.pending.kind == "room" then session.pending.occupied = true end
    blockedRoom(getEpoch())
end)
event("sysDataSendRequest", function(_, command)
    if not session or sending then return end
    if session.waitingForLight and DGAutoLight and DGAutoLight.isRunning() then return end
    local verb = command:lower():match("^%s*(%a+)")
    if verb == "look" or verb == "l" or verb == "examine" then session.returnView = nil end
    if movement[verb] or verb == "invoke" or verb == "ready" or verb == "wear"
        or verb == "shop" or verb == "train" or verb == "quit" or command:lower():match("^%s*q%s+c%s*$") then
        stop("Paused for a manual movement, spell, equipment, shop, or training command.")
    end
end)

function grind.isRunning() return session ~= nil end

function grind.pauseForUpdate()
    local snapshot = session
    if snapshot then stop("Paused for update.") end
    return snapshot
end

function grind.resumeAfterUpdate(snapshot)
    local status, room = game()
    if status.name == snapshot.name and (room == snapshot.room
        or snapshot.pending and snapshot.pending.kind == "walk" and room == snapshot.pending.value) then
        if not snapshot.preferences and snapshot.shareRoom == true then
            local settings = characterPreferences(snapshot.name)
            settings.share = true
            if not options.savePreferences(snapshot.name, settings) then
                say("Room sharing is still on, but GrindSC could not save it for the next login.")
            end
        end
        -- Earlier releases only supported Chi Strike and Spirit Vigor.
        if snapshot.corridors then
            snapshot.rotation = hasPair(snapshot.corridors, rotations.heal) and rotations.heal or rotations.strike
        end
        begin(snapshot)
        if session then say("Resumed after update.") end
    end
end

function grind.dispose()
    stop()
    if resumeTimer then killTimer(resumeTimer); resumeTimer = nil end
    killTrigger(output)
    for _, id in ipairs(handlers) do killAnonymousEventHandler(id) end
end

local function resetCircle()
    if session then
        session.nextVigor, session.partnerLeft, session.viewNames = nil, nil, nil
        session.roomChecked, session.checkRoomAt = nil, nil
    end
end

function grind.command(action)
    if action == "" then action = session and "stop" or "start" end
    if action == "start" then
        if session then return say("Already active.") end
        return start()
    end
    if action == "stop" then
        local status = game()
        if status.name and options.savedTraining(status.name)
            and not options.saveTraining(status.name, nil) then say("Could not clear the saved training return.") end
        return stop("Stopped.")
    end
    local command, mode = action:match("^(%a+) ?(.*)$")
    if command == "target" then
        local status = game()
        local settings = characterPreferences(status.name)
        if not settings then return say("Enter the game before choosing a partner.") end
        if mode == "" then return say("Circle target is " .. (settings.target or "unset") .. ".") end
        if #mode > 48 or not mode:match("^[a-z][a-z'%-]*$") or mode == status.name:lower() then
            return say("Use grindsc target <another player's first name>.")
        end
        local prior = settings.target
        settings.target = mode:gsub("^%l", string.upper)
        if not options.savePreferences(status.name, settings) then
            settings.target = prior
            return say("Could not save the circle target.")
        end
        if settings.circle and settings.target ~= prior then resetCircle() end
        return say("Circle target is " .. settings.target .. "." .. (settings.circle and "" or " Circle is off."))
    end
    if (command == "share" or command == "autotrain" or command == "circle")
        and (mode == "" or mode == "on" or mode == "off") then
        local status = game()
        local settings = characterPreferences(status.name)
        if not settings then return say("Enter the game before changing GrindSC settings.") end
        local field = command == "autotrain" and "autoTrain" or command
        local enabled = mode == "on" or (mode == "" and not settings[field])
        if command == "circle" and enabled and session and session.rotation == rotations.strike then
            return say("Circle requires Healer's Touch and Vigor Touch.")
        end
        local previous = settings[field]
        settings[field] = enabled
        if not options.savePreferences(status.name, settings) then
            settings[field] = previous
            return say("Could not save GrindSC settings.")
        end
        if command == "circle" then
            if previous ~= enabled then resetCircle() end
            if not enabled then return say("Circle OFF. Solo practice restored.") end
            if not settings.target then return say("Circle ON. Set a partner with grindsc target <name>.") end
            return say("Circle ON. Alternating Heal and Vigor on " .. settings.target .. ".")
        end
        if command == "autotrain" then return say(enabled and "Auto-train ON." or "Auto-train OFF. GrindSC stops at zero uses.") end
        if session and session.name == status.name and session.stage == "practice" then session.checkRoomAt = nil end
        if settings.circle and not enabled then return say("Room sharing OFF. Only your circle target may stay.") end
        return say(enabled and "Room sharing ON. Practice can continue with other players present."
            or "Room sharing OFF. Waiting for a private practice spot.")
    end
    if action == "status" then
        local status = game()
        local settings = characterPreferences(status.name) or {share = false, autoTrain = true}
        local rows = {{"Session", session and "RUNNING" or "STOPPED", session and "green" or "red"},
            {"Room sharing", settings.share}, {"Auto-train", settings.autoTrain},
            {"Circle", settings.circle == true}, {"Circle target", settings.target or "Unset"}}
        if session then
            local stages = {shop = "Renewing runes", ["return"] = "Returning to practice", practice = "Practicing",
                trainer = "Going to the Mages Guild", training = "Waiting for training", ["verify training"] = "Checking new rank"}
            local activity = session.pending and session.pending.kind
                or (session.stage == "practice" and session.roomHasMob and "Waiting for monsters to leave")
                or (session.stage == "practice" and settings.circle and circleWait(gmcp.Room and gmcp.Room.Players))
                or (session.stage == "practice" and not settings.circle and not settings.share and session.private == false and "Waiting for an empty room")
                or stages[session.stage]
            rows[#rows + 1] = {"Activity", activity}
            if settings.circle and settings.target then
                rows[#rows + 1] = {"Next in circle", session.nextVigor == settings.target and "Vigor" or "Heal"}
            end
            rows[#rows + 1] = {"Practice room", session.home}
            rows[#rows + 1] = {"Spellcasting uses", session.uses or "Checking"}
            if session.rotation then
                rows[#rows + 1] = {"Practice spell", actions[session.rotation.primary].name}
                rows[#rows + 1] = {"Recovery spell", actions[session.rotation.recovery].name}
                for _, rune in ipairs(session.rotation.runes) do
                    rows[#rows + 1] = {rune:gsub("^%l", string.upper) .. " weaves", session.runes and session.runes[rune] or "Checking"}
                end
            end
        end
        return options.statusBox("GrindSC", options.version, rows)
    end
    say("grindsc start | stop | status | help | share [on|off] | autotrain [on|off] | circle [on|off] | target <name>. Prepare Healer's Touch and Vigor Touch or Chi Strike and Spirit Vigor near Ragarn's Runes.")
end

return grind
