import SwiftUI
import AppKit

@main
struct SpaceLensApp: App {
    @StateObject private var app = AppState()

    init() { signal(SIGPIPE, SIG_IGN) }

    var body: some Scene {
        WindowGroup("Space Lens") {
            ContentView()
                .environmentObject(app)
                .environmentObject(app.ai)
                .frame(minWidth: 1100, minHeight: 700)
                .onAppear {
                    NSApp.activate(ignoringOtherApps: true)
                    app.ai.detect()
                    let args = CommandLine.arguments
                    if let i = args.firstIndex(of: "--peek-test"), i + 1 < args.count {   // отладка: что прочитает «Что в этой папке?»
                        let n = FileNode(url: URL(fileURLWithPath: args[i + 1]), isDir: true)
                        let (t, files) = FolderPeek.read(n)
                        print("FILES:", files, "CHARS:", t.count); print(t.prefix(1500)); fflush(stdout)
                        NSApp.terminate(nil); return
                    }
                    if args.contains("--render-demo") {
                        Task { @MainActor in await DemoRenderer.run(args: args, app: app) }
                        return
                    }
                    if let i = args.firstIndex(of: "--scan"), i + 1 < args.count, app.root == nil, !app.scanning {
                        app.scan(URL(fileURLWithPath: args[i + 1]), force: args.contains("--force"))
                        // отладка/скриншоты: после скана сымитировать «перетащили папку» (--drop) или нажать «Топ-50» (--top)
                        if args.contains("--top") || args.contains("--drop") {
                            Task { @MainActor in
                                while app.busy || app.root == nil { try? await Task.sleep(nanoseconds: 300_000_000) }
                                if let j = args.firstIndex(of: "--drop"), j + 1 < args.count { app.open(dropped: URL(fileURLWithPath: args[j + 1])) }
                                if args.contains("--top") { app.toggleTop() }
                            }
                        }
                    } else {
                        app.restoreLast()   // открываем последнее место из сохранённого индекса — без повторного скана
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 820)
    }
}
