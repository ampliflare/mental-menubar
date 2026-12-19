<p align="center"><img src="assets/app-icon-256.png" width="128" height="128" alt=""></p>

# Mental Menubar

A small, free macOS app for the menu bar items hidden under your MacBook's
notch. Click its icon, or press ⌃⌥⌘B, and a panel lists every item macOS has
hidden. Click one to open it.

It works with **"Automatically hide and show the menu bar"** turned on. Most
menu bar managers don't.

<p align="center"><img src="assets/screenshot-panel-gradient.png" width="638" alt="The Mental Menubar panel: items hidden by the notch on top, the rest of the menu bar below"></p>

## Install

1. Download `Mental-Menubar-<version>.zip` from
   [Releases](https://github.com/ampliflare/mental-menubar/releases/latest).
   It's signed and notarized by Apple.
2. Unzip it, move **Mental Menubar** to Applications, and open it.
3. When macOS asks, give it Accessibility access in System Settings → Privacy &
   Security → Accessibility. It needs this to see menu bar items and open them.

Needs macOS 14 Sonoma or later, on Apple Silicon or Intel.

Or with [Homebrew](https://github.com/ampliflare/homebrew-tap):

```sh
brew tap ampliflare/tap
brew trust --cask ampliflare/tap/mental-menubar
brew install --cask ampliflare/tap/mental-menubar
```

The cask follows each new release within about six hours.

## Use

- **Open the panel:** click the Mental Menubar icon in the menu bar, or press
  ⌃⌥⌘B. The hotkey is for when the notch hides Mental Menubar's own icon.
- **Open an item:** click it. Its menu or window opens below the notch.
- **Show visible items:** also lists the items you can already see.
- **Show menu bar while open:** with auto-hide on, the menu bar stays shown
  while an item's menu is open. See below for why.
- **Open at login.**

**With Hidden Bar, Ice or Thaw.** These apps hide items by pushing them off
screen, and an item opens its menu next to itself. So when you click one of
them, Mental Menubar has the app show its items first. Once the menu closes,
it hides them again. This is tested with Hidden Bar. Bartender isn't supported
yet.

## How it works

- **Finding items.** Every menu bar item can be read through macOS
  Accessibility, with its position and a "press" action. That works whether
  the item is under the notch, off screen, or in a hidden menu bar.
- **Opening items.** Mental Menubar presses the item for you, the same as a
  click.
- **Why menus land below the notch.** An item opens its menu right under
  itself. With auto-hide on, a hidden menu bar sits just above the screen, so
  the menu would open at the very top, behind the notch. Mental Menubar turns
  auto-hide off while its panel or an item's menu is open, then back on. If the
  app quits halfway, it puts auto-hide back the next time it starts.
- **Moving stray windows.** If a window still opens off screen or over the
  notch, Mental Menubar moves it under the panel.

It doesn't use the network, and it doesn't need Screen Recording. Each press
goes to `~/Library/Logs/Mental Menubar.log`, in case something doesn't open.

## Build from source

Needs the Xcode command line tools.

```sh
./build.sh             # builds "build/Mental Menubar.app"
./build.sh --install   # also copies it to /Applications
```

Without a Developer ID certificate the app is signed ad hoc, and macOS asks
for Accessibility access again after each build.

For debugging:

```sh
"build/Mental Menubar.app/Contents/MacOS/MentalMenubar" --list      # print every item and where it sits
"build/Mental Menubar.app/Contents/MacOS/MentalMenubar" --press 3   # open item 3 from --list
```

## Releasing

1. Set the version in `VERSION`.
2. Push an annotated tag: `git tag -a v0.2.0 -m "What changed"`, then
   `git push origin v0.2.0`.

[`release.yml`](.github/workflows/release.yml) then builds, signs, notarizes
and publishes the release. Its header lists the secrets it needs.

## Logo

The leaky notch: a round badge with the notch cut out of its top and three
drops falling out of it. They're the items the notch hides, let out, and a
bit of sweat for an app called Mental Menubar. The masters are in
[`assets/`](assets). `logo-small.svg` is the cut for 16 px, used in the menu bar.

## License

[MIT](LICENSE)
