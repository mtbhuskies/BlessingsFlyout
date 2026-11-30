# Blessings Flyout

Brings back the Paladin **Blessings** flyout from the WoW: Forever beta: one action bar button that opens a row of every blessing you've learned.

![The Blessings flyout opening from an action bar slot](screenshots/action-bar.png)

## Screenshots

The flyout open, with every learned blessing in a row:

![The Blessings flyout open](screenshots/flyout-open.png)

Without the macro on a bar, a floating Blessings button is shown instead:

![The floating Blessings button and its tooltip](screenshots/floating-button.png)

## Features

- One action bar slot for all your blessings: Might, Kings, Wisdom, Freedom, Protection, Sacrifice and the Greater Blessings
- Shows only the blessings you've learned, and always casts the highest rank
- Works in combat
- The button's icon changes to the last blessing you cast
- Takes your normal action bar keybind
- The flyout can open up, down, left or right

## Install

1. Download the latest release.
2. Unzip it into `World of Warcraft\_forever_\Interface\AddOns\`, so you have an `AddOns\BlessingsFlyout` folder.
3. Restart the game or type `/reload`.

## Use

1. On your Paladin, type `/bfly macro`. A **Blessings** button lands on your cursor.
2. Drop it into any action bar slot.
3. Click the slot (or press its keybind) to open the flyout, then click a blessing to cast it.

The button is a character macro named "Blessings". Don't rename or delete it.

## Commands

| Command | What it does |
| --- | --- |
| `/bfly macro` | Put the Blessings button on your cursor to drop on a bar |
| `/bfly up` / `down` / `left` / `right` | Which way the flyout opens |
| `/bfly scale 1.2` | Size of the flyout buttons (0.5 to 2) |
| `/bfly reset` | Reset direction, size and position |

## Notes

- The flyout opens from Blizzard's own action bars. With Bartender, ElvUI or Dominos the button still works, but the flyout opens from a separate floating button (shift-drag to move it).
- The icon on the bar updates after combat if you cast a blessing mid-fight.
- To leave a blessing out, delete its line from the `BLESSINGS` list at the top of `BlessingsFlyout.lua`.
