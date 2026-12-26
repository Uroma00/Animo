<p align="center">
  <img src="Docs/icon.png" width="128" alt="Animo’s icon: a black capsule and its reflection on mother-of-pearl">
</p>

<h1 align="center">Animo</h1>

<p align="center">
  <b>There’s life up there.</b><br>
  Music, timers, files and controls, in the notch of your Mac.
</p>

<p align="center">
  <a href="../../releases/latest"><b>Download</b></a>
  &nbsp;·&nbsp;
  <a href="#the-film">Watch the film</a>
  &nbsp;·&nbsp;
  <a href="#build-it-yourself">Build it yourself</a>
</p>

<p align="center">
  <img src="Docs/hero.jpg" alt="A MacBook in the dark. The notch has opened into a player with today’s events beside it.">
</p>

Animo gives the notch something to do. When a song starts, a timer runs or a call is about to begin, it grows just enough to tell you, then goes back to being a notch. Hover over it and it opens, with the few things you reach for all day.

It’s a native app written in Swift and SwiftUI. No dependencies, no account, no tracking.

## What lives up there

<table>
  <tr>
    <td width="50%"><img src="Docs/music.jpg" alt="The open player with cover, progress and controls"></td>
    <td width="50%"><img src="Docs/today.jpg" alt="Today’s events and the weather"></td>
  </tr>
  <tr>
    <td valign="top"><b>Music.</b> The cover stays beside the notch while something plays, and the full player is one hover away. It follows Music, Spotify, browsers and most other players.</td>
    <td valign="top"><b>Your day.</b> Your next events, with a button to join the call, and the weather in the city you choose.</td>
  </tr>
  <tr>
    <td><img src="Docs/timer.jpg" alt="A running timer"></td>
    <td><img src="Docs/files.jpg" alt="Three files resting in the tray, next to AirDrop"></td>
  </tr>
  <tr>
    <td valign="top"><b>Timers.</b> Set one on the dial. If music is already up there, the timer splits off into a drop of its own.</td>
    <td valign="top"><b>Files.</b> Drag something to the notch and leave it in the tray, or drop it on AirDrop. Pick it up later from any app.</td>
  </tr>
  <tr>
    <td><img src="Docs/controls.jpg" alt="Eight controls above CPU, memory, disk and network"></td>
    <td><img src="Docs/alerts.jpg" alt="Headphones connected, battery at 86 percent"></td>
  </tr>
  <tr>
    <td valign="top"><b>Controls.</b> Keep Awake, microphone, dark mode, voice memo, mirror, color picker, screenshot and lock. Below them, how your Mac is doing.</td>
    <td valign="top"><b>Alerts.</b> Charging, headphones, volume, brightness, unlock. One glance and they’re gone.</td>
  </tr>
</table>

## Getting around

| To | Do this |
| --- | --- |
| Open | Hover over the notch, click it, or press <kbd>⌃</kbd><kbd>⌥</kbd><kbd>I</kbd> |
| Change page | Swipe sideways with two fingers |
| Close | Move away, or swipe up |
| Dismiss an alert | Swipe it up |
| Put a file down | Drag it to the notch |
| Change how it behaves | Settings, from the gear in the open island or from the menu bar icon |

## Install

Animo needs **macOS 26 or later** and a Mac with **Apple silicon**. It’s made for the notch; on displays without one it becomes a small capsule at the top of the screen.

1. Download **Animo.dmg** from the [latest release](../../releases/latest) and drag Animo to Applications.
2. Open it. macOS will stop it, because the app isn’t notarized: that takes a paid Apple developer account.
3. Go to **System Settings → Privacy & Security**, scroll down to Security and click **Open Anyway**. It’s only needed once, and [Apple explains it here](https://support.apple.com/en-us/102445).

Prefer not to? Build it yourself: apps built on your own Mac open right away.

There are no automatic updates. To hear about new versions, choose Watch → Custom → Releases at the top of this page.

## Build it yourself

With Xcode installed, from the folder of the project:

```bash
Tools/build.sh
open build/Animo.app
```

It’s built with Xcode 27.3 and needs at least the macOS 26 SDK. You can also open `Animo.xcodeproj` and work from there.

## Privacy

Animo goes online for one thing, the weather, and only after you choose a city. It sends the city you search for and its coordinates to [Open-Meteo](https://open-meteo.com), never your location. What you listen to, your events and your files stay on your Mac.

Permissions are optional. Each one is requested the first time you use what needs it:

| Permission | What it’s for |
| --- | --- |
| Calendar | Showing today’s events |
| Microphone | Recording the voice memos you start |
| Camera | The mirror, while it’s open |
| Accessibility | Handling the volume and brightness keys, if you turn that on |

## Good to know

- **It uses private frameworks.** There’s no public API for what’s playing, the display’s brightness, switching to dark mode or locking the screen, so Animo asks `MediaRemote`, `DisplayServices`, `SkyLight` and `login`. An update to macOS may break any of them. Each is called from a single place in [`Animo/Services`](Animo/Services), and if one stops answering the rest keeps working. What’s playing is read through one of Apple’s own tools, `osascript`; [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) does something similar with `perl`.
- **It’s been tested on one Mac**, a 14-inch MacBook Pro with macOS 27. If something looks wrong on yours, [open an issue](../../issues/new/choose).
- **To remove it**, quit it from the menu bar and move it to the Trash. Voice memos and pictures dropped from the web are in `~/Library/Application Support/Animo`.

## The film

https://github.com/user-attachments/assets/a1206fd1-e36f-440b-839a-ccfc5f873b6a

The island in the film is the real one. The app’s own views and springs are drawn at exact instants, placed on a laptop and lit by a small path tracer written in Metal. The music is synthesized in Swift. No editing software, no stock footage, no samples:

```bash
Tools/film.sh render ~/Movies/Animo
```

The pictures on this page come from the same set, with `Tools/film.sh pictures Docs`. There’s a [4K version of the film](../../releases/latest/download/Animo-4K.mp4) to download, too.

## Contributing

Ideas, fixes and reports from Macs unlike mine are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains how the project is organized.

## License

[MIT](LICENSE). Weather data by [Open-Meteo](https://open-meteo.com), under [CC BY 4.0](https://open-meteo.com/en/licence); its free service is for non-commercial use.

Animo is an independent project, not affiliated with Apple. Mac, MacBook Pro, macOS, AirDrop and Dynamic Island are trademarks of Apple Inc.
