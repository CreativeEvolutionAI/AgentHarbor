import HarborCore
import SwiftUI

@main struct AgentHarborApp: App {
  @StateObject private var store = Store()
  @AppStorage("HarborLanguage") var lang = "auto"
  var body: some Scene {
    WindowGroup("AgentHarbor", id: "main") {
      ContentView().environmentObject(store).id(lang)
        .frame(minWidth: 920, minHeight: 610)
        .onAppear {
          NSApp.setActivationPolicy(.regular)
          NSApp.activate(ignoringOtherApps: true)
          #if DEBUG
            if store.sample && CommandLine.arguments.contains("--render-docs") {
              DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                guard
                  let view = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil })?
                    .contentView,
                  let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)
                else { return }
                view.cacheDisplay(in: view.bounds, to: image)
                let output = Bundle.main.bundleURL.deletingLastPathComponent()
                  .appendingPathComponent("sample.png")
                let canvas = NSImage(size: view.bounds.size)
                canvas.lockFocus()
                NSColor.windowBackgroundColor.setFill()
                view.bounds.fill()
                image.draw(
                  in: view.bounds, from: .zero, operation: .sourceOver, fraction: 1,
                  respectFlipped: false, hints: nil)
                canvas.unlockFocus()
                guard let raw = canvas.tiffRepresentation, let solid = NSBitmapImageRep(data: raw)
                else { return }
                try? solid.representation(using: .png, properties: [:])?.write(to: output)
              }
            }
          #endif
        }
    }.defaultSize(width: 1080, height: 710)
      .commands {
        CommandGroup(replacing: .newItem) {
          Button(tr("添加连接", "Add connection")) { store.editor = Profile() }.keyboardShortcut("n")
            .disabled(store.busy)
        }
      }
  }
}
