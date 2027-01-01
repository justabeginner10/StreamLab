import AVFoundation
import SwiftUI

/// Our own player: the picture, plus controls drawn over and under it.
struct EnginePlayer: View {
    let engine: PlayerEngine
    /// The DRM lessons need more than a new player item to try again.
    var onRetry: (() -> Void)?
    /// A clearer reason than AVPlayer's own error text, if we have one.
    var failureMessage: String?
    var onLayerCreated: (AVPlayerLayer) -> Void = { _ in }

    var body: some View {
        PlayerSurface(player: engine.player, onLayerCreated: onLayerCreated)
            .overlay { PhaseOverlay(phase: engine.phase, failureMessage: failureMessage, retry: onRetry ?? engine.retry) }
    }
}

/// Covers the picture only when there's something to say.
private struct PhaseOverlay: View {
    let phase: PlaybackPhase
    let failureMessage: String?
    let retry: () -> Void

    var body: some View {
        switch phase {
        case .loading, .buffering:
            ProgressView()
                .controlSize(.large)
                .tint(.white)
                .accessibilityLabel(phase == .loading ? "Loading video" : "Buffering")
        case .failed(let message):
            VStack(spacing: 12) {
                Text("Can't play this video").font(.headline)
                Text(failureMessage ?? message).font(.footnote).multilineTextAlignment(.center)
                Button("Try Again", action: retry).buttonStyle(.borderedProminent)
            }
            .foregroundStyle(.white)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black.opacity(0.75))
        case .idle, .playing, .paused, .ended:
            EmptyView()
        }
    }
}

struct TransportControls: View {
    let engine: PlayerEngine

    private var hasNothingToPlay: Bool {
        switch engine.phase {
        case .idle, .failed: true
        case .loading, .playing, .paused, .buffering, .ended: false
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            SeekBar(engine: engine)
            HStack(spacing: 36) {
                Button("Back 10 seconds", systemImage: "gobackward.10") { engine.skip(by: -10) }
                PlayButton(phase: engine.phase, toggle: engine.togglePlay)
                Button("Forward 10 seconds", systemImage: "goforward.10") { engine.skip(by: 10) }
            }
            .labelStyle(.iconOnly)
            .font(.title2)
            .frame(maxWidth: .infinity)
            .disabled(hasNothingToPlay)
        }
    }
}

/// Also used by the live controls.
struct PlayButton: View {
    let phase: PlaybackPhase
    let toggle: () -> Void

    /// While loading or buffering, play has been requested, so offer pause.
    private var wantsPause: Bool { phase == .playing || phase == .buffering || phase == .loading }

    var body: some View {
        Button(action: toggle) {
            Image(systemName: phase == .ended ? "arrow.counterclockwise" : wantsPause ? "pause.fill" : "play.fill")
                .font(.largeTitle)
                .frame(width: 56, height: 56)
                .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityLabel(phase == .ended ? "Play again" : wantsPause ? "Pause" : "Play")
    }
}

private struct SeekBar: View {
    let engine: PlayerEngine

    private var length: Double {
        engine.duration.isFinite && engine.duration > 0 ? engine.duration : 0
    }

    private var position: Binding<Double> {
        Binding(
            get: { min(engine.currentTime, max(length, 1)) },
            set: { engine.seek(to: $0, precise: false) }
        )
    }

    var body: some View {
        VStack(spacing: 4) {
            Slider(value: position, in: 0...max(length, 1)) {
                Text("Position")
            } onEditingChanged: { isEditing in
                if !isEditing { engine.seek(to: engine.currentTime, precise: true) }
            }
            .disabled(length == 0)
            .accessibilityValue("\(TimeText.format(engine.currentTime)) of \(TimeText.format(engine.duration))")

            HStack {
                Text(TimeText.format(engine.currentTime))
                Spacer()
                Text("Buffered to \(TimeText.format(engine.bufferedUntil))").foregroundStyle(.secondary)
                Spacer()
                Text(TimeText.format(engine.duration))
            }
            .font(.caption.monospacedDigit())
            .accessibilityHidden(true)
        }
    }
}
