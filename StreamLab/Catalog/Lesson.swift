import Foundation

enum Lesson: Int, CaseIterable, Identifiable, Hashable {
    case builtInPlayer = 1, ownPlayer, quality, tracks, background, download
    case simpleEncryption, fairPlay, severalKeys, keyFailures, offlineKeys
    case liveBasics, rewind, recovery, lowLatency
    case inspector

    static let vod: [Lesson] = [.builtInPlayer, .ownPlayer, .quality, .tracks, .background, .download]
    static let drm: [Lesson] = [.simpleEncryption, .fairPlay, .severalKeys, .keyFailures, .offlineKeys]
    static let live: [Lesson] = [.liveBasics, .rewind, .recovery, .lowLatency]
    static let inspect: [Lesson] = [.inspector]

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .builtInPlayer: "Play one stream"
        case .ownPlayer: "Build our own player"
        case .quality: "How quality changes"
        case .tracks: "Audio and subtitles"
        case .background: "Leave the app"
        case .download: "Watch offline"
        case .simpleEncryption: "Simple encryption"
        case .fairPlay: "FairPlay, step by step"
        case .severalKeys: "More than one key"
        case .keyFailures: "When there's no key"
        case .offlineKeys: "Protected and offline"
        case .liveBasics: "Live is different"
        case .rewind: "Rewind and Go Live"
        case .recovery: "Stay on air"
        case .lowLatency: "Low latency"
        case .inspector: "Inspect any stream"
        }
    }

    var summary: String {
        switch self {
        case .builtInPlayer: "Apple's player, in three lines."
        case .ownPlayer: "Play, seek, buffering and errors."
        case .quality: "Watch HLS switch levels, then cap it."
        case .tracks: "List the tracks and switch between them."
        case .background: "Picture in Picture, background audio, lock screen."
        case .download: "Save a stream and play it without internet."
        case .simpleEncryption: "AES-128, and why it isn't DRM."
        case .fairPlay: "Watch the key exchange as it happens."
        case .severalKeys: "Separate keys for sound, SD and HD."
        case .keyFailures: "Break it on purpose, then recover."
        case .offlineKeys: "Save the video and its key."
        case .liveBasics: "A playlist that never ends."
        case .rewind: "A seek bar for a moving window."
        case .recovery: "Fall behind, lose the connection, recover."
        case .lowLatency: "Measure the delay, then change it."
        case .inspector: "Health, charts, logs and a comparison."
        }
    }

    var notes: LessonNotes {
        switch self {
        case .builtInPlayer: LessonNotes(
            ideas: [
                "An .m3u8 link isn't a video. It's a small text file, called a playlist, that lists the same video at several quality levels. Each level has its own playlist, which lists short pieces of video called segments.",
                "This way of sending video is HLS. AVPlayer reads the playlists, downloads segments in order, decodes them and keeps sound and picture together.",
                "VideoPlayer gives you Apple's finished controls. It's the right choice when you don't need your own design.",
            ],
            files: ["Lessons/VOD/BuiltInPlayerLesson.swift", "Catalog/VideoStream.swift"],
            exercise: "Open the Big Buck Bunny link in a text editor or with curl. Find the five quality levels, then open one of them and work out how long each segment is."
        )
        case .ownPlayer: LessonNotes(
            ideas: [
                "Three objects share the work. AVURLAsset describes the video, AVPlayerItem is one playback of it, and AVPlayer does the playing.",
                "Pressing play is only a request. AVPlayer may wait until it has enough video, so the button and the spinner follow timeControlStatus, not the tap.",
                "While you drag, we seek to nearby keyframes because they draw quickly. When you let go, we seek to the exact time.",
                "A failed AVPlayerItem can't be reused. Try Again makes a new one at the same position.",
            ],
            files: ["Player/PlayerEngine.swift", "Player/PlaybackPhase.swift", "Player/PlayerControls.swift"],
            exercise: "Add a speed button with 1x, 1.5x and 2x. Hint: look at player.defaultRate. What goes wrong if you set player.rate while the video is paused?"
        )
        case .quality: LessonNotes(
            ideas: [
                "AVPlayer measures how fast segments arrive and picks the level it can keep up with. It often starts low to show a picture quickly, then climbs.",
                "\"Level bitrate\" is what the current quality level needs. \"Measured speed\" is what your network delivers. When speed falls below the need, the player drops a level, or stalls.",
                "A cap only affects segments that haven't been downloaded yet. Anything already buffered plays at its old quality, so the change can take a while to show.",
                "The access log is where streaming apps get the numbers for their quality dashboards. It gets a new entry when the level changes.",
            ],
            files: ["Player/QualityMonitor.swift", "Lessons/VOD/QualityLesson.swift"],
            exercise: "Streaming apps often save data on mobile networks. Limit quality there only, using preferredPeakBitRateForExpensiveNetworks. How would you check that it works?"
        )
        case .tracks: LessonNotes(
            ideas: [
                "HLS keeps sound and subtitles in separate playlists, so adding a language doesn't mean encoding the video again.",
                "AVFoundation calls each set of choices a media selection group: one for audible tracks, one for legible text. You select an option on the AVPlayerItem.",
                "Forced subtitles cover only foreign lines in an otherwise understood film. Players show them automatically, so we leave them out of the menu.",
                "On a real iPhone you may see one more language than the stream offers. iOS can translate subtitles into your language by itself.",
            ],
            files: ["Player/TrackSelector.swift", "Lessons/VOD/TracksLesson.swift"],
            exercise: "Remember the chosen subtitle language and select it when the lesson opens again. Save the language code, not the position in the list. Why?"
        )
        case .background: LessonNotes(
            ideas: [
                "iOS normally stops an app that leaves the screen. Three things together keep the sound going: the audio background mode in Info.plist, a .playback audio session, and a player allowed to continue in the background.",
                "Turning the audio session on can take a moment, because iOS may have to quiet another app or wake up headphones. Waiting for it on the main thread would freeze the screen, so we use the async calls that are new in iOS 27.",
                "The .playback category also means sound is heard when the phone is on silent.",
                "The lock screen doesn't know about your player. You tell it the title, the length, the position and the speed, and it works out the moving time by itself.",
                "Picture in Picture needs the AVPlayerLayer, which is why our player view hands it over.",
            ],
            files: ["Player/PictureInPicture.swift", "Player/NowPlaying.swift", "Player/AudioSession.swift", "Lessons/VOD/BackgroundLesson.swift"],
            exercise: "Add a picture to the lock screen with MPMediaItemArtwork. Careful: iOS asks for the image on a background thread, and Swift 6 will stop the app if that closure belongs to the main actor."
        )
        case .download: LessonNotes(
            ideas: [
                "You can't save an HLS stream with an ordinary download, because it's hundreds of files. AVAssetDownloadURLSession collects them into one .movpkg package.",
                "You choose what to save. This lesson picks levels up to 2 Mbps, which keeps the file small.",
                "A background session keeps going after you leave the app. When the app starts again, it reconnects to downloads that are still running.",
                "Save the path relative to the home folder. iOS can move the app's folder when the app updates, and a full path would then point nowhere.",
            ],
            files: ["Player/DownloadManager.swift", "Player/DownloadStore.swift", "Lessons/VOD/DownloadLesson.swift"],
            exercise: "Show the size of the downloaded video next to the Delete button. A .movpkg is a folder, so you'll need to add up the files inside it."
        )
        case .simpleEncryption: LessonNotes(
            ideas: [
                "AES-128 locks every segment with a 16-byte key. The playlist says where to get the key, and AVPlayer does the rest, so this lesson needed no extra player code.",
                "The panel above does by hand what AVPlayer does: it reads the playlist, downloads the key and opens the first segment. A video segment starts with the byte 47. Before decryption it doesn't.",
                "That's why this isn't DRM. Anyone with the link can download the key too. You can put the key behind a login, but after that the app still holds the real key and could copy it.",
            ],
            files: ["DRM/HLSPlaylist.swift", "DRM/SimpleEncryption.swift", "Lessons/DRM/SimpleEncryptionLesson.swift"],
            exercise: "Open the second segment as well. The playlist has no IV, so HLS uses the segment's number as the IV. What do you see if you use the wrong number? Look closely: only part of the result is damaged."
        )
        case .fairPlay: LessonNotes(
            ideas: [
                "With FairPlay, the playlist has no web address for the key, only a name that starts with skd://. AVPlayer can't fetch that, so it asks your app through AVContentKeySession.",
                "Your app is a messenger. It carries a locked request (SPC) to the license server and a locked key (CKC) back. It can't open either one.",
                "The token is how the server knows this viewer may watch. In a real app, your server makes one after checking the subscription.",
                "The key is used by protected parts of iOS, so screenshots and screen recordings of the video come out black.",
            ],
            files: ["DRM/FairPlayKeyLoader.swift", "DRM/LicenseClient.swift", "DRM/ProtectedPlayer.swift"],
            exercise: "The app certificate rarely changes, but we download it every time. Save it on disk and measure how much sooner the video starts. When should you download it again?"
        )
        case .severalKeys: LessonNotes(
            ideas: [
                "Studios often want HD locked with a different key than SD. Then the server can give a phone with weaker protection only the SD key.",
                "AVPlayer asks for a key only when it needs one. Limit the quality to 480p and the HD key is never requested. Even without the limit, it may stay in SD for a while, and then you see two keys instead of three.",
                "HEVC or H.264 makes no difference to your key code. Only the video inside the segments changes.",
            ],
            files: ["Lessons/DRM/SeveralKeysLesson.swift", "Catalog/ProtectedStream.swift"],
            exercise: "Ask for the keys before the viewer presses play, with processContentKeyRequest. Streaming apps do this to start faster. Where would you get the key names from?"
        )
        case .keyFailures: LessonNotes(
            ideas: [
                "Always answer a key request, even when you have no key. If you don't, AVPlayer waits and the viewer sees an endless spinner.",
                "Ask whether trying again could help. A lost connection might come back, so we try three times. A refused token will be refused again, so we stop at once. AVPlayer then asks for the key one more time by itself, which is why the log repeats.",
                "Check what you downloaded. Axinom's server answers a wrong certificate address with a web page and status 200, which looks like success.",
                "AVPlayer's own message after a key failure is vague. Keep the reason you got from the server, and show that.",
                "Try Again needs a new asset and a new key request, not just a new player item.",
            ],
            files: ["DRM/LicenseClient.swift", "DRM/ProtectedPlayer.swift", "Lessons/DRM/KeyFailuresLesson.swift"],
            exercise: "Real tokens expire, often within minutes. When the server answers 401 or 403, get a new token once and try again. How do you avoid an endless loop if the new token is refused too?"
        )
        case .offlineKeys: LessonNotes(
            ideas: [
                "A downloaded FairPlay video stays locked on disk. To play it offline you need its key as well, so you save two things.",
                "A streaming key can't be saved. You ask iOS for a persistable key request instead, and the server must allow it. Axinom's test token does.",
                "The saved key file is locked to this device. Copying it to another phone is useless.",
                "Servers can limit a saved key, for example to 48 hours after you start watching. iOS enforces that and sometimes hands you an updated key to save.",
            ],
            files: ["DRM/KeyStore.swift", "DRM/FairPlayKeyLoader.swift", "Lessons/DRM/OfflineKeysLesson.swift"],
            exercise: "Delete only the key, turn on Airplane Mode and press play. Then add a message that tells the viewer to go online once to renew the download."
        )
        case .liveBasics: LessonNotes(
            ideas: [
                "A VOD playlist ends with the line EXT-X-ENDLIST. A live one doesn't, so AVPlayer loads it again every few seconds to find new segments.",
                "Old segments drop off the top as new ones are added at the bottom. Watch the first segment's number grow while the count stays about the same.",
                "A live stream has no length, so the seek bar from lesson 2 has nothing to show. Switch to the VOD stream to compare. The next lesson builds a better one.",
            ],
            files: ["Live/PlaylistWatcher.swift", "Lessons/Live/LiveBasicsLesson.swift"],
            exercise: "A football match is live, and becomes VOD when it ends. What changes in the playlist at that moment? Use PlaylistWatcher to spot it, and decide what your player should show."
        )
        case .rewind: LessonNotes(
            ideas: [
                "Instead of a length, a live item has seekableTimeRanges: the window you can move around in. Both ends move forward all the time.",
                "The right end isn't this very second. AVPlayer stays a few segments back, so there's always something ready to play.",
                "\"Live\" needs some tolerance. The window grows one segment at a time, so your distance from its end goes up and down even while you watch live.",
                "Pausing live TV means falling behind. That's why Go Live appears after a while.",
            ],
            files: ["Live/LivePlayer.swift", "Live/LiveMath.swift", "Live/LiveControls.swift"],
            exercise: "Add a \"Start from the beginning\" button that jumps to the oldest part of the window. Don't go exactly to the edge. What happens to that position a few seconds later?"
        )
        case .recovery: LessonNotes(
            ideas: [
                "Remember what the viewer wanted. Someone watching live should be brought back to live. Someone who rewound should stay where they were.",
                "Seconds can't be used to find your place after a reconnect, because every new player item starts counting again. A date works, so we save the broadcast time.",
                "When the connection drops, AVPlayer often reports no error and just keeps buffering. We treat 12 seconds of that as a lost connection.",
                "Each retry waits longer than the last, so that a million phones don't hit a struggling server at once. If iOS says the network is back, we try right away.",
            ],
            files: ["Live/LivePlayer.swift", "Live/LiveMath.swift", "Lessons/Live/RecoveryLesson.swift"],
            exercise: "All viewers of a match lose the stream at the same second, so all of them retry at the same second too. Add a small random extra wait. Where does it belong so that it can still be tested?"
        )
        case .lowLatency: LessonNotes(
            ideas: [
                "The delay here is the phone's clock minus the time stamped into the stream. It's only as good as those two clocks.",
                "Normal HLS waits for whole segments, and the player keeps about three in reserve. That's why longer segments mean a longer delay.",
                "Low-Latency HLS splits segments into parts of under a second and publishes each one as soon as it's ready. AVPlayer does this by itself when the stream supports it.",
                "Less delay means less in reserve, so a weak network stalls sooner. Choosing a longer distance trades delay for safety.",
            ],
            files: ["Live/LivePlayer.swift", "Lessons/Live/LowLatencyLesson.swift"],
            exercise: "Two friends watch the same match in different rooms and one hears the goal first. Use the delay to keep both phones at the same distance. Which settings would you share between them?"
        )
        case .inspector: LessonNotes(
            ideas: [
                "Quality of service (QoS) is how well playback works for the viewer. Streaming teams watch four numbers above all: time to first picture, stalls, picture quality and failures.",
                "No single source knows everything. AVFoundation's metrics report each download, the access log has the totals, and the playlist tells us which segment is on screen.",
                "Don't count every wait as a stall. Waiting after a seek or a pause is normal. Mixing them up makes a healthy stream look broken.",
                "Subscribe to each metric type separately. In our tests, asking for all of them at once lost most of the events without any error.",
            ],
            files: ["Inspector/StreamRecorder.swift", "Inspector/Health.swift", "Inspector/SegmentPosition.swift", "Inspector/ChartsTab.swift"],
            exercise: "Use Apple's Network Link Conditioner to slow your iPhone down to 3G, and watch the charts. Which number warns you first that a stall is coming?"
        )
        }
    }
}

struct LessonNotes {
    let ideas: [String]
    let files: [String]
    let exercise: String
}
