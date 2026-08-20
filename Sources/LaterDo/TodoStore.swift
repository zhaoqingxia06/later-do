import Foundation

struct TodoItem: Codable, Equatable, Identifiable {
    let id: UUID
    let text: String
    let createdAt: Date

    init(id: UUID = UUID(), text: String, createdAt: Date = .now) {
        self.id = id
        self.text = text
        self.createdAt = createdAt
    }

    static func normalizedText(_ rawText: String) -> String {
        rawText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var displayText: String {
        guard text.count > 24 else { return text }
        return String(text.prefix(24)) + "…"
    }
}

@MainActor
final class TodoStore: ObservableObject {
    @Published private(set) var items: [TodoItem] = []

    private let storageKey = "LaterDo.items.v1"
    private let fileManager = FileManager.default

    private var storageURL: URL? {
        guard let applicationSupport = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            return nil
        }

        let directory = applicationSupport.appendingPathComponent("LaterDo", isDirectory: true)
        try? fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        return directory.appendingPathComponent("todos.json")
    }

    init() {
        if
            let url = storageURL,
            let data = try? Data(contentsOf: url),
            let storedItems = try? JSONDecoder().decode([TodoItem].self, from: data)
        {
            items = storedItems.sorted { $0.createdAt < $1.createdAt }
            return
        }

        guard
            let data = UserDefaults.standard.data(forKey: storageKey),
            let storedItems = try? JSONDecoder().decode([TodoItem].self, from: data)
        else {
            return
        }
        items = storedItems.sorted { $0.createdAt < $1.createdAt }
        persist()
    }

    func add(_ text: String) {
        let normalized = TodoItem.normalizedText(text)
        guard !normalized.isEmpty else { return }
        items.append(TodoItem(text: normalized))
        persist()
    }

    func remove(id: UUID) {
        items.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
        if let url = storageURL {
            try? data.write(to: url, options: .atomic)
        }
    }
}
