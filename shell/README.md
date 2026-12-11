<h1 align=center>caelestia-shell · moimart</h1>

<p align=center>
A personal fork of <a href="https://github.com/caelestia-dots/shell">Caelestia</a>, the Quickshell desktop shell for Hyprland,
<br>with video wallpapers, desktop widgets, window cards, a camera that knows when you're there, and more.
</p>

![The desktop: video wallpaper, the eyes and daruma widgets, and the clock](docs/screenshots/desktop.jpg)

Everything upstream Caelestia does still works; this fork adds to it and keeps
merging upstream now and then. For the original shell, its components and its
install guide, see [docs/UPSTREAM.md](docs/UPSTREAM.md). How the fork is built,
developed and kept in sync is in [FORK.md](FORK.md).

## Contents

- [Video wallpapers](#video-wallpapers)
- [Desktop widgets and plugins](#desktop-widgets-and-plugins)
- [Keyboard shortcuts panel](#keyboard-shortcuts-panel)
- [Displays](#displays)
- [The right bar](#the-right-bar)
- [Surface Dial](#surface-dial)
- [Launchpad](#launchpad)
- [Emoji picker](#emoji-picker)
- [Audio mixer](#audio-mixer)
- [Music](#music)
- [Window cards](#window-cards)
- [Camera](#camera)
- [Lock screen](#lock-screen)
- [The daruma](#the-daruma)
- [Power](#power)
- [This computer in Home Assistant](#this-computer-in-home-assistant)
- [Settings](#settings)
- [Control from scripts and agents](#control-from-scripts-and-agents)
- [Shortcuts](#shortcuts)
- [Install](#install)

## Video wallpapers

Any video in your wallpapers folder can be the wallpaper, picked from the
launcher like an image. It plays through [mpvpaper](https://github.com/GhostNaN/mpvpaper)
with hardware decoding (an 8K HEVC loop costs about 6% CPU, against 25% through Qt),
and it hands over seamlessly: a poster frame shows first, then the video takes
over at the same moment, with the desktop clock and widgets drawn on top.

- Each monitor can have its own wallpaper, image or video (Shift+Enter in the
  launcher sets it for that monitor only).
- Playback pauses when it can't be seen: while locked, in game mode, behind a
  fullscreen window, or with the utilities panel's pause switch.
- The colour scheme follows the wallpaper, as for images.

## Desktop widgets and plugins

<img src="docs/screenshots/widgets-editor.jpg" alt="The widget editor with the eyes and daruma widgets">

Upstream's empty plugin page is now a real plugin system, starting with
desktop widgets. **Super+Ctrl+W** opens the editor on every monitor: drag a
widget to move it, drag a corner to resize it, add more from the palette.

- **Eyes**: two quiet eyes that follow your pointer, like xeyes, in three
  abstract styles (orbit, almond, dots). They blink, and half-close when the
  pointer rests.
- **Daruma**: the winking daruma, its painted eye following the pointer.
- **Performance dials**: CPU, GPU, memory and storage, as in the dashboard's
  Performance tab. On the desktop at any size, or inside the left or right
  bar: the editor has a dock along each bar's edge to drag them onto (and
  along, to reorder, or back out); their settings have a Where row too. Each
  can hide its percentage; storage picks its drive from the same list as the
  dashboard's storage card. Their services
  only poll while a dial shows them, and they don't animate between readings
  unless asked, as every frame of an animation redraws the whole window.

- **Home Assistant**: an entity's state, a switch or button to tap, a camera,
  a dashboard card, and a **dial** for a thermostat's target temperature or a
  speaker's volume. Drag along the dial's ring, scroll over it, or tap − and
  +; its middle button turns the thermostat on or off, or mutes the speaker,
  and the ring takes the heating or cooling colour. A speaker's dial can stop at a
  maximum volume, 60% say: its full ring is then that. It also has a power
  button, and while it's on, its source to pick from a list (each if the
  speaker supports it, and each can be turned off in the widget's settings).

<img src="docs/screenshots/perf-dials.jpg" alt="The performance dials on the desktop and in the right bar" width="63%"> <img src="docs/screenshots/perf-dials-editor.jpg" alt="The editor, with the right bar's dock" width="35%">

Widgets are a folder with a small manifest and a QML file; drop your own in
`~/.config/caelestia/plugins/widgets/`. [PLUGINS.md](PLUGINS.md) explains how to
write one, and `examples/widgets/clock` is a working template.

## Keyboard shortcuts panel

![The keyboard shortcuts panel](docs/screenshots/keybinds.jpg)

**Super+/** shows every shortcut you have, read from your own Hyprland config;
nothing is hardcoded. It follows `hyprland.lua` and the modules it loads (or
`hyprland.conf`), works out what each bind does from its dispatcher, command,
app or your own comments, groups them by your config's sections, and
refreshes whenever Hyprland reloads. Search, filter by who handles a shortcut
(the shell, Hyprland or an app), and see the shell actions still waiting for a key.

## Displays

![Settings → Displays: the arrangement, the displays, and the selected one's settings](docs/screenshots/displays.jpg)

Settings → Displays, like macOS's:

- **Arrangement**: drag a display; an outline shows where it lands. Near
  another's edge it snaps flush (edges and centres line up when close); further
  away it stays where you drop it, and the page warns that the pointer can't
  get there. It never overlaps one. The canvas grows with the layout, so more
  displays just get smaller.
- **Resolution, refresh rate, scale and rotation**, from what the display
  reports. Scales are the ones that divide its resolution into whole pixels,
  with the size things look like.
- **Variable refresh rate**, **mirroring**, and turning a display **off**
  (never the last one).
- **The shell per display**: the bar, wallpaper, widgets and panels on it or
  not, for a TV or a capture display (never off on the last one).
- **Keep these display settings?** A resolution, refresh, scale, rotation,
  mirror or on/off change asks on every screen, and undoes itself after
  15 seconds if nobody answers.
- Changes apply at once and are saved to `~/.config/caelestia/displays.lua`,
  which the Hyprland config loads after the host profile: each display you
  change gets its mode, position, scale and rotation (keeping 10-bit or HDR
  colour), and moving one saves where they all are, so nothing shifts on its
  own. "Reset" hands a display back to your config. Also over IPC (`caelestia shell displays list`) and the MCP
  server (`displays`).

## The right bar

<img src="docs/screenshots/rightbar.jpg" alt="The right bar: action buttons, brightness, volume and microphone" width="45%"> <img src="docs/screenshots/rightbar-settings.jpg" alt="Its settings page" width="50%">

Settings → Panels → Right bar: a second bar on the right edge, as thick as the
left one, drawn by the same frame (windows keep clear of it; the sidebar,
volume popup and session menu attach at its inner edge, and hovering that edge
opens them as the screen edge did).

- **Brightness and volume**, always there: that display's own brightness
  (DDC monitors, laptop screens; each display's bar controls its own), the
  output volume, and the microphone if you turn it on. Drag or scroll. The
  pop-up volume panel stays away while the bar shows the volume (it comes back
  over a fullscreen window, where the bar hides).
- **Action buttons**, in the order you choose: Screenshot (edit it) or Copy a
  screenshot, Record an area / the screen / with sound (the button turns into
  stop, with the time), Colour picker, Launchpad, Emoji, Keyboard shortcuts,
  Camera, Lock.
- **Your own actions**: a folder in `~/.config/caelestia/plugins/actions/`
  with an `action.json` that runs a command, a shell line or an IPC function;
  see [PLUGINS.md](PLUGINS.md#action-plugins) and
  [`examples/actions/downloads`](examples/actions/downloads). From scripts:
  `caelestia shell barActions list` and `caelestia shell barActions run <id>`.

![Right to left: the bar on the right, the right bar on the left](docs/screenshots/rtl.jpg)

**Right to left** (Settings → Panels, `general.rightToLeft`) mirrors the
layout: the bar and its popouts on the right, the right bar on the left, the
sidebar, notifications, session menu, volume popup and toasts from the left
edge, and the reserved space following. Contents keep their
order (it's the panels that swap, not the text direction).

## Surface Dial

<img src="docs/screenshots/surface-dial.jpg" alt="Settings → Surface Dial" width="60%">

The Microsoft Surface Dial, in the shell's own process
(`plugin/src/Caelestia/Services/surfacedial.cpp` reads it from evdev and
grabs it; `services/SurfaceDial.qml` decides what it does). Press to cycle
modes, turn to act; toasts for the mode, the OSD for levels.

- **Built-in modes**: volume, Hyprland's cursor zoom, scroll what's under the
  pointer (a virtual wheel through uinput), scroll the layout's columns.
- **Home Assistant modes**: any light, media player, cover, valve, fan,
  thermostat, water heater, humidifier, number or input number, added in
  Settings → Home Assistant (`dialControls` in `home-assistant.json`). Turning
  sets its level, snapped to the step; the OSD shows it.
- **Settings → Surface Dial** (`surfaceDial` in `shell.json`): on/off, toasts,
  the modes and the steps. The page says whether the dial is connected,
  asleep, or not paired at all.
- **Cheap**: inotify finds the dial when it wakes, its events are read as they
  come, and its Home Assistant entities are only watched while it's awake.
  Access is from `assets/udev/70-caelestia-surface-dial.rules` (installed by
  the package).

## Launchpad

![Launchpad: every app in a grid over the blurred desktop, with the search on top and a dot per page](docs/screenshots/launchpad.jpg)

**Shift+Super+Space** opens every app in a grid in the middle of the screen,
like Launchpad on a Mac, over the desktop dimmed and blurred:

- **Type to filter**: the grid narrows to what you write, best match first;
  Enter launches it.

  <img src="docs/screenshots/launchpad-search.jpg" alt="Launchpad narrowed to the KiCad apps by typing kicad" width="70%">

- **A to Z**, in pages: the wheel, a drag, Page Up/Down or the dots turn them.
- **Arrows** move the selection, across pages too; Escape clears the search,
  then closes.
- It only launches apps. The same apps as the launcher (Super+Space): its
  hidden apps and fuzzy search setting apply.

## Emoji picker

![The emoji picker: frequently used and categories, a search for "heart", and the skin tones of the waving hand](docs/screenshots/emoji.png)

**Ctrl+Super+Space** opens an emoji picker next to the pointer, like
Ctrl+Cmd+Space on a Mac. Pick one and it lands in the text box you were
typing in, in Chrome, Discord, a terminal or anywhere else.

- **Search as you type**, by name or keyword: "lol" finds 😂, "heart" finds
  every heart. Arrows and Enter, or a click, pick one; Esc closes.
- **Frequently used** emoji come first; the categories run along the bottom.
- **Skin tones**: emoji with a dot under them come in five. Right-click one, or
  press Tab, and pick; it remembers your choice for that emoji.
- **Into any app**: terminals get the emoji typed; other apps get it pasted,
  since Chrome and other Chromium-based apps garble emoji typed through a
  virtual keyboard. Whatever you had copied is put back afterwards.
- All of Unicode's emoji, with CLDR's keywords; also `>Emoji` in the launcher.

## Audio mixer

![The audio mixer: the output and microphone, then a channel for each app, with the device it plays to](docs/screenshots/mixer.png)

**Super+V** opens a mixer over the focused monitor: a channel for each app
using sound, after the default output and microphone.

- **A fader per app**, with its mute; scroll over one to nudge it. Browsers
  show the favicon of the page that's playing, and each channel shows what's
  playing when the app says.
- **Where it goes**: the chip at the bottom of each channel is the device the
  app plays to (or records from). Click it to send just that app somewhere
  else; on the Output and Microphone channels it changes the default.
- **Panning**: the L–R control under each app's fader sends it to the left
  or right. Centred, the app plays as it is, in stereo, 5.1 or 7.1. Panned,
  it's mixed down to mono and played on the front left and right at the
  pan's balance, so one app can be on the left speaker and another on the
  right while a third plays normally. Double-click it to centre it again.
  Pans last while the app's stream does, and while the shell runs.
- Apps that record get a red mic badge and list microphones instead. Esc, or
  a click outside, closes it.

## Music

![Music: Now Playing with the queue, on the shell's colours](docs/screenshots/music.png)

**Music** (in the launcher, or `caelestia-music`) is a player for
[Music Assistant](https://music-assistant.io), in the shell's look and
colours.

- **Finds the server by itself**: the Music Assistant announced on the
  network, preferring the one on the host of your Home Assistant (where it
  usually runs as an add-on). Settings takes an address if it can't.
- **Signs in once**: it opens Music Assistant's login page in the browser,
  with "Log in with Home Assistant" when the server offers it, and keeps a
  long-lived token (`~/.config/caelestia/music/token`, 0600).
- **Every player**: browse and search the library and every provider, play
  now, next or last, start a radio from anything, and control any speaker.
  Players moves the music from one speaker to another, groups speakers and
  sets each one's volume.
- **This computer as a speaker**: it registers itself with Music Assistant as
  a Sendspin player and plays in sync with the others, through PipeWire. That
  runs in a user service (`caelestia-musicd`), so the music keeps playing with
  the window closed. Switch it off or rename it in Settings.
- **Now Playing**: the cover cut to a turning Material cookie, the stream's
  format (HR for hi-res; click it for the signal path from the source through
  the server to each speaker), and beside it four tabs: time-synced
  **lyrics** (click a line to jump there), **Up next** (play next, remove),
  **AI DJ** and **About** (the track's facts). Along the foot: Autoplay,
  Crossfade and a sleep timer; its ⋮ menu has stop, an audio overlay,
  announcements, transfer, add to playlist, clear and save the queue.
- **Library** by kind (albums, artists, playlists, radio, tracks, podcasts,
  genres, and Browse for the providers' folders), each with its own filter,
  favourites switch and order, kept between launches. Album, artist,
  playlist and genre pages; the player floats over the foot of every page.
- **AI Radio**, when the server's AI Radio plugin is on: a DJ per player
  that talks between songs (its breaks sit in Up next, its words in the AI
  DJ tab), stations to start, and hosts to pick.
- **Server admin** pages (providers, users, statistics, party mode) open in
  Music Assistant's web app from Settings.
- **MPRIS**: the player you control shows in the shell's media widgets, the
  lock screen and the media keys.

## Window cards

![A browser and Steam paired into one card, flipping over in 3D](docs/screenshots/cards.webp)

Pair two windows into one card and flip it over, in 3D, to show the other
([video](docs/screenshots/cards.mp4)).
**Super+Alt+Tab** makes the focused window a card's front and lets you pick the
back; **Super+Tab** flips; **Super+Shift+Tab** splits it back into two windows.

No Hyprland plugin is involved: the side not showing waits on a special
workspace of its own (never shown), and a flip swaps the two windows, so the
other takes exactly its place. A card is an ordinary window otherwise, focus
border included. The shell draws the flip with real perspective, then hands
back to the live window.

## Camera

One small Rust daemon, `caelestia-camerad`, is the only thing that touches the
webcam. It reads frames through PipeWire, and only while a feature needs one,
so the camera and its light are off the rest of the time. Apps that read the
camera through PipeWire (Chrome with `chrome://flags/#enable-webrtc-pipewire-camera`,
Firefox, OBS's PipeWire source) share it with the daemon at their normal
latency, since the daemon is never in their video path. Apps that open the
camera directly make the daemon let go at once and stay off while they're
interested; with gestures on, their very first attempt can still find the
camera busy, so turn that Chrome flag on.

- **In use**: a red camera icon in the bar while any other app has the camera, with who.
- **Camera panel** (**Super+Alt+C**): a mirror to check yourself before a call,
  zoom, pan, tilt, focus, white balance and image controls, and saved presets.
  Its record button saves video clips, with sound, to `~/Videos/Camera`.
- **Presence**: while you're idle it checks whether you're still at the desk.
  If you are (reading, watching), the screen won't dim or lock; if you've left,
  it locks; when you sit back down, the screen wakes and face unlock starts.
- **Gestures** (**Super+Alt+G**): an open palm plays or pauses, swipes skip
  tracks, thumbs up and down are yours to assign (any command). A guided
  tutorial with a live view of your hand teaches them the first time:

  <img src="docs/screenshots/tutorial.jpg" alt="The gesture tutorial">

- **Face unlock** with [howdy](https://github.com/boltgolt/howdy), and a photo
  after repeated wrong passwords on the lock screen, shown when you unlock.
- **Light sensor**: the room's light can set monitor brightness and the light
  or dark scheme.

Faces come from YuNet and gestures from MediaPipe's palm and hand models
(both from [opencv_zoo](https://github.com/opencv/opencv_zoo)), running on ONNX Runtime.

## Lock screen

![The lock screen, with Home Assistant cards (camera feed and notifications blurred here)](docs/screenshots/lock.jpg)

- **Home Assistant** cards, read-only: a camera feed, energy (solar, home, grid,
  battery) and the entities you choose, configured in `lock-ha.json`.
- An **animated profile picture**: the face can be a video, here a painted
  portrait that moves. It plays only while it's on screen.
- The clock in **Instrument Serif**, like the desktop clock.
- Face unlock, and presence waking the screen when you come back (see Camera).

## The daruma

<img src="docs/screenshots/session.jpg" alt="The session menu with the winking daruma" width="49%"> <img src="docs/screenshots/dashboard.jpg" alt="The dashboard, with the daruma in the media card" width="49%">

A winking daruma replaces Caelestia's mascots: it's the bar logo, it winks in
the session menu, and it turns on its axis in the media card while music plays.
The artwork lives in my dotfiles and is set through the shell's own options
(`general.logo`, `paths.sessionGif`, `paths.mediaGif`); the fork shows image
logos in their own colours instead of tinting them.

## Power

Settings → Power sets when the screen locks, dims or turns off and when the
computer sleeps (or never), and what holds those off. It also shows what
outside the shell could put the computer to sleep: logind's idle action,
hypridle's config, other power managers. Keep awake holds off the shell's own
steps and logind's idle sleep.

## This computer in Home Assistant

Settings → Home Assistant → This computer puts the computer in Home Assistant
as a device, in the instance you choose (or the only one), through Home
Assistant's MQTT integration. Give it the broker's username and password: a
Home Assistant user works with the Mosquitto add-on. The broker is taken to be
on Home Assistant's host, port 1883 (8883 with TLS), unless you name another.
Nothing needs installing on either side.

- **Sensors**, every 30 seconds: CPU load and temperature, GPU load,
  temperature and power draw, memory, and each disk's space. In a virtual
  machine the CPU temperature is the host's (see host sensors in Settings →
  Services).
- **Controls** you can change from Home Assistant, which follow the computer
  at once: volume and screen brightness as sliders, mute as a switch, and the
  audio output as a list. Brightness turns the monitors the shell is on whose
  brightness can be set.
- **Screenshots**, off unless you turn them on: each screen becomes a camera
  with a new picture every 60 seconds, or what you set. Anyone who can see the
  device in Home Assistant sees your screens.

Entities are named after the device, as `sensor.<name>_cpu_load`,
`number.<name>_volume`, `switch.<name>_mute`, `select.<name>_audio_output` and
`camera.<name>_screen_<output>`, and show unavailable while the computer is
off. To remove the device, turn it off here and delete it in Home Assistant.

## Settings

![Settings pages: Plugins, Camera, Keyboard shortcuts and Window cards](docs/screenshots/settings.jpg)

Each feature has its page in Settings (Nexus): Plugins, Camera, Keyboard
shortcuts and Window cards, next to upstream's. The settings window tiles like
a normal window, and `>Settings` and `>Shortcuts` in the launcher open things directly.

Smaller things along the way: apps and notifications without an icon get a tidy
tile in the scheme's colours instead of the checkerboard, and web apps (Chrome
PWAs) get their real icons in the bar. The bar's window title shows the window's
own icon in colour, and for a browser the favicon of the page you're on (from the
browser's own history, read on this machine only; private windows keep the
browser's icon).

## Control from scripts and agents

Everything is reachable over the shell's IPC, from the command line
(`caelestia shell <target> <function>`), for example:

```sh
caelestia shell keybinds toggle
caelestia shell emoji search heart
caelestia shell launchpad toggle
caelestia shell cards flip
caelestia shell widgets add eyes DP-1
caelestia shell camera toggleGestures
caelestia shell wallpaper setFor DP-1 ~/Videos/loop.mp4
```

An [MCP server](mcp/README.md) lets AI agents such as Claude Code drive the
shell: screenshots, wallpapers, colour schemes, settings, the lock screen,
media, panels, shortcuts, emoji, window cards, widgets and the camera (on purpose,
without a way to take photos).

## Shortcuts

| Keys | |
| --- | --- |
| Super+/ | Keyboard shortcuts panel |
| Super+Ctrl+W | Place and resize desktop widgets |
| Shift+Super+Space | Launchpad |
| Super, Super (double tap) | The focused window's preview, from the bar |
| Ctrl+Super+Space | Emoji picker |
| Super+V | Audio mixer |
| Super+Alt+Tab · Super+Tab · Super+Shift+Tab | Pair a window card · flip it · split it |
| Super+Alt+C | Camera panel |
| Super+Alt+G | Hand gestures on/off |

These are bound in the Hyprland config; the shell registers them as global
shortcuts (`caelestia:keybinds`, `caelestia:launchpad`, `caelestia:windowPreview`, `caelestia:emoji`, `caelestia:mixer`, `caelestia:widgets`, `caelestia:cardPair`,
`caelestia:cardFlip`, `caelestia:cardUnpair`, `caelestia:camera`,
`caelestia:cameraGestures`), so you can bind them to anything.

## Install

The fork builds as an Arch package that replaces `caelestia-shell`:

```sh
git clone git@github.com:moimart/caelestia-shell.git
cd caelestia-shell/pkg
makepkg -si
```

Optional, for the extras:

```sh
sudo pacman -S mpvpaper ffmpeg      # video wallpapers
sudo pacman -S onnxruntime-cpu      # camera presence, gestures, light
paru -S howdy-git                   # face unlock
```

[FORK.md](FORK.md) covers developing (running a checkout next to the installed
shell), the camera setup in detail, and merging upstream.

## Credits

[Caelestia](https://github.com/caelestia-dots/shell) by soramane and its
contributors, on [Quickshell](https://quickshell.outfoxxed.me) and
[Hyprland](https://hypr.land). Camera models from
[opencv_zoo](https://github.com/opencv/opencv_zoo); the clock face is
[Instrument Serif](https://github.com/Instrument/instrument-serif).
