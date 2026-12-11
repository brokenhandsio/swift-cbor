import Testing
@testable import CBOR

/// Text keys are compared and hashed by their UTF-8 bytes, read through a
/// `Span` where the OS has one and through `String.UTF8View` before then. Only
/// one of the two runs on any given OS, so this checks, where both can run,
/// that the older way gives exactly the same answers.
@Suite("Back-deployed text identity")
struct BackDeployedTextIdentityTests {
    static let samples: [String] = {
        var samples = ["\u{00e9}", "e\u{0301}", "K", "\u{212a}"]
        for length in Array(0...20) + [254, 255, 256, 300] {
            for unit in ["a", "\u{00e9}", "\u{1f600}"] {
                var text = ""
                while text.utf8.count < length { text += unit }
                samples.append(text)
            }
            samples.append(String(repeating: "a", count: length) + "b")
        }
        return samples
    }()

    @Test("hashing feeds the hasher the same input both ways")
    func hashesAgree() {
        guard #available(macOS 26.0, iOS 26.0, watchOS 26.0, tvOS 26.0, visionOS 26.0, *) else { return }
        for text in Self.samples {
            var span = Hasher()
            TextIdentity.spanHash(text, into: &span)
            var iterator = Hasher()
            TextIdentity.iteratorHash(text, into: &iterator)
            #expect(span.finalize() == iterator.finalize(), "\(text.utf8.count) bytes")
        }
    }

    @Test("equality gives the same answer both ways")
    func equalityAgrees() {
        guard #available(macOS 26.0, iOS 26.0, watchOS 26.0, tvOS 26.0, visionOS 26.0, *) else { return }
        for a in Self.samples {
            for b in Self.samples {
                // Built separately, so neither way can lean on shared storage.
                let copy = String(decoding: Array(b.utf8), as: UTF8.self)
                let expected = Array(a.utf8) == Array(b.utf8)
                #expect(TextIdentity.spanEqual(a, copy) == expected)
                #expect(TextIdentity.iteratorEqual(a, copy) == expected)
            }
        }
    }
}
