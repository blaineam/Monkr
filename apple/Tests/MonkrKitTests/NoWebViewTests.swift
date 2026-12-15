import Testing
import Foundation

/// The native app must never embed the web app. Scans every Swift source in the repo's `apple/` tree.
@Suite("Native UI only")
struct NoWebViewTests {
    @Test func noWebKitInTheNativeSources() throws {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()      // Tests/MonkrKitTests
        dir = dir.deletingLastPathComponent().deletingLastPathComponent()            // apple/
        let it = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)!
        var scanned = 0
        for case let url as URL in it where url.pathExtension == "swift" && !url.path.contains("/.build/") && url.lastPathComponent != "NoWebViewTests.swift" {
            scanned += 1
            let text = try String(contentsOf: url, encoding: .utf8)
            #expect(!text.contains("import WebKit") && !text.contains("WKWebView") && !text.contains("SFSafariViewController"), "\(url.lastPathComponent)")
        }
        #expect(scanned > 3)
    }
}
