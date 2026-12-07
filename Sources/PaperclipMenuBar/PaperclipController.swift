import AppKit
import Foundation
import SwiftUI

enum InstanceStatus: Equatable {
    case healthy
    case starting
    case offline

    var title: String {
        switch self {
        case .healthy: "Healthy"
        case .starting: "Starting or degraded"
        case .offline: "Offline"
        }
    }

    var detail: String {
        switch self {
        case .healthy: "Paperclip is ready."
        case .starting: "A local process exists, but health has not passed yet."
        case .offline: "No healthy Paperclip instance was found."
        }
    }

    var color: Color {
        switch self {
        case .healthy: .green
        case .starting: .orange
        case .offline: .red
        }
    }

    var symbolName: String {
        switch self {
        case .healthy: "circle.fill"
        case .starting: "circle.lefthalf.filled"
        case .offline: "circle"
        }
    }
}

@MainActor
final class PaperclipController: ObservableObject {
    @Published var status: InstanceStatus = .offline
    @Published var version: String?
    @Published var actionMessage: String?
    @Published var isWorking = false
    @Published var repositoryPath: String
    @Published var baseURLString: String

    private let defaults = UserDefaults.standard
    private let repositoryPathKey = "paperclipRepositoryPath"
    private let baseURLKey = "paperclipBaseURL"
    private var refreshTask: Task<Void, Never>?
    private var launchedProcess: Process?

    init() {
        repositoryPath = defaults.string(forKey: repositoryPathKey)
            ?? Self.defaultRepositoryPath()
        baseURLString = defaults.string(forKey: baseURLKey) ?? "http://localhost:3100"
    }

    deinit { refreshTask?.cancel() }

    var baseURL: URL {
        URL(string: baseURLString.trimmingCharacters(in: .whitespacesAndNewlines))
            ?? URL(string: "http://localhost:3100")!
    }

    var symbolName: String { status.symbolName }

    func saveSettings() {
        defaults.set(repositoryPath, forKey: repositoryPathKey)
        defaults.set(baseURLString, forKey: baseURLKey)
        refresh()
    }

    func openPaperclip() {
        NSWorkspace.shared.open(baseURL)
    }

    func refresh() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard let self else { return }
            let response = await Self.checkHealth(at: self.baseURL)
            guard !Task.isCancelled else { return }
            if response.status == "ok" {
                self.status = .healthy
                self.version = response.version
                self.actionMessage = nil
                return
            }

            self.version = nil
            self.status = await self.hasRegisteredService() ? .starting : .offline
        }
    }

    func start() {
        perform("Starting Paperclip…") { [weak self] in
            guard let self else { return }
            try self.launchPnpm("dev:once")
            self.actionMessage = "Paperclip start requested."
            await self.waitForHealth()
        }
    }

    func stop() {
        perform("Stopping Paperclip…") { [weak self] in
            guard let self else { return }
            let result = try await self.runPnpm("dev:stop")
            self.actionMessage = result.isEmpty ? "Paperclip stopped." : result
            self.version = nil
            self.status = .offline
        }
    }

    func restart() {
        perform("Restarting Paperclip…") { [weak self] in
            guard let self else { return }
            _ = try await self.runPnpm("dev:stop")
            try self.launchPnpm("dev:once")
            self.actionMessage = "Paperclip restart requested."
            await self.waitForHealth()
        }
    }

    private func perform(_ message: String, operation: @escaping @MainActor () async throws -> Void) {
        guard !isWorking else { return }
        isWorking = true
        actionMessage = message
        Task {
            defer { isWorking = false }
            do { try await operation() }
            catch { actionMessage = error.localizedDescription; refresh() }
        }
    }

    private func waitForHealth() async {
        status = .starting
        for _ in 0..<30 {
            if (await Self.checkHealth(at: baseURL)).status == "ok" { refresh(); return }
            try? await Task.sleep(for: .seconds(1))
        }
        actionMessage = "Paperclip did not become healthy within 30 seconds. Check the repository's dev logs."
        refresh()
    }

    private func hasRegisteredService() async -> Bool {
        guard let output = try? await runPnpm("dev:list") else { return false }
        return !output.contains("No Paperclip dev services registered")
    }

    private func runPnpm(_ command: String) async throws -> String {
        let task = try configuredPnpmTask(command)
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        try task.run()
        let data = await Task.detached {
            task.waitUntilExit()
            return pipe.fileHandleForReading.readDataToEndOfFile()
        }.value
        let output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard task.terminationStatus == 0 else { throw MenuBarError.commandFailed(output) }
        return output
    }

    private func launchPnpm(_ command: String) throws {
        let task = try configuredPnpmTask(command)
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        task.terminationHandler = { [weak self] process in
            Task { @MainActor in
                guard let self, process.terminationStatus != 0 else { return }
                self.actionMessage = "Paperclip start command exited with status \(process.terminationStatus)."
                self.refresh()
            }
        }
        try task.run()
        launchedProcess = task
    }

    private func configuredPnpmTask(_ command: String) throws -> Process {
        let repository = URL(fileURLWithPath: repositoryPath, isDirectory: true)
        guard FileManager.default.fileExists(atPath: repository.appendingPathComponent("package.json").path) else {
            throw MenuBarError.invalidRepository(repositoryPath)
        }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        task.arguments = ["pnpm", command]
        task.currentDirectoryURL = repository
        return task
    }

    private static func defaultRepositoryPath() -> String {
        let fileManager = FileManager.default
        let candidates = [
            URL(fileURLWithPath: fileManager.currentDirectoryPath, isDirectory: true),
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent(),
        ]
        for initialCandidate in candidates {
            var candidate = initialCandidate
            while candidate.path != "/" {
                let package = candidate.appendingPathComponent("package.json").path
                let workspace = candidate.appendingPathComponent("pnpm-workspace.yaml").path
                if fileManager.fileExists(atPath: package) && fileManager.fileExists(atPath: workspace) {
                    return candidate.path
                }
                candidate.deleteLastPathComponent()
            }
        }
        return fileManager.currentDirectoryPath
    }

    private static func checkHealth(at baseURL: URL) async -> HealthResponse {
        var request = URLRequest(url: baseURL.appending(path: "api/health"))
        request.timeoutInterval = 2
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return HealthResponse(status: nil, version: nil) }
            return (try? JSONDecoder().decode(HealthResponse.self, from: data)) ?? HealthResponse(status: nil, version: nil)
        } catch { return HealthResponse(status: nil, version: nil) }
    }
}

private struct HealthResponse: Decodable {
    let status: String?
    let version: String?
}

private enum MenuBarError: LocalizedError {
    case invalidRepository(String)
    case commandFailed(String)

    var errorDescription: String? {
        switch self {
        case let .invalidRepository(path): "No package.json was found in \(path). Choose your Paperclip repository in Settings."
        case let .commandFailed(output): output.isEmpty ? "Paperclip command failed." : output
        }
    }
}
