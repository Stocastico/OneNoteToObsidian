import SwiftUI

// MARK: - NSWindow environment key

private struct HostingWindowKey: EnvironmentKey {
    static let defaultValue: NSWindow? = nil
}

extension EnvironmentValues {
    var hostingWindow: NSWindow? {
        get { self[HostingWindowKey.self] }
        set { self[HostingWindowKey.self] = newValue }
    }
}

// MARK: - Modifier to inject window into environment

struct HostingWindowModifier: ViewModifier {
    @State private var window: NSWindow?

    func body(content: Content) -> some View {
        content
            .background(WindowAccessor(window: $window))
            .environment(\.hostingWindow, window)
    }
}

extension View {
    func injectHostingWindow() -> some View {
        modifier(HostingWindowModifier())
    }
}

// MARK: - NSViewRepresentable that reads the NSWindow

private struct WindowAccessor: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { self.window = view.window }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { self.window = nsView.window }
    }
}
