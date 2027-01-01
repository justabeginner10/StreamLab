import AVKit
import SwiftUI

/// Lesson 1: the shortest path from a URL to a playing video.
struct BuiltInPlayerLesson: View {
    @State private var player = AVPlayer(url: VideoStream.bigBuckBunny.url)

    var body: some View {
        LessonScreen(lesson: .builtInPlayer, inspecting: player) {
            VideoPlayer(player: player)
        } controls: {
            ValueRow(title: VideoStream.bigBuckBunny.title, value: VideoStream.bigBuckBunny.owner)
        }
        .onAppear { player.play() }
        // Without this, the sound keeps playing after you go back.
        .onDisappear { player.pause() }
    }
}
