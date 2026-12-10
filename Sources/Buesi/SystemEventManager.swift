import AppKit

/// Reagiert auf macOS-Ereignisse – ohne zusätzliche Berechtigungen.
final class SystemEventManager {
    private weak var controller: CatController?
    private var tokens: [NSObjectProtocol] = []

    init(controller: CatController) {
        self.controller = controller

        let ws = NSWorkspace.shared.notificationCenter
        observe(ws, NSWorkspace.willSleepNotification) { $0.pause() }
        observe(ws, NSWorkspace.didWakeNotification) { $0.resume(greet: true) }
        observe(ws, NSWorkspace.screensDidSleepNotification) { $0.pause() }
        observe(ws, NSWorkspace.screensDidWakeNotification) { $0.resume(greet: false) }
        observe(ws, NSWorkspace.willPowerOffNotification) { $0.save() }

        // Mac gesperrt / entsperrt
        let dnc = DistributedNotificationCenter.default()
        observe(dnc, Notification.Name("com.apple.screenIsLocked")) { $0.pause() }
        observe(dnc, Notification.Name("com.apple.screenIsUnlocked")) { $0.resume(greet: true) }

        // Monitore an-/abgesteckt, Auflösung oder Dock geändert
        observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) { $0.screensChanged() }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping (CatController) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            if let c = self?.controller { action(c) }
        }
        tokens.append(token)
    }

    deinit {
        tokens.forEach {
            NSWorkspace.shared.notificationCenter.removeObserver($0)
            DistributedNotificationCenter.default().removeObserver($0)
            NotificationCenter.default.removeObserver($0)
        }
    }
}
