import SwiftUI
import UIKit

// Test-only host: no App Group or library access, and never embedded in the product.
@main
struct ShareTestHost: App {
    var body: some Scene { WindowGroup { ShareHostView() } }
}

private struct ShareHostView: View {
    @State private var showingShare = false
    private var arguments: [String] { ProcessInfo.processInfo.arguments }
    private func value(_ key: String) -> String? {
        guard let index = arguments.firstIndex(of: key), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }
    private var sourceText: String? {
        guard let encoded = value("--text-base64"), let data = Data(base64Encoded: encoded) else { return nil }
        return String(data: data, encoding: .utf8)
    }
    var body: some View {
        VStack(spacing: 20) {
            if let sourceText {
                Text(sourceText).accessibilityIdentifier("fixtureSourceText")
            }
            Button("Share test capture") { showingShare = true }
                .accessibilityIdentifier("shareFixtureButton")
        }
        .sheet(isPresented: $showingShare) {
            ShareController(text: sourceText, url: value("--url"))
        }
    }
}

private struct ShareController: UIViewControllerRepresentable {
    let text: String?
    let url: String?
    func makeUIViewController(context: Context) -> UIActivityViewController {
        var items: [Any] = []
        if let text { items.append(text) }
        if let url, let value = URL(string: url) { items.append(value) }
        return UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) { }
}
