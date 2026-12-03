import Foundation

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let source = try String(contentsOf: root.appendingPathComponent("Sources/CellDock/ModemService.swift"), encoding: .utf8)
let models = try String(contentsOf: root.appendingPathComponent("Sources/CellDock/CallModels.swift"), encoding: .utf8)
let start = source.range(of: "    private func terminateAndConfirmCall(")!.lowerBound
let end = source.range(of: "    private func setCallIdle(", range: start..<source.endIndex)!.lowerBound
let operation = String(source[start..<end]).replacingOccurrences(of: "private func", with: "func")
let deadline = String(models[..<models.range(of: "struct AutomaticAnswerGate")!.lowerBound])
let fixture = """
\(deadline)
enum CallPhase { case active, idle, ending, recovering }
enum CallEndReason { case localHangup, failed }
struct CallEndEvidence { enum Source { case localAction, internalFailure }; var source: Source }
struct Snapshot { var phase = CallPhase.active; var lastError: String?; var audioActive = true; var recoveryTimedOut = false }
struct Response { var output = "OK" }
enum Presence { case empty, present([Int]), unknown(String), differentDevice }
enum L10n { static func tr(_ s: String, _ args: String...) -> String { s } }
final class Audio { func setMediaEnabled(_ enabled: Bool) {} }
final class Service {
    var callSnapshot = Snapshot()
    var clock: Double = 0
    var deadline = CallRecoveryDeadline()
    var queries = 0
    var hangups = 0
    var appliedActive = false
    var result = Presence.present([1])
    var isOpen = true
    let voiceAudio = Audio()
    func cancelPendingQDCMediaSession() {}
    func publishCallSnapshot() {
        callSnapshot.recoveryTimedOut = deadline.update(phase: callSnapshot.phase, now: clock)
    }
    func callCommand(_ command: String, timeout: Int) -> Response { hangups += 1; clock += 3; return Response() }
    func queryCallPresence() -> Presence { queries += 1; clock += 12; return result }
    func applyCallInfo(_ call: Int) { appliedActive = true; callSnapshot.phase = .active; publishCallSnapshot() }
    func invalidateCallAction() {}
    func finishConfirmedCallEnd(reason: CallEndReason, evidence: CallEndEvidence) -> Bool {
        callSnapshot.phase = .idle; publishCallSnapshot(); return true
    }
\(operation)
}
let slow = Service()
precondition(!slow.terminateAndConfirmCall(reason: .localHangup))
precondition(slow.queries == 2, "Do not start another CLCC query after the shared deadline")
precondition(slow.hangups == 2, "Do not resend ATH after the shared deadline")
precondition(!slow.appliedActive, "CLCC still-active during hangup must not reset the ending phase/deadline")
precondition(slow.callSnapshot.phase == .recovering && slow.callSnapshot.recoveryTimedOut)
let ended = Service()
ended.result = .empty
precondition(ended.terminateAndConfirmCall(reason: .localHangup))
precondition(ended.callSnapshot.phase == .idle && !ended.callSnapshot.recoveryTimedOut)
print("Hangup confirmation deadline tests passed")
"""
let directory = FileManager.default.temporaryDirectory.appendingPathComponent("celldock-hangup-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: directory) }
let file = directory.appendingPathComponent("main.swift")
try fixture.write(to: file, atomically: true, encoding: .utf8)
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
process.arguments = ["swift", file.path]
try process.run()
process.waitUntilExit()
exit(process.terminationStatus)
