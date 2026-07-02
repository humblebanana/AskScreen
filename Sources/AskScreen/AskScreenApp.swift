import SwiftUI

@main
struct AskScreenApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("AskScreen") {
                Button("Ask Current Window") {
                    appDelegate.askCurrentWindow()
                }
                .keyboardShortcut(.space, modifiers: [.command, .shift])

                Button("Ask About Screenshot") {
                    Task { await appDelegate.askScreenshot() }
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])

                Divider()

                Button("Show Home") {
                    appDelegate.showHomeWindow()
                }
            }
        }
    }
}
