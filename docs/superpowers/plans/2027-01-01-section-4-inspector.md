# Section 4 (Stream Inspector) Implementation Plan

> **For agentic workers:** executed natively in one session. Approved as "Build it all".

**Goal:** Live QoS numbers, charts, a log and stream details in every lesson, plus lesson 16 to compare all streams.
**Architecture:** `StreamRecorder` listens to an `AVPlayer` and publishes plain values. Four tabs read them. `PlayerEngine` stays unchanged.
**Tech Stack:** AVFoundation metrics, Swift Charts. No third-party code.
**Spec:** docs/superpowers/specs/2027-01-01-streamlab-design.md

## Measured first
`allMetrics()` loses most events. One `metrics(forType:)` per type gets them all (Big Buck Bunny: 14 segments instead of 0).

## Global Constraints
- iOS 27.0+. At most 10 minutes of samples. Runs only while a lesson is open.
- Missing data reads "Not reported", never zero.
- Shared logs contain no headers, tokens or URL queries.

## Review Focus
1. Waiting after a seek or a pause is not a stall.
2. A new player item (retry, reconnect, other stream) starts new numbers.
3. Live segments are found by date, VOD segments by position.
4. Impossible values from the system (negative times, -1 bytes) become "Not reported".
5. Downloaded files have no playlist to read.

## Tasks
- [x] **18. Recorder.** `HLSPlaylist.timeline`, `SegmentPosition`, `Health`, `StreamRecorder`. Tests: focus 1 to 4.
- [x] **19. Tabs.** Health, Charts, Log, Stream.
- [x] **20. Everywhere.** A button in lessons 1 to 15; lesson 16 with a comparison.
- [x] **21. Check in the Simulator.** All tests, and the inspector on VOD, live and low-latency streams.
- [x] **22. Check on the iPhone.** All tests passed, including a new one that records a FairPlay stream.

## Found while building
- A playlist answered from the cache has no connection details, so the probe ignores the cache.
- The first segment can be known before the first picture. It is logged only once it is really on screen.
- Close to live, the current segment is newer than our copy of the playlist, so we count on from the last one.
- Going back to the automatic distance in lesson 15 could stop about 10 seconds short of live. It now checks until it gets there.
- AVPlayer may stay in SD for a while on a fast network, so the HD key test now starts at the first level in the playlist.
