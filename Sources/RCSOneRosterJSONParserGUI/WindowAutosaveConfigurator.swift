import AppKit
import SwiftUI

struct WindowAutosaveConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            configure(from: view)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            configure(from: nsView)
        }
    }

    private func configure(from view: NSView) {
        if let window = view.window {
            window.setFrameAutosaveName("OneRosterExplorerWindow")
        }

        if let splitView = view.enclosingSplitView() {
            splitView.autosaveName = NSSplitView.AutosaveName("OneRosterExplorerSplitView")
        }
    }
}

private extension NSView {
    func enclosingSplitView() -> NSSplitView? {
        var current: NSView? = self
        while let view = current {
            if let splitView = view as? NSSplitView {
                return splitView
            }
            current = view.superview
        }
        return nil
    }
}
