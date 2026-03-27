import Foundation

@MainActor
final class OutputStore: ObservableObject {
    @Published private(set) var text = ""

    private let maxCharacters = 120_000

    func append(_ line: String) {
        if !text.isEmpty {
            text.append("\n")
        }
        text.append(line)

        if text.count > maxCharacters {
            let overflow = text.count - maxCharacters
            let trimIndex = text.index(text.startIndex, offsetBy: min(overflow + 2_000, text.count))
            text = String(text[trimIndex...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    func clear() {
        text = ""
    }

    func set(_ newText: String) {
        text = newText
    }
}
