import AppKit
import SwiftUI
import ServiceManagement

@main
struct PaperclipMenuBarApp: App {
    @StateObject private var controller = PaperclipController()

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            StatusMenu(controller: controller)
        } label: {
            Image(systemName: controller.symbolName)
                .symbolRenderingMode(.hierarchical)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(controller: controller)
        }
    }
}

private struct StatusMenu: View {
    @ObservedObject var controller: PaperclipController

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(controller.status.color)
                    .frame(width: 11, height: 11)
                    .padding(.top, 4)

                VStack(alignment: .leading, spacing: 3) {
                    Text("PaperclipAI")
                        .font(.headline)
                    Text(controller.status.title)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: controller.refresh) {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Refresh status")
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Local address")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(controller.baseURL.absoluteString) {
                    controller.openPaperclip()
                }
                .buttonStyle(.link)
                .lineLimit(1)

                if let version = controller.version {
                    Text("Version \(version)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(controller.status.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("GitHub updates").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Check now", action: controller.checkForUpdates)
                        .disabled(controller.checkingUpdate)
                }
                Text(controller.updateMessage).font(.caption).fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            HStack(spacing: 8) {
                Button("Start", action: controller.start)
                    .disabled(controller.status == .healthy || controller.isWorking)
                Button("Stop", action: controller.stop)
                    .disabled(controller.status == .offline || controller.isWorking)
                Button("Restart", action: controller.restart)
                    .disabled(controller.isWorking)
            }
            .buttonStyle(.borderedProminent)

            if let message = controller.actionMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Divider()

            HStack {
                Button("Settings…") { SettingsWindow.shared.show(controller: controller) }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(width: 315)
        .task { controller.refresh() }
    }
}

@MainActor
private final class SettingsWindow {
    static let shared = SettingsWindow()
    private var window: NSWindow?

    func show(controller: PaperclipController) {
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 320), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            window.title = "Paperclip Settings"
            window.contentView = NSHostingView(rootView: SettingsView(controller: controller))
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

private struct SettingsView: View {
    @ObservedObject var controller: PaperclipController
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            TextField("Paperclip repository", text: $controller.repositoryPath)
            Button("Choose repository folder…") {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.allowsMultipleSelection = false
                if panel.runModal() == .OK, let url = panel.url {
                    controller.repositoryPath = url.path
                }
            }
            TextField("Local URL", text: $controller.baseURLString)
            Toggle("Launch at login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { enabled in
                    do {
                        if enabled { try SMAppService.mainApp.register() }
                        else { try SMAppService.mainApp.unregister() }
                        loginError = nil
                    } catch {
                        loginError = error.localizedDescription
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
            if let loginError { Text(loginError).foregroundStyle(.red) }
            Text("Launch at login requires the packaged app. It opens the utility; it does not automatically start Paperclip.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("The utility runs `pnpm dev:once` and `pnpm dev:stop` in this repository. Green means /api/health replied OK; amber means a Paperclip process is starting or not yet healthy; red means it is offline.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 520)
        .onChange(of: controller.repositoryPath) { _ in controller.saveSettings() }
        .onChange(of: controller.baseURLString) { _ in controller.saveSettings() }
    }
}
