import Foundation

// Execute the production callback with a controllable queue. A queued RING or
// NO CARRIER from the retired USB session must not mutate the freshly opened one.
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let source = try String(contentsOf: root.appendingPathComponent("Sources/CellDock/ModemService.swift"))
let start = source.range(of: "    fileprivate func consumeCommandStreamBytes(")!.lowerBound
let end = source.range(of: "    private func handleCallEvent(", range: start..<source.endIndex)!.lowerBound
let operation = String(source[start..<end])
let fixture = """
import Foundation
final class Queue {
    var pending: [() -> Void] = []
    func async(_ work: @escaping () -> Void) { pending.append(work) }
    func drain() { let work = pending; pending = []; work.forEach { $0() } }
}
final class Service {
    var modemGeneration: UInt64 = 1
    var isRunning = true
    var commandStreamAcceptsCallInfo = true
    let queue = Queue()
    var received: [String] = []
    func consumeURCBytes(_ text: String, acceptsCallInfo: Bool) { received.append(text) }
\(operation)
    func enqueue(_ text: String) {
        Array(text.utf8).withUnsafeBufferPointer {
            consumeCommandStreamBytes($0.baseAddress!, length: $0.count)
        }
    }
}
let service = Service()
service.enqueue("RING")
service.queue.drain()
precondition(service.received == ["RING"])
service.enqueue("NO CARRIER")
service.modemGeneration += 1
service.queue.drain()
precondition(service.received == ["RING"], "Old session event leaked into new call state")
service.enqueue("NEW")
service.queue.drain()
precondition(service.received == ["RING", "NEW"])
service.enqueue("STOPPED")
service.isRunning = false
service.queue.drain()
precondition(service.received == ["RING", "NEW"])
print("Call stream generation tests passed")
"""
let directory = FileManager.default.temporaryDirectory.appendingPathComponent("celldock-stream-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: directory) }
let test = directory.appendingPathComponent("main.swift")
try fixture.write(to: test, atomically: true, encoding: .utf8)
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
process.arguments = ["swift", test.path]
try process.run()
process.waitUntilExit()
exit(process.terminationStatus)
