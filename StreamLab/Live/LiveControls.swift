import SwiftUI

/// The live picture, with a message while it reconnects.
struct LivePlayerView: View {
    let live: LivePlayer

    var body: some View {
        EnginePlayer(engine: live.engine, onRetry: live.retry)
            .overlay {
                if case .reconnecting(let attempt) = live.connection {
                    VStack(spacing: 12) {
                        ProgressView().controlSize(.large).tint(.white)
                        Text("Reconnecting, try \(attempt)")
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.black)
                }
            }
    }
}

/// Play, skip, a seek bar over the moving window, and Go Live.
struct LiveControls: View {
    let live: LivePlayer

    var body: some View {
        VStack(spacing: 12) {
            LiveSeekBar(live: live)
            HStack(spacing: 36) {
                Button("Back 10 seconds", systemImage: "gobackward.10") { live.skip(by: -10) }
                PlayButton(phase: live.engine.phase, toggle: live.togglePlay)
                Button("Forward 10 seconds", systemImage: "goforward.10") { live.skip(by: 10) }
            }
            .labelStyle(.iconOnly)
            .font(.title2)
            .disabled(live.window == nil)
            LiveBadge(isAtLive: live.isAtLive, isReady: live.window != nil, goLive: live.goLive)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct LiveBadge: View {
    let isAtLive: Bool
    let isReady: Bool
    let goLive: () -> Void

    var body: some View {
        Group {
            if isAtLive || !isReady {
                Label("Live", systemImage: "circle.fill")
                    .foregroundStyle(isReady ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .fontWeight(.semibold)
            } else {
                Button("Go Live", systemImage: "forward.end.fill", action: goLive).buttonStyle(.borderedProminent)
            }
        }
        // Keeps the layout still when the label and button swap.
        .frame(minHeight: 40)
    }
}

private struct LiveSeekBar: View {
    let live: LivePlayer

    private var window: ClosedRange<Double> { live.window ?? 0...1 }

    private var position: Binding<Double> {
        Binding(
            get: { min(max(live.engine.currentTime, window.lowerBound), window.upperBound) },
            set: { live.seek(to: $0, precise: false) }
        )
    }

    var body: some View {
        VStack(spacing: 4) {
            Slider(value: position, in: window) {
                Text("Position")
            } onEditingChanged: { isEditing in
                if !isEditing { live.seek(to: live.engine.currentTime, precise: true) }
            }
            .disabled(live.window == nil)
            .accessibilityValue(live.isAtLive ? "Live" : "\(TimeText.format(live.behind)) behind live")

            HStack {
                // The oldest moment you can still go back to.
                Text(live.window == nil ? "" : "-\(TimeText.format(window.upperBound - window.lowerBound))")
                Spacer()
                if !live.isAtLive, live.window != nil {
                    Text("\(TimeText.format(live.behind)) behind").foregroundStyle(.secondary)
                }
                Spacer()
                Text("Now")
            }
            .font(.caption.monospacedDigit())
            .accessibilityHidden(true)
        }
    }
}
