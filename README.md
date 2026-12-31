# Dragon’s Gate GrindSC

GrindSC practices Spellcasting for **Heart and Hand Clerics** in Mudlet. It reads the prepared spells on your current character and casts on you using the actual corridor numbers.

| Cleric | Practice at 20+ fatigue | Recovery at 3–19 fatigue | Runes to renew |
| --- | --- | --- | --- |
| Heart | Healer’s Touch | Vigor Touch | Heal and Vigor |
| Hand | Chi Strike | Spirit Vigor | Disruption and Vigor |

With Healer’s Touch in slot 1 and Vigor Touch in slot 2, GrindSC sends `invoke 1 at <name>` for practice and `invoke 2 at <name>` for recovery. It practices even at full health.

## Install

Paste this line into the Mudlet command bar.

```lua
lua installPackage("https://github.com/wizzydizzy-ctrl/dragons-gate-grindsc/releases/latest/download/GrindSCInstaller.mpackage")
```

## Use

Start in the Herbalist or its garden, either room of Alroch’s Workshop, the nearby stretch of Magick Lane from the Herbalist to the Platform to Sa, or on the guild approach at Cobblestone Path or in the Mages Guild hallway or trainer room. GrindSC returns to your starting room. Starting inside Ragarn’s Runes uses the Herbalist garden as the practice spot.

```text
grindsc
grindsc status
grindsc share
grindsc autotrain
grindsc stop
```

The bare command starts or stops the session. You can also use `grindsc start`.

`grindsc share` toggles room sharing. Use `grindsc share on` or `grindsc share off` to set it directly. Each character starts with sharing off and remembers their choice across logins and updates.

`grindsc autotrain` toggles trips to the trainer. Use `grindsc autotrain on` or `grindsc autotrain off` to set it directly. Each character starts with auto-train on and remembers their choice. With auto-train off, GrindSC stops when Spellcasting is ready to train. `grindsc status` shows both settings.

## Requirements

- GMCP enabled and both spells for your path prepared in separate corridor slots. Heart requires Spellcasting rank 1. Hand requires rank 2.
- A free weapon hand. A shield can stay readied.
- Both runes for your path and enough coin for renewals and the Mages Guild training fee.

## Practice and renewal

- Checks the prepared corridors and rune counts at startup. It waits for each cast’s roundtime before the next cast. The game can reject the buff as already active and still award practice.
- Casts the recovery spell below 20 fatigue. Below 3 fatigue, it waits until you can pay for the spell. It waits for the result before moving or casting again.
- Confirms a rune is empty before walking to the shop. While there, it also renews the other rune if it has 10 or fewer weaves left. It confirms each refill before leaving.
- Uses recent DGHUD rune and Spellcasting reports when available. If a needed report is missing or stale, GrindSC can request it directly.
- With auto-train on, GrindSC walks to the Mages Guild trainer at zero Spellcasting uses and sends `train raise 54`. It confirms the new rank before returning and resuming. If the game sends you to the menu for timed training, log back in on that character after training finishes. GrindSC saves the return route and resumes from the trainer.
- Waits for a clear practice spot. With sharing on, other players can stay in the room while you practice. GrindSC still waits if it sees a monster, and stops on damage or if a route, renewal, or training reply cannot be confirmed.
- Works with AutoLight if it is installed and the room is too dark for the practice check.

## Updates

```text
grindsc check
grindsc update
grindsc rollback
```

Use `grindsc status` to check the activity, last reported uses, and remaining weaves. With Dragon’s Gate Core 0.1.1 or later, GrindSC is also included in `dgcore status` and `dgcore update`.
