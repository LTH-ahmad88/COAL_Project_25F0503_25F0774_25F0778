# COAL_Project_25F0503_25F0774_25F0778
# Super Mario Engine

**EL2003 — Computer Organization and Assembly Language (COAL)**  
Semester Project | 16-bit x86 Assembly | NASM and DOSBox

## Overview

A single-level, side-scrolling Mario-style platform game for DOS. The objective is to reach the flag pole before the timer expires while avoiding enemies and pits, collecting coins and using mushroom power-ups. The game uses VGA Mode 13h, embedded graphical models, a scrolling tile map and interrupt-driven input and timing.

## Team members

Complete the roll numbers and actual module contributions before submission. Use the full official names if different from the title-screen names.

| Name | Roll number | Modules built |
| --- | --- | --- |
| M Ahmad | [Enter roll number] | [Enter actual modules] |
| M Inshal | [Enter roll number] | [Enter actual modules] |
| Abdul Basit | [Enter roll number] | [Enter actual modules] |

## Repository files

```text
mario.asm    Main assembly source, including all models and level data
MARIO.COM    Compiled DOS executable
build.bat    Windows batch file for assembling the source
README.md    Project documentation
```

All game code and data are contained in `mario.asm`. No external model files or assembly include files are needed.

## Build instructions

Requirements: NASM installed on Windows and available on PATH, and DOSBox installed for running the game. Rename the downloaded source to `mario.asm` if it has a timestamp in its filename. Keep the four repository files in the same folder.

Open Windows Command Prompt in the project folder and run:

```bat
nasm -v
build.bat
```

The batch file executes the following assembly command:

```bat
nasm -f bin mario.asm -o MARIO.COM
```

If NASM is not recognized, add its installation directory to Windows PATH and reopen Command Prompt. Check that the build completes successfully before running the executable.

## Run instructions

Open DOSBox and enter the following commands. Replace `C:\COAL_Project` with the actual Windows project folder.

```text
mount c "C:\COAL_Project"
c:
MARIO.COM
```

The supplied executable can be run directly in DOSBox without rebuilding, but rebuild it whenever the source changes. Use Windows Command Prompt for `build.bat`, not DOSBox.

## Controls

| Key | Action |
| --- | --- |
| Left arrow | Move left |
| Right arrow | Move right |
| Left Shift + arrow | Run |
| Space | Jump; hold for a higher jump |
| Up / Down | Select START or EXIT on the title screen |
| Enter | Confirm menu selection or return to title from a result screen |
| P | Pause / resume |
| Esc | Return to title from gameplay or pause; quit from title |

### Debug and test keys

| Key | Where | Action |
| --- | --- | --- |
| C | Title screen | Display the 47-colour palette test; press a fresh key to return |
| F1 | Playing | Set the remaining time to 5 seconds for timeout testing |
| F2 | Playing | Set coins to 99 so the next coin tests the extra-life rule |

## Gameplay rules

- Start with 3 lives, 1 health point and 300 seconds. Mushrooms grant Super Mario form with 2 health points. The hearts show health, not the remaining lives.
- Coins award 200 points; every 100 coins grants an extra life. A mushroom awards 1,000 points.
- Small Mario cannot break bricks; Super Mario breaks them for 50 points.
- Stomping enemies awards increasing chain points: 100, 200, 400, 500, 800, 1,000, 2,000, 4,000, 5,000 and 8,000, followed by extra lives.
- Kicking a stationary shell awards 400 points; a moving shell defeating a walking enemy awards 500 points.
- Super Mario shrinks when hurt and receives temporary invulnerability. Damage to Small Mario, a pit fall or timeout causes death.
- The flag pole awards 100–5,000 points depending on contact height. Level completion adds remaining time multiplied by 50.
- Score is capped at 999,999 and lives at 99. After a life is lost, the level and timer reset while score and coins are retained. A new game resets all three counters.

## Memory management and implementation choices

The program uses the DOS `.COM` format with `ORG 100h`. Code, constants, variables, models, font and map data share the program segment. A private 2,048-byte stack is reserved at the end of the source. At startup the program changes to this stack and shrinks its DOS memory block using INT 21h, AH=4Ah.

The off-screen frame buffer is allocated separately with INT 21h, AH=48h. It requires 4,000 paragraphs (64,000 bytes), exactly enough for the 320 x 200 display at one byte per pixel. The returned segment is stored in `BufferSegment`. This avoids trying to fit a full frame and all game code in the same 64 KiB segment.

`ClearBuffer` clears the frame with `REP STOSW`. `RenderFrame` draws the map, visible entities, player and HUD. `PresentBuffer` transfers all 32,000 words to VGA memory at A000h:0000h using `REP MOVSW`. `ResetMap` uses `REP MOVSB` to restore the 720-byte working map from the original map.

The level is 60 x 12 tiles, each 16 x 16 pixels, giving a 960 x 192 pixel world. The camera moves right only and is limited to 640 pixels. Enemy records are 12 bytes each: six initial enemy slots and two mushroom slots, for eight records in total. Horizontal movement keeps whole-pixel positions and fractional parts separately; vertical movement uses 8.8 fixed point. The 32-bit score uses two 16-bit words and ADD/ADC.

