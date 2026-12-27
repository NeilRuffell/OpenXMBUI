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

## Options of a game

In the `xmb` interface, press Triangle (Y on other controllers), `O` or the menu
key while a game is selected:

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
- Games that use Wayland directly are not affected. They always see the output of
  Gamescope.
- All running games share one resolution. A game that is launched while another one
  is running uses the current resolution.
- A game can still choose another resolution in its own settings.
- Steam games have not been tested. If Steam is already running outside of
  Gamescope, it starts the game there and the resolution has no effect.
- The setting of a game from a `.desktop` file belongs to the path of that file. It
  starts again at `Default` if the file is moved or renamed.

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
