import Foundation

// Disposable screen-review content. Persistence belongs to the next checkpoint.
struct PreviewNote: Identifiable {
    let id: UUID
    var title: String
    var body: String
    let createdAt: Date

    init(id: UUID = UUID(), title: String = "", body: String = "", createdAt: Date = .now) {
        self.id = id
        self.title = title
        self.body = body
        self.createdAt = createdAt
    }

    var displayTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled note" : title
    }

    static var examples: [PreviewNote] {
        [
            PreviewNote(title: "A thought worth keeping", body: "Make room for the small ideas. A sentence today can become something useful tomorrow.", createdAt: .now.addingTimeInterval(-600)),
            PreviewNote(title: "An idea for the weekend", body: "Take a walk somewhere new. Leave time to notice the details, then write down one thing that stood out.", createdAt: .now.addingTimeInterval(-3600)),
            PreviewNote(title: "Something to revisit", body: "What would make it easier to find a thought a month from now?\n\nStart with the words I would naturally remember.", createdAt: .now.addingTimeInterval(-86400))
        ]
    }
}
