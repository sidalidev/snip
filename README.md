# Snip

Trim and crop videos on your Mac, in seconds, without re-uploading anything.

![Snip window](docs/window.png)

## What it does

- **Open** a video by dropping it on the window or the Dock icon, with File > Open (⌘O), or with "Open With" in Finder.
- **Trim** with the same yellow handles as QuickTime (⌘T), or set the start and end at the playhead with **I** and **O**. Space plays and pauses, the arrow keys step one frame.
- **Crop** with **C**: drag the rectangle or its handles, pick Free, Original, 16:9, 9:16, 1:1 or 4:3, and see the output size in pixels. Portrait iPhone videos are handled the right way up.
- **Export** with ⌘E. Snip saves `<name> (snip).<ext>` next to the original and shows it in Finder.
  - Trim only: the video is copied without re-encoding, so it is instant and lossless.
  - Crop: the video is re-encoded to H.264 (or HEVC when the source is HEVC) in an .mp4, with its sound.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/sidalidev/snip/main/get.sh | sh
```

The installer checks the release signature before installing into /Applications (or ~/Applications). Snip then keeps itself up to date: see [SECURITY.md](SECURITY.md).

Snip needs macOS 14 or later, on Apple silicon or Intel.

## Build from source

```sh
scripts/build.sh          # build/Snip.app, universal, signed ad hoc
open build/Snip.app
swift test                # unit tests: crop math, update signature and checks
```

Snip has a headless mode that uses the same export code, handy for scripts and tests:

```sh
Snip.app/Contents/MacOS/Snip --export in.mov --trim 2-5 --crop 0,420,1080,1080 out.mp4
```

Times are in seconds; the crop is in pixels of the upright picture, from the top left.

## Privacy

Your videos never leave your Mac. No account, no analytics. The only network request is the daily update check on GitHub. See [PRIVACY.md](PRIVACY.md).

## License

MIT. See [LICENSE](LICENSE).
