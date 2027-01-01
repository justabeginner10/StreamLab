import SwiftUI

/// The key exchange, one line per step.
struct KeyLogView: View {
    let steps: [KeyStep]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Key exchange").font(.headline).accessibilityAddTraits(.isHeader)
            if steps.isEmpty {
                Text("Waiting for AVPlayer to ask for a key.").foregroundStyle(.secondary)
            }
            ForEach(steps) { KeyStepRow(step: $0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct KeyStepRow: View {
    let step: KeyStep

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(step.title)
                Text(step.detail).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch step.kind {
        case .asked: "questionmark.circle"
        case .working: "arrow.right.circle"
        case .done: "checkmark.circle.fill"
        case .failed: "exclamationmark.triangle.fill"
        }
    }

    private var color: Color {
        switch step.kind {
        case .asked, .working: .accentColor
        case .done: .green
        case .failed: .red
        }
    }
}

struct SimulatorNotice: View {
    var body: some View {
        if !FairPlaySupport.isAvailable {
            Label(
                "FairPlay can't play in the Simulator. Run this lesson on an iPhone, or choose My Mac in Xcode.",
                systemImage: "iphone.slash"
            )
            .font(.subheadline)
        }
    }
}

/// The player that every FairPlay lesson shows.
struct ProtectedPlayerView: View {
    let player: ProtectedPlayer

    var body: some View {
        EnginePlayer(engine: player.engine, onRetry: player.retry, failureMessage: player.keys?.failure)
    }
}
