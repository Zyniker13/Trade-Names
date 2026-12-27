import AgeCheck
import SwiftUI
import TradeNamesTable
import UIKit

extension View {
    /// Runs the launch age check once this window is on screen.
    func launchAgeCheck() -> some View { modifier(LaunchAgeCheckModifier()) }
}

/// Asks Apple whether an age law applies to this player, and for the age range where one does or where the player is in
/// the United States. No feature here depends on the answer: the game has no servers, accounts, or age-limited content,
/// so the rule is `.none` and access stays full.
private struct LaunchAgeCheckModifier: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.onChange(of: scenePhase, initial: true) { _, phase in
            if !Self.canAsk {
                LaunchAgeCheck.shared.skip()
            } else if phase == .active {
                LaunchAgeCheck.shared.start(Self.ask)
            }
        }
    }

    private static func ask() async -> Bool {
        guard let anchor else { return false }
        let check = AgeCheck(rule: .none, askWhereNotRequired: .everywhere, store: UserDefaultsAgeCheckStore())
        _ = await check.run(from: anchor)
        return true
    }

    /// The simulator has no App Store account to answer for, and its builds carry no entitlements.
    private static var canAsk: Bool {
        #if targetEnvironment(simulator)
            return false
        #else
            return true
        #endif
    }

    private static var anchor: UIViewController? { UIViewController.onTop }
}

extension UIViewController {
    /// Whatever is in front now, to show something over it.
    static var onTop: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
