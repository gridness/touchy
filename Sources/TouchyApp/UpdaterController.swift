import AppKit
import Combine
import Foundation
import Observation
import Sparkle

/// Wraps Sparkle 2 (`SPUStandardUpdaterController`) for the Touchy menu bar popover.
/// Stays dormant until `start()` is called from a bundled `.app` instance.
@MainActor
@Observable
final class UpdaterController {
    private var controller: SPUStandardUpdaterController?
    private var cancellable: AnyCancellable?

    var canCheckForUpdates: Bool = false
    var automaticallyChecksForUpdates: Bool = true {
        didSet {
            guard let updater = controller?.updater else { return }
            if updater.automaticallyChecksForUpdates != automaticallyChecksForUpdates {
                updater.automaticallyChecksForUpdates = automaticallyChecksForUpdates
            }
        }
    }

    var isAvailable: Bool {
        controller != nil
    }

    func start() {
        guard controller == nil, Bundle.main.bundlePath.hasSuffix(".app") else {
            return
        }
        let standard = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        self.controller = standard
        self.automaticallyChecksForUpdates = standard.updater.automaticallyChecksForUpdates
        self.canCheckForUpdates = standard.updater.canCheckForUpdates
        self.cancellable = standard.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] value in
                self?.canCheckForUpdates = value
            }
    }

    func checkForUpdates() {
        guard let controller else { return }
        NSApp.activate()
        controller.checkForUpdates(nil)
    }
}
