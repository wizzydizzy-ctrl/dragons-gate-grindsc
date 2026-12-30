# Dragon’s Gate GrindSC

GrindSC practices Spellcasting for **Hand Clerics** in Mudlet. It casts Chi Strike on your character, uses Spirit Vigor when fatigue falls below 20, and visits Ragarn’s Runes to renew Disruption or Vigor when either rune runs out.

## Install

Paste this line into the Mudlet command bar.

```lua
lua installPackage("https://github.com/wizzydizzy-ctrl/dragons-gate-grindsc/releases/latest/download/GrindSCInstaller.mpackage")
```

## Use

Start in the garden outside the Herbalist on Magick Lane (room **9803**), or on the stretch of Magick Lane immediately north of the rune shop (room **9801**). GrindSC returns to the room you start in. Starting at Ragarn’s Runes or directly outside the shop uses the garden as the practice spot.

```text
grindsc
grindsc status
grindsc stop
```

The bare command starts or stops the session. You can also use `grindsc start`.

## Requirements

- A Hand Cleric with Spellcasting rank 2 or higher, GMCP enabled, and **Chi Strike** and **Spirit Vigor** prepared in any corridor slots.
- A free weapon hand. A shield can stay readied.
- Disruption and Vigor runes and enough coin for renewal. Only the depleted runes are renewed.

## Practice and renewal

- Checks the prepared corridors and rune counts at startup. It waits for each Chi Strike’s roundtime before the next cast. The game can reject the buff as already active and still award practice.
- Casts Spirit Vigor below 20 fatigue, with at least 3 fatigue available to pay for the spell. It waits for the result before moving or casting again.
- Confirms depleted charges before walking to the shop. It waits for the shop’s confirmation and refreshes the rune count before leaving.
- Waits for a clear practice spot when other players are present. It stops if attacked, a walk or renewal fails, or Spellcasting is ready to train. Training is manual.
- Works with AutoLight if it is installed and the room is too dark for the practice check.

## Updates

```text
grindsc check
grindsc update
grindsc rollback
```

Use `grindsc status` to check the activity, last reported uses, and remaining weaves. With Dragon’s Gate Core 0.1.1 or later, GrindSC is also included in `dgcore status` and `dgcore update`.
