import SwiftUI

/// Lesson 14: cause trouble, then watch the player deal with it.
struct RecoveryLesson: View {
    @State private var live = LivePlayer()

    var body: some View {
        @Bindable var live = live
        LessonScreen(lesson: .recovery, inspecting: live.engine.player, extraLog: live.events.map(\.logEntry)) {
            LivePlayerView(live: live)
        } controls: {
            LiveControls(live: live)
            VStack(alignment: .leading, spacing: 14) {
                Text("Cause trouble").font(.headline).accessibilityAddTraits(.isHeader)
                Button("Fall 60 Seconds Behind", systemImage: "tortoise", action: live.pretendToFallBehind)
                    .buttonStyle(.bordered)
                    .disabled(live.window == nil)
                Toggle("Cut the connection", isOn: $live.isConnectionCut)
                Text("This points the player at a broken link. For the real thing, use Airplane Mode on an iPhone.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            LiveEventList(events: live.events)
        }
        .task { await live.run(.unifiedLive) }
    }
}

private struct LiveEventList: View {
    let events: [LiveEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What the player did").font(.headline).accessibilityAddTraits(.isHeader)
            if events.isEmpty {
                Text("Nothing yet. Everything is fine.").foregroundStyle(.secondary)
            }
            ForEach(events) { event in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(event.time, format: .dateTime.hour().minute().second())
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text(event.text)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
