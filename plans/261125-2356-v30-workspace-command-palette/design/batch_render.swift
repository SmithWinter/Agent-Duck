import Cocoa
import WebKit

guard CommandLine.arguments.count >= 2 else {
    print("Usage: swift batch_render.swift <tasks.json>")
    exit(1)
}

struct RenderTask: Codable {
    let htmlPath: String
    let outPath: String
    let width: CGFloat
    let height: CGFloat
}

let jsonUrl = URL(fileURLWithPath: CommandLine.arguments[1])
guard let data = try? Data(contentsOf: jsonUrl),
      let tasks = try? JSONDecoder().decode([RenderTask].self, from: data) else {
    print("Failed to read or parse tasks.json")
    exit(1)
}

print("Loaded \(tasks.count) render tasks")

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

class BatchRunner: NSObject, WKNavigationDelegate {
    var tasks: [RenderTask]
    var currentIndex = 0
    var webView: WKWebView!
    
    init(tasks: [RenderTask]) {
        self.tasks = tasks
        super.init()
        let config = WKWebViewConfiguration()
        self.webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1040, height: 740), configuration: config)
        self.webView.navigationDelegate = self
    }
    
    func start() {
        processNext()
    }
    
    func processNext() {
        guard currentIndex < tasks.count else {
            print("ALL TASKS COMPLETED")
            exit(0)
        }
        let task = tasks[currentIndex]
        print("Rendering [\(currentIndex + 1)/\(tasks.count)]: \(task.outPath)")
        webView.frame = CGRect(x: 0, y: 0, width: task.width, height: task.height)
        let url = URL(fileURLWithPath: task.htmlPath)
        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }
    
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let task = tasks[currentIndex]
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            let snapConfig = WKSnapshotConfiguration()
            snapConfig.rect = CGRect(x: 0, y: 0, width: task.width, height: task.height)
            self.webView.takeSnapshot(with: snapConfig) { image, error in
                if let image = image,
                   let tiff = image.tiffRepresentation,
                   let rep = NSBitmapImageRep(data: tiff),
                   let png = rep.representation(using: .png, properties: [:]) {
                    do {
                        try png.write(to: URL(fileURLWithPath: task.outPath))
                        print("Saved: \(task.outPath)")
                    } catch {
                        print("Write failed: \(error)")
                    }
                } else {
                    print("Snapshot error: \(String(describing: error))")
                }
                self.currentIndex += 1
                self.processNext()
            }
        }
    }
    
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        print("Navigation failed: \(error)")
        self.currentIndex += 1
        self.processNext()
    }
}

let runner = BatchRunner(tasks: tasks)
runner.start()
app.run()
