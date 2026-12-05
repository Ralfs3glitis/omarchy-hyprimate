# Hyprimate for Omarchy

![Omarchy Hyprimate](preview.png)

Animated windows and workspaces for Omarchy. Windows open, move and close as
liquid, paper, cloth, smoke and more; workspaces switch by rotating, hopping
between planets, turning a cube or melting into lava. Pick a style from the bar.

The effects are [hyprimate](https://github.com/JustinBacher/hyprimate), a
Hyprland plugin by Justin Bacher. This Omarchy plugin builds it for your
system, loads it, and puts all its settings in a bar panel.

## What you get

- **8 window styles:** Liquid, Paper, Cloth, Swarm, Bubble, Smoke, Burn, Construction
- **4 workspace transitions:** Rotation, Planet hop, Cube, Lava
- **A bar panel** with every setting hyprimate offers. Changes apply instantly.
- **One-click build**, and a reminder to rebuild after Hyprland updates

## Requirements

- Omarchy with **Hyprland 0.57 or newer** (check with `hyprctl version`)
- A few minutes for the first build. The tools it needs are installed for
  you, which asks for your password.

## Install

1. Install the plugin from the [Omarchy plugin marketplace](https://plugins.omarchy.org), or run:

   ```bash
   omarchy plugin add https://github.com/Ralfs3glitis/omarchy-hyprimate --enable
   ```

2. Click the **Hyprimate** icon in the bar and choose **Build hyprimate**. A
   terminal opens and builds hyprimate. At the end it asks before adding one
   line to `~/.config/hypr/hyprland.lua`, which is how Hyprland loads it.
   Answer yes.

3. Pick a style in the panel, then open a new window to see it.

## Using it

![The Hyprimate panel](panel.png)

- **Style** sets how windows open, close and move. The switches next to it
  turn each of those on or off.
- **Opening duration** and **Closing duration** set how long a window takes
  to appear and to go. Moving a window has no duration: the style's
  **Moving · …** settings shape that.
- Most styles show best when windows open and close. While you drag a window,
  some are subtle: Paper only flutters, especially on large windows.
- **Workspace transitions** replace the slide between workspaces. Switch them
  on and pick one.
- **Right-click** the bar icon to switch hyprimate on or off.
- The reset buttons at the bottom of the panel put a style, or everything,
  back to hyprimate's defaults.
- Want a wider panel? `omarchy bar set hyprimate panelWidth 1000`
  (360 to 1600; two columns from about 640).

## When to rebuild

A Hyprland plugin only works with the Hyprland it was built for, so the panel
shows **Rebuild** after Hyprland updates. Until you rebuild, hyprimate stays
off and Hyprland runs as normal.

The panel also shows **Rebuild** when an update of this plugin brings a newer
hyprimate. Every build uses one tested hyprimate commit, so hyprimate's new
features arrive with updates of this plugin, not by themselves. Update with
`omarchy plugin update hyprimate`.

## Troubleshooting

**The panel says hyprimate needs Hyprland 0.57.** Update your system with
`omarchy update`, then build from the panel.

**Nothing happens when I drag windows.** Open or close a window instead. Some
styles barely change while moving, and the **Moving** switch must be on.

**Hyprland crashed, or the panel says hyprimate didn't start.** If Hyprland
stops while starting hyprimate, the next login leaves hyprimate off so your
desktop still comes up. The panel then offers **Try again**. hyprimate is
young software: if it keeps happening, report it on
[hyprimate's issue tracker](https://github.com/JustinBacher/hyprimate/issues).

**Workspace transitions only play between empty workspaces.** For privacy,
hyprimate won't capture the screen for a transition while an input method is
connected to the focused app, and Omarchy always runs one (fcitx5). Hyprland
counts nearly every focused app as connected, typing or not, so in practice
transitions play only when no window is focused. This is up to hyprimate;
switch off **Workspace transitions** if the plain slide suits you better.

**A notification says "Disable decoration:wobble:enabled before enabling
hyprimate".** hyprimate stays inactive while Hyprland's own wobble effect is
on. Turn wobble off in your Hyprland config.

## What it changes on your system

- Installs the build tools if they're missing, with `omarchy pkg add`: git,
  cmake, ninja, gcc, pkgconf, nlohmann-json, libpng, lua and libglvnd.
- Downloads hyprimate's source from GitHub (always the same, tested commit),
  builds it with this plugin's own Swarm sprites, and keeps only the finished
  plugin (about 8 MB) in `~/.local/share/hyprimate/`.
- Adds one line to the end of `~/.config/hypr/hyprland.lua`, only if you
  agree, and keeps a backup of the file first.
- Saves your settings in `~/.config/omarchy/hyprimate.json`.

## Commands

```bash
omarchy-shell hyprimate status                    # what's running, and why not
omarchy-shell hyprimate toggle                    # hyprimate on or off
omarchy-shell hyprimate set window:style paper    # change any setting
```

`set` takes the same names as hyprimate's own settings, such as
`window:open:options:smoke:duration 800`.

## Uninstall

1. Remove the plugin:

   ```bash
   omarchy plugin remove hyprimate
   ```

2. Delete the two Hyprimate lines at the end of `~/.config/hypr/hyprland.lua`
   (a comment and the `pcall(dofile, …)` line), then run `hyprctl reload`.

3. Delete hyprimate's files and your settings:

   ```bash
   rm -rf ~/.local/share/hyprimate ~/.config/omarchy/hyprimate.json
   ```

The build tools stay installed, as other software may use them.

## Credits and license

- [hyprimate](https://github.com/JustinBacher/hyprimate) by Justin Bacher does
  all the animating. It is MIT licensed; its sprites, artwork and demo media
  have their own terms (see its `THIRD_PARTY_NOTICES.md` and `CREDITS.md`).
  This plugin doesn't include hyprimate: it downloads and builds it on your
  computer.
- hyprimate's license doesn't cover the Swarm sprites in its repository, so
  the build uses this plugin's own instead: the spider, cat and bird in
  `sprites/`, drawn by `tools/draw-sprites.py`.
- This plugin is MIT licensed, sprites included; see [LICENSE](LICENSE).

Tested on Omarchy 4.5 with Hyprland 0.57.2 and an NVIDIA graphics card.

### For maintainers

The hyprimate commit is `HYPRIMATE_COMMIT` in `bin/hyprimate-build`, written
out again in its fetch and checkout lines, where the marketplace's security
check needs the literal hash. To move to a newer commit, replace the hash in
all three places, regenerate the panel's settings list from a checkout of that
commit with `tools/gen-schema.py` (usage at the top of the file), then rebuild
from the panel and test before publishing.
