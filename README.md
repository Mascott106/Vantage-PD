# Vantage PD

![Vantage PD card art](Source/SystemAssets/card.png)

A little dice roller for the [Playdate](https://play.date). It flips coins, rolls everything from a d4 to a d100, and handles advantage and disadvantage for you.

## Controls

The first time you open it, a quick tutorial walks you through the basics.

| Button | What it does |
| --- | --- |
| A (or shake, if enabled) | Roll the die or flip the coin |
| Left / Right | Switch dice |
| Up | Turn advantage on or off |
| Down | Turn disadvantage on or off |

With advantage or disadvantage on, a second die slides out from behind the first and the top right corner shows an up arrow for advantage or a down arrow for disadvantage. Each roll throws both dice, and the one that counts is always on the left. The 3D d100 adds a second row instead, and either row can be the one that counts. Once they land, the number that doesn't count turns hollow. Natural 20s and natural 1s on the d20 get their own little celebration or shudder once the dice settle. Coins sit advantage and disadvantage out, and switching dice turns it back off.

## Settings

Press the Playdate's Menu button for quick toggles (**dark mode** and **shake**) or pick "settings" for the full list:

- Dark mode
- 3D or 2D dice
- How many recent rolls show in the top left corner, up to 9. It starts at 0, which is off. An A or D after a roll means it had advantage or disadvantage
- Whether each roll's pitch and volume vary a bit
- Navigation sounds for switching dice, toggling advantage/disadvantage, and moving through menus
- Shake to roll (off by default to save battery)
- Whether the app remembers your last die

Up and Down move around, Left, Right or A change things, and B takes you back to your dice. Your choices are saved for next time. If you want another look at the tutorial, pick "Replay tutorial" and press A. "Credits" is right below it.

## The dice

Each one is a little 3D wireframe that tumbles when you roll it and lands with the number facing you, sitting a bit differently each time.

| Die | Shape |
| --- | --- |
| Coin | Circle with a thick edge |
| d4 | Pyramid with 4 triangles |
| d6 | Cube |
| d8 | Two square pyramids stuck together |
| d10 | 10 kites that meet at a point on each end |
| d12 | 12 pentagons |
| d20 | 20 triangles |
| d100 | Two d10s |

For the d100, the left die is the tens and the right one is the ones. The real result is the big number between them, so there's no math to do. A 00 and a 0 make 100.

If you'd rather keep it simple, switch to 2D dice in the settings. Those are flat shapes, picked to be easy to tell apart, and the d100 is one big circle.

## Building it

You'll need the [Playdate SDK](https://play.date/dev/), with `PLAYDATE_SDK_PATH` pointing to it and its `bin` folder on your PATH. On Windows, `ADD_ENV_VARIABLE.cmd` can set that up for you. Just change the SDK path at the top of the file to yours first.

In VS Code or Cursor, run the default build task (Ctrl+Shift+B) to build the app and open it in the Simulator. From a terminal, use one of these in the project folder:

```powershell
# Windows
& ".\Build and Run (Simulator).ps1"
```

```bash
# Linux
./build_and_run.sh build
```

The finished `.pdx` lands in `Builds`. To get it on a real Playdate, open it in the Simulator and upload it to your device from there, or [sideload it](https://play.date/account/sideload/) through your Playdate account.

## Releases

Ready-made builds live on the [Releases page](https://github.com/Mascott106/Vantage-PD/releases). Grab the zip and sideload it, no SDK needed.

To put out a new one, bump `version` and `buildNumber` in `Source/pdxinfo`, commit and push, then push a matching tag:

```bash
git tag v1.0
git push origin v1.0
```

GitHub builds it and publishes the release from there.

## Tinkering

The dice live in `Source/main.lua`, their 3D shapes and sizes are in `Source/polyhedra.lua`, the 2D ones are in `Source/flatdice.lua`, the settings menu is in `Source/settings.lua`, the tutorial steps are at the top of `Source/tutorial.lua`, the synthesized navigation and critical chimes are in `Source/navsound.lua`, and accelerometer shake detection is in `Source/shake.lua`. The spinning d20 it opens with is in `Source/welcome.lua`. The values near the top of `main.lua` cover dice spacing, the d100's layout, roll timing, sounds and how much their pitch varies, fonts, and the on-screen prompts.

The launch animation is drawn by `Art/launch_animation.py` using the card art. If you change the card, run `python Art/launch_animation.py` to redraw it. `Source/intro.lua` handles the last bit, where the app opens up from the die.

## Maybe someday

- [ ] Custom dice combinations
- [ ] Saved favorites

## AI Disclosure

This project was built using Cursor as a way to begin to familiarize myself with that coding platform on a personal project, as well as interfacing with the Playdate hardware.

## License

The code is [MIT](LICENSE), so do what you like with it, just keep the copyright notice.

The art is [CC BY-NC-SA 4.0](Art/LICENSE.md). Share it and remix it, just give credit, keep it non-commercial, and use the same license.

## Credits

A few pieces came from other people, and they keep their own licenses:

- Coin flip sound: [Coin Flip](https://freesound.org/people/bone666138/sounds/198877/) by bone666138, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), edited for the app
- Dice roll sound: [D20 Rolling](https://freesound.org/people/SeanMPorio/sounds/441841/) by SeanMPorio, [CC0](https://creativecommons.org/publicdomain/zero/1.0/)
- d20 artwork: [Twenty sided dice](https://commons.wikimedia.org/wiki/File:Twenty_sided_dice.svg) by wirelizard, [CC0](https://creativecommons.org/publicdomain/zero/1.0/)
- Font: Roobert, from the Playdate SDK, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- Logo lettering: [League Spartan](https://www.theleagueofmoveabletype.com/league-spartan) by The League of Moveable Type, [SIL Open Font License](https://openfontlicense.org/)
