# Dragon’s Gate GrindSC

GrindSC practices Spellcasting for **Hand Clerics** in Mudlet. It casts Chi Strike on your character, uses Spirit Vigor when fatigue falls below 20, and visits Ragarn’s Runes to renew Disruption or Vigor when either rune runs out.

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
grindsc stop
```

The bare command starts or stops the session. You can also use `grindsc start`.

`grindsc share` toggles room sharing. Use `grindsc share on` or `grindsc share off` to set it directly, and `grindsc status` to check it. Sharing starts off when the package loads and carries over if an active GrindSC session resumes after an update.

## Requirements

- A Hand Cleric with Spellcasting rank 2 or higher, GMCP enabled, and **Chi Strike** and **Spirit Vigor** prepared in any corridor slots.
- A free weapon hand. A shield can stay readied.
- Disruption and Vigor runes and enough coin for renewals and the Mages Guild training fee.

## Practice and renewal

- Checks the prepared corridors and rune counts at startup. It waits for each Chi Strike’s roundtime before the next cast. The game can reject the buff as already active and still award practice.
- Casts Spirit Vigor below 20 fatigue, with at least 3 fatigue available to pay for the spell. It waits for the result before moving or casting again.
- Confirms a rune is empty before walking to the shop. While there, it also renews the other rune if it has five or fewer weaves left. It confirms each refill before leaving.
- Uses recent DGHUD rune and Spellcasting reports when available. If a needed report is missing or stale, GrindSC can request it directly.
- At zero Spellcasting uses, walks to the Mages Guild trainer and sends `train raise 54`. It confirms the new rank before returning and resuming. If the game sends you to the menu for timed training, log back in on that character after training finishes. GrindSC saves the return route and resumes from the trainer.
- Waits for a clear practice spot. With sharing on, other players can stay in the room while you practice. GrindSC still waits if it sees a monster, and stops on damage or if a route, renewal, or training reply cannot be confirmed.
- Works with AutoLight if it is installed and the room is too dark for the practice check.

## Updates

```text
grindsc check
grindsc update
grindsc rollback
```

Use `grindsc status` to check the activity, last reported uses, and remaining weaves. With Dragon’s Gate Core 0.1.1 or later, GrindSC is also included in `dgcore status` and `dgcore update`.
