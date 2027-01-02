# StreamLab

One iOS app for learning how video works, in 16 small lessons. Each lesson is a screen you can run, with short notes and an exercise.

| VOD | DRM | Live |
|---|---|---|
| 1. Play one stream | 7. Simple encryption (AES-128) | 12. Live is different |
| 2. Build our own player | 8. FairPlay, step by step | 13. Rewind and Go Live |
| 3. How quality changes | 9. More than one key | 14. Stay on air (recovery) |
| 4. Audio and subtitles | 10. When there's no key | 15. Low latency |
| 5. Leave the app (background, Picture in Picture) | 11. Protected and offline | |
| 6. Watch offline | | |

Lesson 16 plays any of the streams and compares them. It uses the **Stream Inspector**, which every lesson can open with the chart button:

- **Health:** time to first picture, stalls, dropped frames, network headroom and a rating with reasons.
- **Charts:** speed against need, buffer, picture quality, segment downloads and live delay.
- **Log:** which segment is on screen, quality switches, downloads, DRM steps and errors. You can filter and share it.
- **Stream:** quality levels, codecs, encryption, segment length, server and HTTP version.

The page button next to it shows the stream's **manifest and playlist** as text: the list of quality levels, and the segments of the level playing now.

SwiftUI around AVFoundation, Swift 6, no third-party code.

## Run it

You need Xcode 27 and iOS 27. Open `StreamLab.xcodeproj` and run it in the Simulator.

For a real iPhone, change the bundle identifier in `project.yml`, create `Local.xcconfig` with your own team ID, and run `xcodegen generate` ([XcodeGen](https://github.com/yonaskolb/XcodeGen)):

```
DEVELOPMENT_TEAM = YOURTEAMID
```

Lessons 8 to 11 need a real device, because FairPlay doesn't work in the Simulator. So does Picture in Picture on an iPhone.

## Where to start reading

- `StreamLab/Player/PlayerEngine.swift`: the player that almost every lesson uses.
- `StreamLab/DRM/FairPlayKeyLoader.swift`: the FairPlay key exchange in four steps.
- `StreamLab/Live/LivePlayer.swift`: the live window, Go Live and recovery.
- `StreamLab/Inspector/StreamRecorder.swift`: where all the numbers come from.

## Tests

The tests play real streams, so they need internet. On an iPhone, unlock it first and run them one at a time, or the streams compete for bandwidth:

```
xcodebuild test -scheme StreamLab -destination 'platform=iOS,name=YOUR IPHONE' -parallel-testing-enabled NO
```

## The streams

This project contains no video. It links to public test streams from Apple, Mux, Unified Streaming, JW Player, Deutsche Welle and [Axinom](https://github.com/Axinom/public-test-vectors). They belong to their owners and may stop working. All links are in `StreamLab/Catalog/`.

The DRM tokens in `ProtectedStream.swift` are Axinom's published test tokens, not secrets. In a real app, tokens come from your server and never go into the code.
