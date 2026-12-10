// Runs the notch's drop planner on labeled examples and scores it.
// Usage: from the repo root, `evals/drop-actions/run.sh`
import Foundation

struct Case: Decodable { let id, kind, expect, text: String; let expectDate: String?; let request: String? }

func detectDates(in text: String) -> [DetectedDate] {
    DropContentDates.detect(text)
}

@main struct Eval {
    static func main() async {
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let cases = try! JSONDecoder().decode([Case].self, from: Data(contentsOf: url))
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE yyyy-MM-dd HH:mm"
        print("Model available:", DropActionPlanner.isModelAvailable)
        var correct = 0
        var datesChecked = 0
        var datesRight = 0
        var totalTime = 0.0
        let exact = DateFormatter()
        exact.dateFormat = "yyyy-MM-dd HH:mm"
        let dayOnly = DateFormatter()
        dayOnly.dateFormat = "yyyy-MM-dd"
        for c in cases {
            let content = DroppedContent(text: c.text, kindLabel: c.kind, url: nil, dates: detectDates(in: c.text), addresses: [])
            let start = Date()
            let p = await DropActionPlanner.plan(for: content, request: c.request)
            let elapsed = Date().timeIntervalSince(start)
            totalTime += elapsed
            let got = p.suggestsAction ? p.kind.rawValue : "keep"
            let ok = got == c.expect
            if ok { correct += 1 }
            let when = (p.start ?? p.dueDate).map { formatter.string(from: $0) } ?? "-"
            // Right details: the date matches, to the minute when a time is expected
            var dateNote = ""
            if let expected = c.expectDate {
                datesChecked += 1
                let actual = p.start ?? p.dueDate
                let wanted = expected.count > 10 ? exact : dayOnly
                let match = actual.map { wanted.string(from: $0) == expected } ?? false
                if match { datesRight += 1 }
                dateNote = match ? " date ✓" : " date ✗ (wanted \(expected))"
            }
            print("\(ok ? "PASS" : "FAIL") \(c.id): \(got) (\(p.whatItIs ?? "?")) [\(p.source.rawValue), \(Int(p.confidence * 100))%, \(String(format: "%.1f", elapsed))s] \"\(p.title)\" when=\(when) loc=\(p.location ?? "-")\(dateNote) \(p.warnings.joined(separator: "; "))")
        }
        print("Right action: \(correct)/\(cases.count). Right date: \(datesRight)/\(datesChecked). Average time \(String(format: "%.2f", totalTime / Double(cases.count)))s")
    }
}
