# Color Fill

Fill your whole Mac screen with one exact color.

![Color Fill](screenshot.png)

Use it as a soft light for video calls or photos, a plain backdrop, or a way to spot dead pixels and smudges.

## Install

Needs macOS 13 or later and Apple's command line tools (`xcode-select --install`).

```bash
git clone https://github.com/kasimsim/color-fill.git
cd color-fill
./build.sh
cp -R "build/Color Fill.app" /Applications/
```

## Use

Type a hex or RGB value, drag the sliders, or pick a preset.

| | |
|---|---|
| Hide or show the controls | click the color, `Space` or `Esc` |
| Color brightness | `↑` `↓` |
| Quit | `⌘Q` |

**Color brightness** changes the color itself. **Screen brightness** changes the display's backlight, and is restored when you quit. It only appears on displays that support it.

Your last color is remembered, and the display stays awake while the app is open.

## License

[MIT](LICENSE)
