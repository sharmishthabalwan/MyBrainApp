import SwiftUI
import UIKit

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        let view = ShareCaptureView(providers: providers, finish: { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }, cancel: { [weak self] in
            self?.extensionContext?.cancelRequest(withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
        })
        let host = UIHostingController(rootView: view)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: self.view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: self.view.trailingAnchor)
        ])
        host.didMove(toParent: self)
    }
}

private struct ShareCaptureView: View {
    let providers: [NSItemProvider]
    let finish: () -> Void
    let cancel: () -> Void
    @State private var input: SharedInput?
    @State private var title = ""
    @State private var errorMessage: String?
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var hasSaved = false
    @State private var transactionID = UUID()
    @State private var capturedAt = Date()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if isLoading { ProgressView("Reading shared content…") }
                    if let errorMessage {
                        Text(errorMessage).foregroundStyle(.red).accessibilityIdentifier("shareError")
                    }
                    if let input {
                        TextField("Title (optional)", text: $title)
                            .font(.title2.bold())
                            .disabled(isSaving || hasSaved)
                            .accessibilityIdentifier("shareTitle")
                        Text("Review your capture").font(.headline)
                        if !input.text.isEmpty { Text(input.text).textSelection(.enabled) }
                        ForEach(Array(input.urls.enumerated()), id: \.offset) { _, url in
                            Text(url).textSelection(.enabled)
                        }
                        Text("Saved captures will appear when you next open MyBrain.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if hasSaved {
                        Label("Saved to MyBrain", systemImage: "checkmark.circle.fill")
                            .accessibilityIdentifier("shareSaved")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .navigationTitle("Save to MyBrain")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: cancel).disabled(isSaving || hasSaved)
                        .accessibilityIdentifier("shareCancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Save", action: save)
                        .disabled(input == nil || isLoading || isSaving || hasSaved)
                        .accessibilityIdentifier("shareSave")
                }
            }
            .interactiveDismissDisabled(isSaving)
            .task {
                do { input = try await SharePayloadLoader.load(providers) }
                catch { errorMessage = (error as? CaptureError ?? .unsupported).localizedDescription }
                isLoading = false
            }
        }
    }

    private func save() {
        guard let input, !isSaving, !hasSaved else { return }
        isSaving = true
        errorMessage = nil
        Task { @MainActor in
            defer { isSaving = false }
            do {
                let envelope = try CaptureEnvelope(payload: CapturePayload(id: transactionID, capturedAt: capturedAt,
                    sourceText: input.text, sourceURLs: input.urls, title: title))
                let directory = try SharedCaptureLocation.directory(testSession: SharedCaptureLocation.extensionTestSession())
                let inbox = CaptureInbox(directory: directory)
                try await inbox.enqueue(envelope)
                hasSaved = true
                finish()
            } catch {
                errorMessage = (error as? CaptureError ?? .writeFailed).localizedDescription
            }
        }
    }
}
