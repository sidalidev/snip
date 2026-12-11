# Changelog

## 0.1.1

**Improved**
- No blue focus ring on the Open button when the window opens.

## 0.1.0

### New
- Open videos by drag and drop (window or Dock icon), File > Open, or Finder's Open With.
- Trim with QuickTime's handles (⌘T), or set start and end at the playhead with I and O.
- Crop with handles, presets Free, Original, 16:9, 9:16, 1:1 and 4:3, and the output size in pixels.
- Export next to the original (⌘E): lossless and instant for a trim, H.264 or HEVC .mp4 for a crop, sound kept.
- Automatic updates from GitHub, signed with Ed25519 and checked before install.
- Headless mode: `Snip --export IN --trim A-B --crop X,Y,W,H OUT`.

### Improved
- Portrait videos from iPhone are cropped the right way up.

### Known issues
- Crop exports are re-encoded, so they take a few seconds and are not bit-for-bit lossless.
- Snip is signed ad hoc: a copy downloaded with a browser needs right-click > Open the first time.
- I and O don't move the handles while the trim bar is open; close it first.
