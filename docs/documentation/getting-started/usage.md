# Usage

## Shortcuts

- `CTRL+F1` - Open main menu
- `CTRL+F2` - Open quick-access menu
- `ESC` - Back/menu


## User interfaces

Use `--shell <name>` to select the user interface:

- `card` - The default interface
- `minimal` - A plain interface to test the session without the default interface
- `xmb` - An interface with categories on a horizontal and items on a vertical axis

## Controls of the XMB interface

The `xmb` interface uses the buttons of the PS3. The names of the buttons describe
where they are, so Triangle is the upper button on every controller.

| Button            | Keyboard       | Function                                            |
| ----------------- | -------------- | --------------------------------------------------- |
| D-pad, left stick | Arrow keys     | Move the selection. Left also closes a submenu.     |
| Cross             | Enter          | Enter                                               |
| Circle            | Escape         | Back                                                |
| Triangle          | `O`, menu key  | Open or close the options of the selected item      |
| PS                |                | Switch between a game and the menu                  |
| PS, held          |                | Turn off the system                                 |

Square groups games on the PS3. It has no function here until this feature exists.
L1, R1, L2, R2, L3, R3, Start, Select and the right stick have no function in the
menu of the PS3 either.

## Options of a game

In the `xmb` interface, press Triangle while a game is selected. A hint in the lower
right corner appears for a moment if the selected item has options.

- `Start` - Launch the game
- `Resolution` - The size of the screen that the game sees. It is saved for each
  game and used the next time that the game is launched.
- `Information` - The title, source, command and identifier of the game

`Default` does not change the resolution and `Native` uses that of the Gamescope
output. Gamescope scales the picture to the output and keeps its aspect ratio
unless it was started with another scaler. A resolution above that of the output is
scaled down. The user interface keeps its own resolution.

Limitations:

- This needs Gamescope with a separate XWayland server for games
  (`--xwayland-count 2`). Otherwise the menu shows `Unavailable`.
- On a desktop, start Gamescope with `--force-composition`. Without it, a window outside of the
  screen can end the whole session.
- Games that use Wayland directly are not affected. They always see the output of
  Gamescope.
- All running games share one resolution. A game that is launched while another one
  is running uses the current resolution.
- A game can still choose another resolution in its own settings.
- Steam games have not been tested. If Steam is already running outside of
  Gamescope, it starts the game there and the resolution has no effect.
- The setting of a game from a `.desktop` file belongs to the path of that file. It
  starts again at `Default` if the file is moved or renamed.

## Game backgrounds

The `xmb` interface shows the background of a game one second after it was selected. The image
fills the screen, so its edges are cut off if it has another aspect ratio. Images that are
narrower than 1280 pixels are not used. Games without a background keep the animated one.

The backgrounds of Steam games are the wide images from the library of Steam. An image that you
have chosen there is preferred. Nothing is downloaded, so an image is missing if Steam has not
loaded it yet. Shortcuts only have a background if you have chosen one in Steam.

## Steam overlay

Steam games that are started by OpenXMBUI do not have the overlay of Steam, so `Shift+Tab` does
not open it. Steam on the desktop and its settings are not affected.

Functions that need the overlay may not be available in games:

- invitations and the friends list
- purchases inside of games, and pages of the store or the web that a game opens
- screenshots of Steam, and notifications in the picture of the game, like achievements

If a game needs one of these, set `OPENXMBUI_STEAM_OVERLAY=1` in the environment of OpenXMBUI
before it starts Steam. This applies until Steam is closed.

## Games of RPCS3

Games of an installed RPCS3 are shown next to other games, and start without the window of
RPCS3. Its settings, the settings of each game and installed updates are used as usual.
OpenXMBUI does not change anything in the folders of RPCS3.

RPCS3 is found by its desktop entry, or as `rpcs3` in the `PATH`. If there are several, one
that was used before is preferred, and desktop entries of the user come first. To use another one, add its path to `settings.cfg`:

    [library.rpcs3]
    executable="/path/to/rpcs3.AppImage"

These games are found, if RPCS3 lists them as well:

- games on the virtual hard disk (`dev_hdd0/game`)
- games in `games.yml`, which can be disc folders, ISO images or folders of hard disk games

Add new discs in RPCS3 first, and then use `Reload Library`. Updates, DLC, game data, saves and
applications like video services are not shown. Digital manuals are separate games for RPCS3, so
they are shown. Hide them with `Visible Games` if you do not need them.

A game is identified by its title ID, like `BLES00001`. If its folder on the hard disk has
another name, the name is added. Titles and artwork use the language that is set in RPCS3.
`ICON0.PNG` is the icon and `PIC1.PNG` the background. Images that were chosen in RPCS3 are
preferred, followed by those of an update. `PIC0.PNG` replaces the title while it is
visible. `ICON1.PAM` and `SND0.AT3` are not used yet.

ISO images are not mounted. Only `ICON0.PNG`, `PIC0.PNG` and `PIC1.PNG`, and their versions in
the language of RPCS3, are copied from them to
`~/.local/share/openxmbui/cache/library/rpcs3`. This happens
when the library is loaded, and only once unless the ISO image changes. Copies that are not
needed anymore are removed the next time. They remain if RPCS3 itself is removed, but the folder
can be deleted at any time. Images that are encrypted on the disc are not copied.

Limitations:

- RPCS3 can only run once for each user. If it is already running, it shows a message and the
  game does not start. The running one is not closed.
- Only the main game of a disc with several games is shown.
- PS1, PS2 and PSP games, trials that need to be unlocked, and discs in a drive are not supported.
- Encrypted ISO images are only shown if their metadata is readable. They are shown even if RPCS3
  does not have their key, and it shows an error when they start.
- The Flatpak version is detected, but has not been tested with isolated controllers.

## File Locations

OpenXMBUI stores its configuration in
`~/.local/share/openxmbui`. It does not read or change the files of an existing
OpenGamepadUI installation in `~/.local/share/opengamepadui`.

    ~/.local/share/openxmbui
    ├── boxart                     # Manually placed box art
    ├── cache                      # Cache directory
    ├── data                       # Data directory for gamepad profiles, etc.
    ├── logs                       # Log files
    ├── plugins                    # Installed plugins
    ├── settings.cfg               # Main configuration file
    └── themes                     # Custom user themes

The control pipe is `/run/user/<uid>/openxmbui/openxmbui-0`. Links that start
with `openxmbui://` are sent to it, e.g. `openxmbui://run/<game name>`.

## Manually adding library entries

OpenXMBUI automatically looks for games in `~/.local/share/applications` for any software with the `Game` category. To manually
add a library entry, you can create a `.desktop` file in this
location with the command to execute.

Example:

```title="~/.local/share/applications/Atomic Owl.desktop"
[Desktop Entry]
Name=Atomic Owl
Exec=steam steam://rungameid/3159870
Terminal=false
Type=Application
Categories=Game;
```
