# Section 1 (VOD) Implementation Plan

> **For agentic workers:** executed natively in one session. Sections 2 and 3 get their own plans.

**Goal:** Six working VOD lessons on one shared player.
**Architecture:** `PlayerEngine` owns one `AVPlayer` and publishes plain values. Views draw those values. Each lesson adds one small helper class.
**Tech Stack:** Swift 6, SwiftUI, AVFoundation, AVKit, MediaPlayer, Swift Testing, XcodeGen.
**Spec:** docs/superpowers/specs/2027-01-01-streamlab-design.md

## Global Constraints
- iOS 27.0+, no third-party code, all stream URLs in `Catalog/VideoStream.swift`.

## Review Focus
1. Duration is NaN or indefinite before loading: show `--:--`, never crash.
2. Fast dragging sends many seeks: only the newest target matters.
3. A dead URL: show the error and Try Again.
4. Play pressed after the end: start again from zero.
5. The app container moves after an update: saved downloads must still resolve.

## Tasks
- [x] **1. Foundation.** `PlaybackPhase.derive(...)`, `TimeMath.clamp/bufferedEnd`, `TimeText.format`, `PlayerEngine` (`load`, `play`, `pause`, `togglePlay`, `seek(to:precise:)`, `skip(by:)`, `retry`), `PlayerSurface`, lesson list and notes. Tests: focus 1 to 4.
- [x] **2. Lessons 1 and 2.** `VideoPlayer` screen; own controls with seek bar.
- [x] **3. Lesson 3.** `QualityMonitor`: variants, access-log totals, quality cap. Test: totals across log entries.
- [x] **4. Lesson 4.** `TrackSelector`: audio and subtitle groups, including Off. Test: switching on the real stream.
- [x] **5. Lesson 5.** `PictureInPicture`, `NowPlaying`, audio session and background mode.
- [x] **6. Lesson 6.** `DownloadManager`, `DownloadStore` (paths relative to home). Test: focus 5.
- [x] **7. Check in the Simulator.** Unit and network tests, every screen, a download that outlives the app, and playback while locked.
- [ ] **8. Check on the iPhone. Skipped on 2027-01-01.** Still untested there: the floating window's own buttons and the lock screen controls. Picture in Picture itself works on an iPad simulator.
