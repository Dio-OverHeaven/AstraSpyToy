import Foundation

@main
struct CoreTests {
    static func main() async throws {
        try testCalculator()
        try testSound()
        try await testClient()
        print("AstraSpyToy • core tests passed")
    }

    static func testCalculator() throws {
        var calc = CalculatorState()
        calc.digit(0)
        calc.digit(4)
        calc.digit(8)
        calc.select(.add)
        calc.digit(1)
        calc.digit(5)
        calc.equals()
        precondition(calc.number == 63 && calc.completed)

        calc.digit(1)
        calc.digit(2)
        calc.decimal()
        calc.digit(5)
        calc.select(.multiply)
        calc.digit(2)
        calc.equals()
        precondition(calc.number == 25)

        calc.select(.divide)
        calc.digit(0)
        calc.equals()
        precondition(calc.error)
        calc.digit(9)
        calc.digit(9)
        calc.backspace()
        precondition(calc.number == 9 && !calc.error)

        calc.clear()
        calc.changeSign()
        calc.digit(8)
        calc.select(.subtract)
        calc.digit(2)
        calc.equals()
        precondition(calc.number == -10)

        calc.clear()
        calc.digit(2)
        calc.digit(0)
        calc.digit(0)
        calc.select(.add)
        calc.digit(1)
        calc.digit(0)
        calc.percent()
        calc.equals()
        precondition(calc.number == 220)

        calc.clear()
        calc.digit(2)
        calc.select(.add)
        calc.digit(3)
        calc.select(.multiply)
        calc.digit(4)
        calc.equals()
        precondition(calc.number == 20)
        calc.clear()
        precondition(calc.number == 0 && calc.operation == nil)
        let normal = InkPoint(visionX: 0.25, visionY: 0.75, mirror: false, startsStroke: true)
        let mirrored = InkPoint(visionX: 0.25, visionY: 0.75, mirror: true, startsStroke: true)
        precondition(normal.x == 0.25 && mirrored.x == 0.75 && mirrored.y == 0.25)
    }

    static func testSound() throws {
        var bins = Array(repeating: Float(0.001), count: 110)
        precondition((try? RollFeatures.analyze(bins)) == nil)
        bins[35] = 0.8
        bins[37] = 0.4
        bins[45] = 0.25
        bins[55] = 0.08
        let roll = try RollFeatures.analyze(bins)
        precondition(roll.impacts == 3 && roll.rollMs == 210 && roll.decayDB == 20.0)
        let guess = try Guess(weights: [1, 1, 1, 1, 4, 2])
        precondition(guess.face == 5 && abs(guess.probabilities[4] - 0.4) < 0.00001)
        precondition((try? Guess(weights: [1, 2])) == nil)
        precondition((try? Guess(weights: [0, 0, 0, 0, 0, 0])) == nil)
        precondition((try? Guess(weights: [1, 2, -1, 0, 0, 0])) == nil)
        var score = Score()
        score.record(roll, guess: guess, actual: 7)
        for i in 1...25 { score.record(roll, guess: guess, actual: i % 2 == 0 ? 5 : 6) }
        precondition(score.history.count == 20 && score.hits == 12 && score.rounds == 25)
    }

    static func testClient() async throws {
        let endpoint = try Endpoint(address: "https://example.org/v1", model: "test")
        precondition(endpoint.url.absoluteString == "https://example.org/v1/chat/completions")
        precondition((try? Endpoint(address: "http://example.org", model: "test")) == nil)
        precondition((try? Endpoint(address: "https://example.org?x=y", model: "test")) == nil)
        let offline = AstraAPIClient(endpoint: endpoint, key: " ")
        precondition(offline.offline)
        let image = Data([0xff, 0xd8, 0xff, 0xd9])
        let preview = try await offline.readWriting(jpeg: image)
        precondition(preview.confidence == 0)
        let input = RollInput(current: RollFeatures(impacts: 1, rollMs: 200, decayDB: 10), history: [])
        let guess = try await offline.predict(input)
        precondition(guess.probabilities.allSatisfy { $0 == 1.0 / 6.0 })
        let client = AstraAPIClient(endpoint: endpoint, key: "test-fixture")
        for jpeg: Data? in [nil, image] {
            let request = try client.request(system: "system", text: "hello", jpeg: jpeg)
            precondition(request.httpMethod == "POST" && request.timeoutInterval == 20)
            precondition(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-fixture")
            guard let body = request.httpBody,
                  let object = try JSONSerialization.jsonObject(with: body) as? [String: Any],
                  let messages = object["messages"] as? [[String: Any]], messages.count == 2
            else { preconditionFailure("Missing payload") }
            if jpeg == nil { precondition(messages[1]["content"] as? String == "hello") }
            else {
                let items = messages[1]["content"] as? [[String: Any]]
                let source = items?.last?["image_url"] as? [String: String]
                precondition(source?["url"] == "data:image/jpeg;base64," + image.base64EncodedString())
            }
        }
        let reply = WritingReply(text: "А", confidence: 0.7)
        let content = String(decoding: try JSONEncoder().encode(reply), as: UTF8.self)
        let envelope = try JSONSerialization.data(withJSONObject: ["choices": [["message": ["content": content]]]])
        let decoded = try AstraAPIClient.decode(WritingReply.self, from: envelope)
        precondition(decoded.text == reply.text && decoded.confidence == reply.confidence)
        precondition((try? AstraAPIClient.decode(WritingReply.self, from: Data())) == nil)
    }
}
