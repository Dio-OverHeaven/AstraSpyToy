import Foundation

enum ToyError: LocalizedError, Sendable {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

enum CalcOperation: String, CaseIterable, Hashable, Sendable {
    case add = "+"
    case subtract = "−"
    case multiply = "×"
    case divide = "÷"

    func apply(_ left: Double, _ right: Double) -> Double? {
        let value: Double
        switch self {
        case .add: value = left + right
        case .subtract: value = left - right
        case .multiply: value = left * right
        case .divide:
            guard right != 0 else { return nil }
            value = left / right
        }
        return value.isFinite ? value : nil
    }
}

// A pocket calculator evaluates chained operations left to right.
struct CalculatorState: Equatable, Sendable {
    private(set) var entry = "0"
    private(set) var accumulator: Double?
    private(set) var operation: CalcOperation?
    private(set) var fresh = true
    private(set) var error = false
    private(set) var completed = false
    private var replaceEntry = false

    var display: String { error ? "Ошибка" : entry.replacingOccurrences(of: ".", with: ",") }
    var number: Double? { error ? nil : Double(entry) }
    var expression: String {
        guard let accumulator, let operation else { return "" }
        return Self.format(accumulator).replacingOccurrences(of: ".", with: ",") + " " + operation.rawValue
    }

    mutating func clear() { self = Self() }

    mutating func digit(_ value: Int) {
        guard (0...9).contains(value) else { return }
        if error { clear() }
        if fresh || replaceEntry || entry == "0" || entry == "-0" {
            entry = entry == "-0" && !fresh && !replaceEntry ? "-" + String(value) : String(value)
            fresh = false
            replaceEntry = false
            completed = false
        } else if entry.filter({ $0.isNumber }).count < 12 {
            entry += String(value)
        }
    }

    mutating func decimal() {
        if error { clear() }
        if fresh || replaceEntry {
            entry = "0."
            fresh = false
            replaceEntry = false
            completed = false
        } else if !entry.contains(".") && !entry.contains("e") {
            entry += "."
        }
    }

    mutating func backspace() {
        guard !fresh, !error, !replaceEntry else { return }
        entry.removeLast()
        if entry.isEmpty || entry == "-" { entry = "0" }
    }

    mutating func changeSign() {
        guard !error else { return }
        if fresh && !completed {
            entry = "-0"
            fresh = false
            replaceEntry = false
        } else {
            if entry.hasPrefix("-") { entry.removeFirst() }
            else { entry = "-" + entry }
            if completed { completed = false }
        }
    }

    mutating func percent() {
        guard let number, !fresh || operation == nil else { return }
        let base: Double
        if let accumulator, let operation, operation == .add || operation == .subtract {
            base = accumulator * (number / 100)
        } else { base = number / 100 }
        guard base.isFinite else { fail(); return }
        entry = Self.format(base)
        fresh = false
        replaceEntry = true
        completed = false
    }

    mutating func select(_ next: CalcOperation) {
        guard let number else { return }
        if !fresh, let accumulator, let operation {
            guard let result = operation.apply(accumulator, number) else { fail(); return }
            self.accumulator = result
            entry = Self.format(result)
        } else if accumulator == nil {
            accumulator = number
        }
        operation = next
        fresh = true
        replaceEntry = false
        completed = false
    }

    mutating func equals() {
        guard let accumulator, let operation, let number else { return }
        guard let result = operation.apply(accumulator, number) else { fail(); return }
        entry = Self.format(result)
        self.accumulator = nil
        self.operation = nil
        fresh = true
        replaceEntry = false
        completed = true
    }

    private mutating func fail() {
        clear()
        error = true
    }

    private static func format(_ value: Double) -> String {
        if value == 0 { return "0" }
        return String(format: "%.12g", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}

struct InkPoint: Equatable, Sendable {
    let x: Double
    let y: Double
    let startsStroke: Bool

    init(visionX: Double, visionY: Double, mirror: Bool, startsStroke: Bool) {
        x = mirror ? 1 - visionX : visionX
        y = 1 - visionY
        self.startsStroke = startsStroke
    }
}

struct RollFeatures: Codable, Equatable, Sendable {
    let impacts: Int
    let rollMs: Int
    let decayDB: Double

    enum CodingKeys: String, CodingKey {
        case impacts, rollMs = "roll_ms", decayDB = "decay_db"
    }

    // One linear peak per 10 ms. First 250 ms calibrate the noise floor.
    static func analyze(_ bins: [Float]) throws -> Self {
        guard bins.count >= 35, bins.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw ToyError.message("Слишком короткий звук. Подождите сигнал «Бросайте».")
        }
        let floor = bins.prefix(25).sorted()[12]
        let gate = max(Float(0.012), floor * 3.5)
        let signal = bins.indices.dropFirst(25).filter { bins[$0] >= gate }
        guard let first = signal.first, let last = signal.last else {
            throw ToyError.message("Удар не обнаружен. Уберите фоновый шум и повторите бросок.")
        }
        var count = 0
        var previous = -10
        var loudest = first
        for i in signal {
            if bins[i] > bins[loudest] { loudest = i }
            let right: Float = i + 1 < bins.count ? bins[i + 1] : 0
            if i - previous >= 5, bins[i] >= bins[i - 1], bins[i] > right {
                count += 1
                previous = i
            }
        }
        let end = min(loudest + 20, bins.count - 1)
        let tail = bins[max(loudest, end - 2)...end].max() ?? 0
        let ratio = Double(bins[loudest]) / Double(max(0.00001, tail))
        return Self(impacts: count, rollMs: (last - first + 1) * 10,
                    decayDB: (max(0, 20 * log10(ratio)) * 10).rounded() / 10)
    }
}

struct RollRecord: Codable, Sendable {
    let features: RollFeatures
    let face: Int
}

struct RollInput: Encodable, Sendable {
    let current: RollFeatures
    let history: [RollRecord]
}

struct Guess: Sendable {
    let probabilities: [Double]
    let face: Int

    init(weights: [Double]) throws {
        let total = weights.reduce(0, +)
        guard weights.count == 6, weights.allSatisfy({ $0.isFinite && $0 >= 0 }),
              total.isFinite, total > 0, let best = weights.max(),
              let winner = weights.indices.filter({ weights[$0] == best }).randomElement()
        else { throw ToyError.message("Ожидалось шесть неотрицательных весов с ненулевой суммой.") }
        probabilities = weights.map { $0 / total }
        face = winner + 1
    }
}

struct Score: Sendable {
    private(set) var rounds = 0
    private(set) var hits = 0
    private(set) var history: [RollRecord] = []

    mutating func record(_ features: RollFeatures, guess: Guess, actual: Int) {
        guard (1...6).contains(actual) else { return }
        rounds += 1
        if guess.face == actual { hits += 1 }
        history.append(RollRecord(features: features, face: actual))
        if history.count > 20 { history.removeFirst() }
    }
}
