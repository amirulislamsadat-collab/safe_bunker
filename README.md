# Operation: Safe Bunker

A turn-based game for the 8086, written in assembly and made to run in Emu8086. Two soldiers race across a minefield to reach the only bunker before an air raid starts. You can play against a friend or against the computer.

```
ROUND 1    Air raid in 20 turns     Bunker at step 50
S  C  .  2  m  .  .  ?  m  ?
?  ?  .  ?  ?  ?  ?  1  ?  ?
?  ?  ?  ?  ?  ?  ?  ?  ?  ?
?  ?  ?  ?  ?  ?  ?  ?  ?  ?
?  ?  ?  ?  ?  ?  ?  ?  ?  E
----------------------------------------------------------------------------
  Rafi                   |  > Mitu                      m mine: 5 back
  Step      18           |    Step      4               M mine: 10 back
  Lives     3            |    Lives     2               S seal: 4 moves
  Coins     20           |    Coins     10              B bonus: 5 ahead
  Seal      0            |    Seal      0               C crate: 10 coins
  Shield    ready        |    Shield    ready           Z safe zone
  Re-roll   used         |    Re-roll   ready           E bunker
  Dodge     1            |    Dodge     2               ? unknown
----------------------------------------------------------------------------
Press any key to roll the dice...

Rafi: dice 5
Moved to 18. Supply crate: +10 coins.
Mitu: dice 2
Moved to 9. Small mine! Lost 1 life, back to 4
```

## How to run

1. Open `CSE341_08_Group12.asm` in Emu8086.
2. Click "emulate", then "run".
3. Choose a mode from the menu, type the names and pick a 50 or 100 step battlefield.

Press Enter after a name. Everything else is a single key press. Option 3 in the menu shows the rules inside the game.

## Rules

Each turn you roll a dice, see where it would take you, and then decide what to do before moving. The map starts hidden and is shuffled again every round. Any step that someone lands on or scouts stays visible to both soldiers.

You win a round if you reach the bunker first or if the other soldier loses all 3 lives. If the air raid starts before that, the soldier closest to the bunker wins. The first to win 2 rounds is the champion.

### On the map

| Symbol | What it does |
| --- | --- |
| `m` | Small mine: 5 steps back and 1 life lost |
| `M` | Heavy mine: 10 steps back and 1 life lost |
| `S` | Seal: mines and airstrikes can't hurt you for 4 moves |
| `B` | Bonus: 5 steps forward, and it never drops you on a mine |
| `C` | Supply crate: 10 coins |
| `Z` | Safe zone: no airstrike here, and you never get pushed back past it |
| `E` | The bunker |

### On your turn

Both soldiers start the match with 20 coins.

| Option | Cost | What it does |
| --- | --- | --- |
| Boost | 10 or 20 coins | Adds 1 or 2 to the dice, once per turn |
| Re-roll | 1 free per round | Throws the dice again |
| Shield | 1 free per round | Stops the next mine |
| Airstrike | 15 coins | Sends the enemy 5 steps back |
| Scout | 10 coins | Uncovers the next 6 steps |
| Dodge | 2 free per round, then 20 coins | You stay where you are, and no airstrike can hit you until your next turn |

Winning a round gives 20 coins, and every life you have left is worth 5 more. Coins carry over to the next round, so it can be worth saving them.

## About the code

The whole game is in one file, about 1,360 lines. The map, positions, lives and coins are arrays, with index 0 for player 1 and index 1 for player 2. The stack is used to print numbers and to swap the two soldiers after each turn. Everything else is split into procedures, with a few macros for printing.

The dice comes from the system clock (`INT 21h`, `AH=2Ch`). During a round only the parts of the screen that changed are printed again, which keeps it quick enough in the emulator.

`Safe_Bunker_Updated.docx` has the full design with all 9 features.
