import Foundation
import SwiftData

/// 阅读时长统计：只在阅读器处于前台时计时，每 10 秒汇总一次，切后台或退出时落库。
/// 所有读写都发生在主线程（视图回调与主 RunLoop 上的 Timer），因此标记为 @unchecked Sendable 以便在 Timer 闭包中安全捕获。
final class ReadingTracker: @unchecked Sendable {
    private var lastTick: Date?
    private var pendingSeconds: Double = 0
    private var timer: Timer?
    private var active = false

    func resume() {
        guard !active else { return }
        active = true
        lastTick = Date()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    private func tick() {
        guard active, let last = lastTick else { return }
        let now = Date()
        pendingSeconds += now.timeIntervalSince(last)
        lastTick = now
    }

    func flush(bookID: UUID, context: ModelContext, force: Bool = false) {
        tick()
        guard pendingSeconds >= 15 || (force && pendingSeconds >= 1) else { return }
        let seconds = Int(pendingSeconds.rounded())
        guard seconds > 0 else { return }
        let session = ReadingSession(
            bookID: bookID,
            startedAt: Date().addingTimeInterval(-Double(seconds)),
            seconds: seconds
        )
        context.insert(session)
        pendingSeconds = 0
        try? context.save()
    }

    func pause(bookID: UUID, context: ModelContext) {
        flush(bookID: bookID, context: context, force: true)
        active = false
        timer?.invalidate()
        timer = nil
        lastTick = nil
    }
}
