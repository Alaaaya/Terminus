import AVFoundation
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
    private static var keepAlivePlayer: AVAudioPlayer?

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

    private func startKeepAliveAudio() {
        if Self.keepAlivePlayer != nil { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default,
                                    options: [.mixWithOthers])
            try session.setActive(true)
            let sampleRate = 44100
            let frames = sampleRate
            let dataSize = frames * 2
            var wav = Data()
            func le16(_ v: UInt16) {
                wav.append(UInt8(v & 0xff))
                wav.append(UInt8((v >> 8) & 0xff))
            }
            func le32(_ v: UInt32) {
                le16(UInt16(v & 0xffff))
                le16(UInt16((v >> 16) & 0xffff))
            }
            wav.append(contentsOf: Array("RIFF".utf8))
            le32(UInt32(36 + dataSize))
            wav.append(contentsOf: Array("WAVE".utf8))
            wav.append(contentsOf: Array("fmt ".utf8))
            le32(16)
            le16(1)
            le16(1)
            le32(UInt32(sampleRate))
            le32(UInt32(sampleRate * 2))
            le16(2)
            le16(16)
            wav.append(contentsOf: Array("data".utf8))
            le32(UInt32(dataSize))
            for i in 0..<frames {
                let sample: Int16 = ((i / 22050) % 2 == 0) ? 1 : -1
                le16(UInt16(bitPattern: sample))
            }
            let player = try AVAudioPlayer(data: wav,
                                           fileTypeHint: AVFileType.wav.rawValue)
            player.numberOfLoops = -1
            player.volume = 0.01
            player.prepareToPlay()
            player.play()
            Self.keepAlivePlayer = player
            NSLog("[Demo] keepalive audio started")
        } catch {
            NSLog("[Demo] keepalive audio failed: %@", error.localizedDescription)
        }
    }

    private func stopKeepAliveAudio() {
        Self.keepAlivePlayer?.stop()
        Self.keepAlivePlayer = nil
        try? AVAudioSession.sharedInstance().setActive(false,
            options: [.notifyOthersOnDeactivation])
    }

    private func run() {
        guard isEnabled else { return }
        phase = .kaslr
        // Keep Demo alive while it runs in the background after the user
        // switches to TikTok; the injection work completes there.
        startKeepAliveAudio()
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
                        stopKeepAliveAudio()
                        endBackgroundTask()
                    } else if mapped == .done {
                        stopKeepAliveAudio()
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
