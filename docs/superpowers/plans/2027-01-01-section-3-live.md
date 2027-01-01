# Section 3 (Live) Implementation Plan

> **For agentic workers:** executed natively in one session.

**Goal:** Four live lessons: how live differs, rewind and Go Live, recovery, low latency.
**Architecture:** `LivePlayer` wraps the unchanged `PlayerEngine`. One loop, tied to the screen's task, reads the window twice a second and decides whether to reconnect or catch up. The decisions are pure functions in `LiveMath`.
**Tech Stack:** AVFoundation, Network (to notice that the connection is back). No third-party code.
**Spec:** docs/superpowers/specs/2027-01-01-streamlab-design.md

## Measured on 2027-01-01
| Stream | Window | Delay from real time | Recommended distance |
|---|---|---|---|
| DW News | 30 min | 26 s | 18 s |
| Unified | 10 min | 10 s | 6 s |
| Mux low latency | 19 s | 5 s | 2.2 s |

## Global Constraints
- iOS 27.0+. All stream links live in `Catalog/VideoStream.swift`.

## Review Focus
1. The position can be slightly past the window's end: show 0 seconds behind, not a negative number.
2. Someone who rewound must not be thrown back to live, not even after a reconnect.
3. Seconds mean something different in each player item, so a reconnect returns to a date.
4. Endless buffering counts as a lost connection, because AVPlayer may never report an error.
5. Leaving the screen stops the loop, the retries and the sound.

## Tasks
- [x] **12. Live is different.** `PlaylistWatcher`, `HLSPlaylist.hasEnd`.
- [x] **13. Rewind and Go Live.** `LiveMath`, `LivePlayer`, `LiveControls`. Tests: focus 1 and 2.
- [x] **14. Recovery.** Reconnect with waits, catch up after falling behind. Tests: focus 2, 3 and 5.
- [x] **15. Low latency.** Measured delay, configurable distance. Test: a longer distance gives a longer delay.
- [x] **16. Check.** All tests and every live screen in the Simulator. The live tests also passed on the iPhone, before the last change to lesson 15.
- [x] **17. Run everything on the iPhone.** All tests passed one at a time, in 78 seconds. An earlier run failed because the phone locked itself, so the tests now keep the screen awake.

## Found while building
- While a live stream loads, AVPlayer reports position 0, which looks like being as far behind as possible.
- AVPlayer moves the end of the window by itself when you choose a longer distance from live.
