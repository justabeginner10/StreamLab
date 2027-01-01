# StreamLab design

Status: approved on 2027-01-01 ("You build, I study").

## Intent
Learn how video works on iOS by studying one working app, section by section: VOD, then DRM, then live. Claude writes each lesson, explains it, and leaves a small exercise.

## Goals
- Each section works before the next one starts.
- Every lesson is one screen you can run, with short notes and one exercise.
- The player code is readable enough to study, and real enough to reuse at work.

Non-goals: App Store release, accounts, third-party player libraries, DASH/Widevine.
Anti-goal: hiding the interesting parts behind a library or behind `AVPlayerViewController`.

## Sections
1. **VOD:** built-in player; own player; adaptive quality; audio and subtitles; PiP, background audio and lock screen; offline download.
2. **DRM:** AES-128; one FairPlay stream with each step logged; multi-key and HEVC; failures and retries; offline keys.
3. **Live:** live compared with VOD; rewind and Go Live; recovery; low latency.

## Approaches
- **One app with one shared player (chosen):** DRM and live build on the VOD player. Later lessons must not break earlier ones.
- Three apps: simpler each, but the player gets rebuilt three times.
- Apple's built-in player throughout: quick, but hides what we want to learn.

## Constraints
- iOS 27.0 or later (raised from 26.0 for async audio session activation), Swift 6, SwiftUI around AVFoundation, no dependencies.
- `project.yml` is the source of the Xcode project (XcodeGen).
- FairPlay, Picture in Picture and lock screen controls are checked on a real iPhone. Downloads also work in the iOS 27 Simulator.
- The streams belong to other people and may go away. All URLs live in one file.

## Claude's calls
- Key-value observation rather than AVPlayer's newer Observation support, because most existing codebases use it.
- Notes live inside the app, next to the thing they describe.
