# Section 2 (DRM) Implementation Plan

> **For agentic workers:** executed natively in one session. Section 3 (live) gets its own plan.

**Goal:** Five DRM lessons, from simple encryption to protected offline playback.
**Architecture:** `FairPlayKeyLoader` answers key requests and writes down every step. `ProtectedPlayer` joins it to the `PlayerEngine` from Section 1, which stays unchanged.
**Tech Stack:** AVContentKeySession, URLSession, CommonCrypto (lesson 7 only). No third-party code.
**Spec:** docs/superpowers/specs/2027-01-01-streamlab-design.md

## Global Constraints
- iOS 27.0+. All stream links, license servers and public test tokens live in `Catalog/`.

## Review Focus
1. Wrong token: show the server's refusal, and don't retry it.
2. No network or a server fault: retry twice with a pause, then explain.
3. Try Again must make a new asset and a new key request.
4. Offline playback must not contact the license server when a key is saved.
5. FairPlay can't run in the Simulator: say so on screen.

## Tasks
- [x] **7. AES-128.** `HLSPlaylist` (variants, segments, key line), `SimpleEncryption.decrypt`. Tests: parsing, and opening a real segment.
- [x] **8. FairPlay.** `FairPlayServer`, `LicenseClient`, `FairPlayKeyLoader`, key log on screen.
- [x] **9. Several keys.** Multi-key and HEVC streams. Test: capping quality means the HD key is never requested.
- [x] **10. Failures.** `RetryPolicy`, wrong token, server down, missing certificate. Tests: focus 1 to 3.
- [x] **11. Offline keys.** `KeyStore`, persistable keys with a downloaded video. Test: focus 4.
- [x] **12. Check without the phone.** Pure tests in the Simulator. FairPlay tests and all FairPlay screens on this Mac (Swift package and Mac Catalyst copies), with the real license server.
- [x] **13. Run `FairPlayTests` on the iPhone.** Everything passed. The HD key needed a run on its own, because parallel tests share the bandwidth.
- [ ] **14. Look at lessons 8 to 11 on the iPhone.**

## Found while building
- Creating a FairPlay session in the Simulator crashes the app, so `FairPlaySupport` is checked first.
- AVPlayer asks for a failed key a second time by itself.
- Axinom's server answers a wrong certificate address with a web page and status 200.
