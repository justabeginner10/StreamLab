import SwiftUI

/// The inspector as a sheet. The lesson stays visible and usable behind it.
struct InspectorSheet: View {
    let recorder: StreamRecorder
    let extraLog: [LogEntry]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                InspectorTabs(recorder: recorder, extraLog: extraLog).padding()
            }
            .navigationTitle("Stream Inspector")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
    }
}

/// The four tabs. Also used directly inside lesson 16.
struct InspectorTabs: View {
    let recorder: StreamRecorder
    var extraLog: [LogEntry] = []
    @State private var tab = Tab.health

    enum Tab: String, CaseIterable, Identifiable {
        case health = "Health", charts = "Charts", log = "Log", stream = "Stream"
        var id: Self { self }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Picker("Section", selection: $tab) {
                ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            switch tab {
            case .health: HealthTab(recorder: recorder)
            case .charts: ChartsTab(recorder: recorder)
            case .log: LogTab(recorder: recorder, extraLog: extraLog)
            case .stream: StreamTab(facts: recorder.facts, currentNeed: recorder.health.need)
            }
        }
    }
}
