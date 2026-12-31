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
function registerAnonymousEventHandler() return 1 end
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
