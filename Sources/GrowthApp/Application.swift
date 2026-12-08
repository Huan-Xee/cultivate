import AppKit
import GrowthUI

@main
struct GrowthApplication {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = GrowthDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
