import Foundation

@MainActor
protocol SettingsPresenting: AnyObject {
    func install()
    func show()
}
