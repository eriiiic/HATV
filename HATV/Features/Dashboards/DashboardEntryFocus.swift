import SwiftUI

/// Pressing Down on the dashboard's top bar did not reach the cards on some real dashboards
/// (a full-width header card sits between them). The top bar sets this focus binding, and the
/// first control below it, the first favourite or else the first view badge, takes focus.
private struct DashboardEntryFocusKey: EnvironmentKey {
    static var defaultValue: FocusState<Bool>.Binding? { nil }
}

extension EnvironmentValues {
    var dashboardEntryFocus: FocusState<Bool>.Binding? {
        get { self[DashboardEntryFocusKey.self] }
        set { self[DashboardEntryFocusKey.self] = newValue }
    }
}

/// Binds `.focused` only when a binding is given, so just one control owns the entry point.
struct OptionalFocusedModifier: ViewModifier {
    let binding: FocusState<Bool>.Binding?

    func body(content: Content) -> some View {
        if let binding {
            content.focused(binding)
        } else {
            content
        }
    }
}
