import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Pure on-demand utility: closing the main window exits cleanly with zero background footprint.
        true
    }
}

@main
struct macOSUpdateBlockerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var viewModel = AppViewModel()

    var body: some Scene {
        WindowGroup {
            MainSplitView(viewModel: viewModel)
                .frame(minWidth: 820, minHeight: 620)
                .task {
                    await viewModel.refreshAll(showToast: false)
                }
        }
        .defaultSize(width: 940, height: 700)
        .windowStyle(.automatic)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .toolbar) {
                Button(String(localized: "action.refresh")) {
                    viewModel.requestRefresh()
                }
                .keyboardShortcut("r", modifiers: [.command])
                .disabled(viewModel.isBusy)
            }
        }
    }
}
