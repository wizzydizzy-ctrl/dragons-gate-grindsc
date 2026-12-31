local config, makeEngine, makeUpdater, makeDigest, makeStatusBox, makeAbbreviations, makeCoreClient = ...
local coreClient = makeCoreClient and makeCoreClient()
local name = "GrindSC"
local root = getMudletHomeDir() .. "/DragonGateCombat"
local package = {
    name = name, commandName = "grindsc", version = config.version,
    repository = config.repository, directory = root .. "/" .. name,
}

DGCombatPackages = DGCombatPackages or { entries = {} }
local entries = DGCombatPackages.entries

function package.say(message)
    echo("\n[GrindSC] " .. message .. "\n")
end

function package.ensureDirectory()
    lfs.mkdir(root)
    lfs.mkdir(package.directory)
    return lfs.attributes(package.directory, "mode") == "directory"
end

local digest
local function hash(bytes)
    digest = digest or makeDigest()
    return digest.hex(bytes)
end
local updater = coreClient and coreClient.updater(package, makeUpdater, { hex = hash })
    or makeUpdater(package, { hex = hash })

if entries[name] and not config.version then return entries[name].run("update") end

if not config.version then
    function package.isRunning() return false end

    function package.installFirst(path, version)
        local ok, reason = installPackage(path)
        local entry = entries[name]
        if ok and not reason and entry and entry.version == version then
            return entry.say("Installed version " .. version .. ". Use grindsc help.")
        end
        package.say(tostring(reason or "The GrindSC runtime did not load."))
    end

    return updater.fetch("update")
end

if entries[name] then entries[name].dispose() end
local function trainingPath(player)
    return package.directory .. "/training-" .. player:lower() .. ".txt"
end

local function savedTraining(player)
    if type(player) ~= "string" or not player:match("^[A-Za-z][A-Za-z'%-]*$") then return end
    local file = io.open(trainingPath(player), "r")
    if not file then return end
    local data = file:read(80)
    file:close()
    local home, rank = (data or ""):match("^(%d+) (%d+)\n$")
    if home then return {home = tonumber(home), rank = tonumber(rank)} end
end

local function saveTraining(player, home, rank)
    if not home then return not savedTraining(player) or os.remove(trainingPath(player)) end
    if not package.ensureDirectory() then return false end
    local path = trainingPath(player)
    local file = io.open(path .. ".tmp", "w")
    if not file then return false end
    local wrote = file:write(("%d %d\n"):format(home, rank))
    local closed = file:close()
    return wrote and closed and os.rename(path .. ".tmp", path)
end

local engine = makeEngine({
    statusBox = coreClient.call("statusBox", makeStatusBox()),
    version = package.version,
    say = package.say,
    savedTraining = savedTraining,
    saveTraining = saveTraining,
})
package.isRunning = engine.isRunning
package.pauseForUpdate = engine.pauseForUpdate
package.resumeAfterUpdate = engine.resumeAfterUpdate

function package.savePrevious(path, version)
    local archive = io.open(path, "rb")
    if not archive then return end
    local bytes = archive:read(10485761)
    archive:close()
    if not bytes or #bytes > 10485760 then return end
    local metadata = package.directory .. "/previous.json"
    local file = io.open(metadata .. ".tmp", "wb")
    if not file then return end
    local wrote = file:write(yajl.to_string({ version = version, sha256 = hash(bytes) }))
    local closed = file:close()
    if wrote and closed then os.rename(metadata .. ".tmp", metadata) end
end

function package.previous()
    local file = io.open(package.directory .. "/previous.json", "rb")
    if not file then return end
    local bytes = file:read(65537)
    file:close()
    if not bytes or #bytes > 65536 then return end
    local ok, value = pcall(yajl.to_value, bytes)
    if ok and type(value) == "table" then return value end
end

local abbreviate = coreClient.call("abbreviate", makeAbbreviations())
local commands = "start stop status/stats help check update rollback share"
local arguments = { share = "on off" }

function package.run(action)
    local problem
    action, problem = abbreviate(action, commands, arguments)
    if problem then return package.say(problem) end
    if action == "check" or action == "update" then return updater.fetch(action) end
    if action == "rollback" then return updater.rollback() end
    if action == "help" then package.say("grindsc check | update | rollback.") end
    return engine.command(action)
end

local uninstallHandler
function package.dispose()
    updater.cancel()
    engine.dispose()
    if uninstallHandler then killAnonymousEventHandler(uninstallHandler) end
    if entries[name] == package then entries[name] = nil end
end

entries[name] = package
uninstallHandler = registerAnonymousEventHandler("sysUninstallPackage", function(_, removed)
    if removed == name then package.dispose() end
end)
