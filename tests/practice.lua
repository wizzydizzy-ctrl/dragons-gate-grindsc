-- Run against the built package with a clock, simulated GMCP and a private save directory.
local now, tick, receive, queue, output = 1000, nil, nil, {}, ""
local vitals = {hp=186, hp_max=186, fatigue=20, weapon_readied=false, roundtime=0}
local room = {num=9802}
gmcp = {Char={Status={name="Tester", class="Cleric"}, Vitals=vitals}, Room={Info=room, Players={}}}
lfs = {mkdir=function() end, attributes=function() return "directory" end}
function getEpoch() return now end
function getMudletHomeDir() return arg[2] end
function echo(s) output = output .. s end
function tempTimer(_, fn) tick = fn; return 1 end
function killTimer() tick = nil end
function tempRegexTrigger(_, fn) receive = fn; return 1 end
local handlers = {}
function registerAnonymousEventHandler(event, fn) handlers[event]=fn; return 1 end
function killAnonymousEventHandler() end
function killTrigger() end
function send(cmd) queue[#queue+1] = cmd end
assert(loadfile(arg[1]))()
local sc = DGCombatPackages.entries.GrindSC
local function reply(...)
    for _, line in ipairs({...}) do matches = {"",line}; receive() end
end
local function advance()
    now = now + 0.25
    if tick then tick() end
end
local function expect(cmd, dest)
    for i=1,90 do if queue[1] then break end; advance() end
    local got = table.remove(queue, 1)
    assert(got == cmd, "expected "..cmd.." got "..tostring(got)..output)
    if dest then room.num = dest end
end
local function corridors(a,b)
    expect("info runespells")
    reply("You have prepared the following corridors...", a,b,">")
end
local function heart()
    corridors("1          Healer's touch       (heal    )[N] 309","2          Vigor touch          (vigor   )[N] 1430")
end
local function runes(h,v)
    expect("info magick")
    reply("You have the following elemental runes available to you...",
          "   heal        -  "..h.." weaves remain   holy        - 100 weaves remain",
          "   translocation - 100 weaves remain   vigor       -   "..v.." weaves remain",">")
end
local function view()
    expect("look"); reply("Obvious exits: north* south*.")
end
local function weave(delay)
    reply("Weaving those runes cost you 3 FPs.", "["..delay.." sec. delay]",">")
    for _=1,delay*4 do advance() end
    assert(#queue == 0)
end
sc.run("start")
expect("skill"); reply(" Spellcasting              585    8")
heart(); runes(1,10); view()
expect("invoke 1 at Tester"); weave(3)
runes(0,10)
expect("go door",1637)
expect("shop renew heal"); reply("The heal rune has been renewed as requested.")
runes(100,10)
expect("shop renew vigor"); reply("The vigor rune has been renewed as requested.")
runes(100,100)
expect("go door",9802)
vitals.fatigue=19
view(); expect("invoke 2 at Tester"); weave(4)
vitals.fatigue=34
reply("The bluish glow upon your fingertips slowly fades away.")
expect("invoke 1 at Tester")
sc.run("status")
assert(output:find("Heal weaves") and output:find("Vigor Touch") and not output:find("Disruption weaves"))
weave(3)
reply("You now feel prepared to train further in Spellcasting.")
expect("north",9801); expect("north",9800); expect("go gate",9804)
expect("go arch",1636); expect("south",1635)
expect("train raise 54")
reply("There you are given advanced instruction in the Spellcasting skill until your return.",
      "As this character is out-of-play until tomorrow...")
assert(not sc.isRunning())
sc.run("start"); expect("skill"); reply("Spellcasting 600 9")
heart(); runes(99,99)
expect("north",1636); expect("go arch",9804); expect("go gate",9800)
expect("south",9801); expect("south",9802); view()
expect("invoke 1 at Tester"); sc.run("stop")

-- Fresh HUD reports and nonstandard slots, including a rank-one Heart Cleric.
local snapshot = {skills={items={{name="Spellcasting", remain=25, level=1}}},
                  runes={items={{name="Heal", remaining=11}, {name="Vigor", remaining=0}}}}
local updated = {skill=now, ["info magick"]=now}
DGHUD={controller={last_state={character={name="Tester"}}, quiet_refresh={updated=updated}, collector={snapshot=snapshot}}}
sc.run("start")
corridors("6 Healer's touch (heal )[N] 5", "4 Vigor touch (vigor )[N] 2")
expect("go door",1637)
expect("shop renew vigor"); reply("The vigor rune has been renewed as requested.")
snapshot.runes={items={{name="Heal", remaining=11},{name="Vigor", remaining=100}}}
updated["info magick"]=now
expect("go door",9802); view()
expect("invoke 6 at Tester"); weave(3)
snapshot.skills={items={{name="Spellcasting", remain=0, level=1}}}
updated.skill=now
expect("north",9801)
sc.run("stop"); room.num=9802; DGHUD=nil

-- Hand still uses its own two spells. Never mix the two paths.
sc.run("start"); expect("skill"); reply("Spellcasting 500 4")
corridors("3 Chi strike (strike )[N] 20","7 Spirit vigor (vigor )[N] 10")
expect("info magick")
reply("You have the following elemental runes available to you...",
      "disruption - 33 weaves remain   vigor - 88 weaves remain",">")
view(); expect("invoke 3 at Tester"); weave(5)
vitals.fatigue=3; expect("invoke 7 at Tester"); sc.run("stop")
sc.run("start"); expect("skill"); reply("Spellcasting 500 4")
corridors("1 Healer's touch (heal )[N] 20","2 Spirit vigor (vigor )[N] 10")
assert(not sc.isRunning() and #queue==0)
sc.run("autotrain off"); sc.run("start"); expect("skill"); reply("Spellcasting 0 8")
advance(); assert(not sc.isRunning() and #queue==0)
print("PASS: Heart, Hand, timing, HUD, slots, renewal boundary, trainer, return, incomplete pair and auto-train off")

-- Circle settings and the named partner are private to the current character.
local function occupants(line)
    expect("look"); reply(line, "Obvious exits: north* south*.")
end
local function players(names)
    gmcp.Room.Players=names
    handlers["gmcp.Room.Players"]()
end
local function reload()
    assert(loadfile(arg[1]))()
    sc=DGCombatPackages.entries.GrindSC
end
local function practiceCircle()
    sc.run("start"); expect("skill"); reply("Spellcasting 500 11"); heart()
end
sc.run("autotrain on"); sc.run("cir")
sc.run("target tester"); sc.run("target Partner extra"); sc.run("target test;look")
sc.run("start")
assert(not sc.isRunning() and #queue==0)
sc.run("tar partner")
reload()
output=""; sc.run("status")
assert(output:find("Partner") and output:match("Circle +ON") and output:match("Room sharing +OFF"), output)
practiceCircle(); runes(1,10)
occupants("In the room is Partnered the Leuian.")
for i=1,16 do players({}); advance() end
assert(#queue==0)
players({{name="Partner Example"},{name="Visitor"}})
occupants("In the area are Partner the Leuian and Visitor the Draco.")
players({Partner=true})
vitals.fatigue=2
for i=1,10 do advance() end
assert(#queue==0)
vitals.fatigue=3
expect("invoke 1 at Partner")
weave(3)
local snapshotCircle=sc.pauseForUpdate()
reload()
sc.resumeAfterUpdate(snapshotCircle)
runes(0,10)
expect("go door",1637)
expect("shop renew heal"); reply("The heal rune has been renewed as requested.")
runes(100,10)
expect("shop renew vigor"); reply("The vigor rune has been renewed as requested.")
runes(100,100)
expect("go door",9802)
players({})
view()
for i=1,8 do advance() end
assert(#queue==0)
reply("Partner just entered from the south.")
occupants("In the room is Partner the Leuian.")
expect("invoke 2 at Partner")
weave(4)
reply("The bluish glow upon your fingertips slowly fades away.")
vitals.fatigue=18
expect("invoke 1 at Partner")
weave(3)
reply("Partner just went south.")
view()
for i=1,10 do advance() end
assert(#queue==0)
players({"Partner"})
expect("invoke 2 at Partner")
reply("You don't have the required runes or charges.")
runes(97,98)
expect("invoke 2 at Partner")
weave(4)
reply("The bluish glow upon your fingertips slowly fades away.")
expect("invoke 1 at Partner")
weave(3)
reply("You are ready to train your skill in Spellcasting.")
expect("north",9801); expect("north",9800); expect("go gate",9804)
expect("go arch",1636); expect("south",1635)
expect("train raise 54")
reply("There you are given advanced instruction in the Spellcasting skill until your return.",
      "As this character is out-of-play until tomorrow...")
reload()
sc.run("start"); expect("skill"); reply("Spellcasting 600 12")
heart(); runes(96,97)
expect("north",1636); expect("go arch",9804); expect("go gate",9800)
expect("south",9801); expect("south",9802); view()
expect("invoke 2 at Partner")
weave(4); reply("The bluish glow upon your fingertips slowly fades away.")
sc.run("circle on")
expect("invoke 1 at Partner")
weave(3); sc.run("share on"); sc.run("target Newname")
players({{Name="Newname"},"Partner"})
view(); expect("invoke 1 at Newname")
weave(3); sc.run("circle off")
view(); expect("invoke 2 at Tester"); sc.run("stop")
gmcp.Char.Status.name="Another"
output=""; sc.run("status")
assert(output:match("Circle +OFF") and output:match("Circle target +Unset"),output)
gmcp.Char.Status.name="Tester"
reload(); output=""; sc.run("status")
assert(output:match("Circle +OFF") and output:match("Circle target +Newname"),output)
local old=assert(io.open(arg[2].."/DragonGateCombat/GrindSC/preferences-tester.txt","w"))
old:write("1 0\n"); old:close()
reload(); output=""; sc.run("status")
assert(output:match("Circle +OFF") and output:match("Auto%-train +OFF") and output:match("Room sharing +ON"),output)
print("PASS: circle alternation, presence, fatigue, retry, renewal, training, targeting and saved preferences")