The custom keyboard handler hooks INT 09h and tracks held keys plus fresh key events. The timer hooks INT 1Ch, chains to the previous handler and uses the normal BIOS tick rate of approximately 18.2 Hz. On exit, the original interrupt vectors and text mode are restored, the buffer is freed with INT 21h, AH=49h, and the program terminates through INT 21h, AH=4Ch.

## Game states

The `GameState` byte selects an entry in `StateTable` through an indexed jump.

| Value | State | Behaviour |
| --- | --- | --- |
| 0 | Title | START / EXIT selection and palette test |
| 1 | Playing | Process input, physics, enemies, items, clock and rendering |
| 2 | Paused | Freeze gameplay and timer until resumed or returned to title |
| 3 | Dying | Play death animation and deduct a life |
| 4 | Life lost | Show remaining lives, then reset the level |
| 5 | Win sequence | Slide down flag pole and award time bonus |
| 6 | Level complete | Show score, coins, remaining time, bonus and final score |
| 7 | Game over | Show final results and wait for Enter |
| 8 | Exit | Restore interrupts and video mode, free memory and exit |

## Module overview

| Module | Main responsibility |
| --- | --- |
| 1 | Program skeleton, constants, stack and buffer allocation |
| 2 | Video mode, palette, pixels, rectangles and colour test |
| 3 | Tile map, tile drawing, lookup and map reset |
| 4 | Model rendering, clipping, mirroring and player pose selection |
| 5 | Frame buffer clearing, rendering and presentation |
| 6 | Camera and one-way scrolling |
| 7 | Keyboard interrupt and key-state handling |
| 8 | Timer interrupt, frame timing and game clock |
| 9 | Player movement, jumping, acceleration and friction |
| 10 | Tile collisions, enemy contact and flag detection |
| 11 | Enemies, gravity, shells and enemy interactions |
| 12 | Blocks, coins, mushrooms and growth handling |
| 13 | Score, health, lives, decimal conversion and HUD |
| 14 | State dispatch, title, pause and result screens |
| 15 | Death, win, restart and clean exit |

## Deviations and implementation details

- The game uses the normal BIOS timer rate (approximately 18.2 ticks per second) rather than the suggested approximately 30 frames per second, avoiding PIT reprogramming. The clock accumulates elapsed PIT clocks to count seconds.
- Player physics constants are tuned to make elevated blocks and pipes accessible. The values below are in pixels per simulation tick (acceleration and gravity in pixels per tick squared). Appendix A.5 provides suggested values, not fixed requirements.

| Constant | Manual suggestion | Implementation |
| --- | ---: | ---: |
| Walk acceleration | 0.125 | 0.1875 |
| Friction | 0.0625 | 0.09375 |
| Maximum walk speed | 1.5 | 2.0 |
| Maximum run speed | 2.5 | 3.5 |
| Gravity | 0.25 | 0.375 |
| Jump start velocity | -5.5 | -8.5 |
| Jump cut-off | -2.0 | -2.0 |
| Maximum fall speed | 4.0 | 6.0 |

- A stomp bounce is -3 pixels/tick normally and -5 pixels/tick when Space is held.
- Tile IDs 13–18 represent the six parts of a tall pipe, extending the basic tile table to allow distinct tall pipe artwork.
- The rendering routine is named `DrawModel` rather than `DrawSprite` and accepts a height parameter so both Small Mario and Super Mario can share one renderer.

## Additional and bonus features

- Alternating standing and walking poses, with a separate jumping pose for both player forms (walking animation is listed as a possible bonus in Appendix C).
- Custom 47-colour VGA palette and in-game palette test.
- Embedded bitmap font and graphical health hearts.
- Runtime horizontal model mirroring, with no duplicate left-facing model data.

The palette test, hearts and mirroring are baseline project requirements or implementation details, not claimed as extra bonus credit. No sound effects, second level or persistent high score are implemented.

## Known limitations

- A mushroom collected in a confined space can temporarily use the lower 16 pixels for collision until full Super Mario clearance becomes available. A future improvement would resolve the full-size hitbox before displaying the larger form.
- Enemy updates are limited to a camera-relative activation range. An enemy moving beyond the right activation boundary can stop updating until the camera approaches it again. Persistent activation flags could improve this.
- Enemy vertical movement truncates fractional falling speed to whole pixels. A separate vertical fractional accumulator could improve accuracy.
- Only one released coin animation is tracked at a time. Rapidly hitting two coin blocks can replace the first animation, although points and coin counts are still awarded.
- Menu input uses a single event byte, so rapid successive presses can overwrite an unread event. A small input queue could preserve all events.

## Verification and academic integrity

The supplied `MARIO.COM` is 20,566 bytes and contains the same title-screen team text as the supplied source. A fresh native NASM rebuild and the 17 live-demo tests in Section 7.7 should be completed locally; this documentation does not certify that those tests passed or that the binary exactly matches a fresh assembly.

This README is an AI-assisted documentation draft based on the supplied code. The reference implementation has also received AI assistance. Section 7.1 of the project manual prohibits AI-generated code submissions; confirm compliance with the instructor and replace this reference with independently authored work as required. Do not claim unverified authorship, contributions or test results.

## References

- EL2003 COAL Semester Project — Super Mario Engine, project manual, Sections 5–7 and Appendices A and C.
- Belal Hashmi, *Assembly Language Programming*, Chapters 1–8.

Add any additional sources actually used by the team.
