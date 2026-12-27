# Usage

## Shortcuts

- `CTRL+F1` - Open main menu
- `CTRL+F2` - Open quick-access menu
- `ESC` - Back/menu


## User interfaces

Use `--shell <name>` to select the user interface:

- `card` - The default interface
- `minimal` - A plain interface to test the session without the default interface
- `xmb` - An interface with categories on a horizontal and items on a vertical axis. Most of its
  entries are examples that do nothing yet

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
