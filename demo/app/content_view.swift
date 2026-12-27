import SwiftUI
import UIKit

struct ContentView: View {
    private enum Phase: Int {
        case idle = 0
        case kaslr = 1
        case exploit = 2
        case find = 3
        case remote = 4        // remotecall'ing... (1/3)
        case done = 5
        case failed = 6
        case remote2 = 7       // remotecall'ing... (2/3)
        case remote3 = 8       // remotecall'ing... (3/3)
    }

    @State private var phase: Phase = .idle
    @State private var failureDetail = ""
    @State private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    private var title: String {
        switch phase {
        case .idle: return "do it"
        case .failed: return "failed — reboot and try again"
        case .kaslr: return "defeating kASLR..."
        case .exploit: return "open TikTok now!"
        case .find: return "open TikTok now!"
        case .remote: return "open TikTok now! (1/3)"
        case .remote2: return "open TikTok now! (2/3)"
        case .remote3: return "open TikTok now! (3/3)"
        case .done: return "done!"
        }
    }

    private var isEnabled: Bool {
        phase == .idle || phase == .done || phase == .failed
    }

    private var isBlue: Bool {
        phase == .idle || phase == .done
    }

    var body: some View {
        VStack {
            Spacer()
            Button(action: run) {
                Text(title)
                    .foregroundColor(isBlue ? .blue : .primary)
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            if phase == .idle {
                Text("Tap do it, then open TikTok immediately and keep it open until injection finishes.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                    .padding(.top, 12)
            }
            if phase == .failed && !failureDetail.isEmpty {
                Text(failureDetail)
                    .font(.footnote.monospaced())
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                    .padding(.top, 12)
            }
            Spacer()
        }
        .navigationTitle("Demo")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if CommandLine.arguments.contains("--auto-run") {
                // Give the first frame a moment to render before starting.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    run()
                }
            }
        }
    }

    private func endBackgroundTask() {
        if backgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
    }

    private func run() {
        guard isEnabled else { return }
        phase = .kaslr
        // Keep Demo alive briefly while it runs in the background after the
        // user switches to TikTok; the injection work completes there.
        endBackgroundTask()
        backgroundTask = UIApplication.shared.beginBackgroundTask(
            withName: "TikTok injection") {
            endBackgroundTask()
        }
        // Long exploit phases: keep the display from sleeping mid-run.
        UIApplication.shared.isIdleTimerDisabled = true
        RemoteCallRun { newPhase in
            DispatchQueue.main.async {
                if let mapped = Phase(rawValue: Int(newPhase.rawValue)) {
                    phase = mapped
                    if mapped == .failed {
                        failureDetail = Self.readFailureDetail()
                        UIApplication.shared.isIdleTimerDisabled = false
                        endBackgroundTask()
                    } else if mapped == .done {
                        endBackgroundTask()
                    }
                }
            }
        }
    }

    private static func readFailureDetail() -> String {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return ""
        }
        let path = docs.appendingPathComponent("Demo.log")
        guard let text = try? String(contentsOf: path, encoding: .utf8) else {
            return "Demo.log not found"
        }
        let lines = text.split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.last ?? "Demo.log is empty"
    }
}
