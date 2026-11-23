# mpv-osc-adw

An mpv OSC heavily inspired by GNOME Showtime.

<img width="990" height="595" alt="Playing Big Buck Bunny" src="https://github.com/user-attachments/assets/45051fa6-eced-40ae-beed-b53fcd9d6677" />

## Install

```sh
mkdir -p ~/.config/mpv/scripts
cp osc-adw.lua ~/.config/mpv/scripts/
```

Dependencies: [adwaita-fonts](https://gitlab.gnome.org/GNOME/adwaita-fonts),
and [`zenity`](https://gitlab.gnome.org/GNOME/zenity) or `kdialog` for `Open…` file chooser on Linux.

Recommended mpv settings:

```
keepaspect-window=no
keep-open=yes
```

Recommended GNOME Shell extension: [Rounded Window Corners Reborn](https://extensions.gnome.org/extension/7048/rounded-window-corners-reborn/).

Recommended niri settings:

```kdl
window-rule {
    match app-id="mpv"
    geometry-corner-radius 12
    clip-to-geometry true
}
window-rule {
    match app-id="mpv" is-focused=true
    shadow {
        on
        softness 12
        spread 2
        offset x=0 y=4
        color "#0000003a"
    }
}
```

Recommended KDE Plasma settings: Colors & Themes > Window Decorations > Edit > Window-Specific Overrides > Add > Regular expression to match: mpv, Hide window title bar: yes > OK > Apply.

Recommended mpv settings for macOS: `border=no`.

## Gestures

- Double-tap the left third to rewind 10 seconds.
- Double-tap the right third to fast-forward 10 seconds.
- Double-tap the middle third to toggle fullscreen.

## Key bindings

The menu shows the keys currently bound in mpv. Menu actions without a native
mpv command are exposed as script bindings, which can be bound in `input.conf`:

```
Ctrl+n script-binding osc_adw/new-window
Ctrl+o script-binding osc_adw/open-file
#      script-binding osc_adw/show-in-files
#      script-binding osc_adw/about
```

## TODO

- [ ] Make menus more Adwaita.
- [ ] Currently the sizes are based on 125% scaled GTK. Make it adapt to all HiDPI scalings.

## Acknowledgement

The embedded icons are copied from [adwaita-icon-theme](https://gitlab.gnome.org/GNOME/adwaita-icon-theme) and [Showtime](https://gitlab.gnome.org/GNOME/showtime).
