# Contributing to Animo

Thanks for looking under the hood. Issues and pull requests are both welcome. For anything bigger than a fix, open an issue first, so nobody builds something that doesn’t fit.

## Where things are

```
Animo/
  Core/         state, measurements, springs, colors, the name
  Island/       what you see in the notch, page by page
  Components/   outline, waveform, gauges, buttons
  Services/     the bridges to macOS: one file, one job
  Stores/       what the services know, ready for the views
  Window/       the panel over the notch, the pointer, the gestures
  Settings/     the settings window
  Welcome/      the first launch
  App/          where everything is wired together
Tools/
  build.sh      builds the app
  package.sh    builds the disk image
  snapshots.sh  draws every state of the island to PNG files
  tell.sh       drives a running debug build from the terminal
  film.sh       renders the film and the pictures in the README
```

Services fill the stores, views read them, and the two never meet. That’s what lets the snapshots and the film show the real interface without touching the system.

## Trying a change

```bash
Tools/build.sh Debug
open build/Animo.app
```

A debug build listens to the terminal, so you don’t have to unplug the charger a hundred times:

```bash
Tools/tell.sh demo
Tools/tell.sh open:timer
Tools/tell.sh charging
```

`Tools/tell.sh` alone lists everything it understands. If you changed how something looks, run `Tools/snapshots.sh` before and after, and add the pictures to the pull request.

## A few habits

- No dependencies. If the system can do it, use the system.
- Movement comes from the springs in `Core/Motion.swift`. Reuse them before adding one.
- When nothing is happening, nothing should be redrawn. Check the CPU before and after your change.
- A private framework goes in its own service and must fail quietly.
- Ask for a permission only when someone uses what needs it.
- Comments say why, in plain English.
