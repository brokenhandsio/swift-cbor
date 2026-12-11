import Testing
import CBOR

/// `Int`, `String`, `Double`, `Float` and `Bool` reached through the generic
/// `encode(_:)` and `decode(_:)`, as array elements, dictionary values,
/// optionals and top-level values are, skip the nested encoder or decoder the
/// general route would create. These check that they behave exactly as that
/// route does: same bytes, same values, same nesting limit, same errors.
@Suite("Generic scalar fast path")
struct CodableScalarFastPathTests {
    @Test("encodes the same bytes as the value model")
    func encoding() throws {
        let encoder = CBOREncoder()
        #expect(try encoder.encode(-7) == CBOR.negativeInt(6).encode())
        #expect(try encoder.encode("hi") == CBOR.textString("hi").encode())
        #expect(try encoder.encode(1.5) == CBOR.double(1.5).encode())
        #expect(try encoder.encode(true) == CBOR.bool(true).encode())
        #expect(try encoder.encode([1, -2]) == CBOR.array([.unsignedInt(1), .negativeInt(1)]).encode())
        #expect(try encoder.encode(["a", "b"]) == CBOR.array([.textString("a"), .textString("b")]).encode())
        #expect(try encoder.encode([0.5]) == CBOR.array([.double(0.5)]).encode())
        #expect(try encoder.encode([false]) == CBOR.array([.bool(false)]).encode())
        #expect(try encoder.encode([Float(1.5)]) == CBOR.array([.float(1.5)]).encode())
        #expect(try encoder.encode(["k": 3]) == CBOR.map([.textString("k"): .unsignedInt(3)]).encode())
        #expect(try encoder.encode([1, nil] as [Int?]) == CBOR.array([.unsignedInt(1), .null]).encode())
    }

    @Test("decodes the same values")
    func decoding() throws {
        let decoder = CBORDecoder()
        let mixed = CBOR.array([.unsignedInt(1), .negativeInt(1), .half(bitPattern: 0x3c00)]).encode()
        #expect(try decoder.decode([Double].self, from: mixed) == [1, -2, 1])
        #expect(try decoder.decode([Int].self, from: CBOR.array([.unsignedInt(1), .negativeInt(1)]).encode()) == [1, -2])
        #expect(try decoder.decode([String: Bool].self, from: CBOR.map([.textString("t"): .bool(true)]).encode()) == ["t": true])
        #expect(try decoder.decode([String?].self, from: CBOR.array([.textString("x"), .null]).encode()) == ["x", nil])
        #expect(try decoder.decode(String.self, from: CBOR.textString("top").encode()) == "top")
        #expect(try decoder.decode([Float].self, from: CBOR.array([.double(0.5), .unsignedInt(2)]).encode()) == [0.5, 2])
    }

    @Test("type mismatches name the element's path")
    func mismatchPaths() {
        let decoder = CBORDecoder()
        let array = CBOR.array([.unsignedInt(1), .textString("a")]).encode()
        #expect(mismatchPath { _ = try decoder.decode([Int].self, from: array) } == ["Index 1"])
        #expect(mismatchPath { _ = try decoder.decode([Int?].self, from: array) } == ["Index 1"])
        #expect(mismatchPath { _ = try decoder.decode([Bool].self, from: array) } == ["Index 0"])
        #expect(mismatchPath { _ = try decoder.decode([Float].self, from: array) } == ["Index 1"])
        let map = CBOR.map([.textString("a"): .textString("x")]).encode()
        #expect(mismatchPath { _ = try decoder.decode([String: Double].self, from: map) } == ["a"])
        #expect(mismatchPath { _ = try decoder.decode(Int.self, from: CBOR.textString("x").encode()) } == [])
    }

    @Test("a Float out of range names the element's path")
    func floatOutOfRange() {
        let tooLarge = CBOR.array([.double(1), .double(1e300)]).encode()
        var path: [String]?
        do {
            _ = try CBORDecoder().decode([Float].self, from: tooLarge)
        } catch DecodingError.dataCorrupted(let context) {
            path = context.codingPath.map(\.stringValue)
        } catch {}
        #expect(path == ["Index 1"])
    }

    @Test("a scalar reached generically still counts against the nesting limit")
    func nestingLimit() throws {
        let ints = CBOR.array([.unsignedInt(1)]).encode()
        #expect(nestingPath { _ = try CBORDecoder(maximumCodableDepth: 0).decode(Int.self, from: [0x01]) } == [])
        #expect(nestingPath { _ = try CBORDecoder(maximumCodableDepth: 1).decode([Int].self, from: ints) } == ["Index 0"])
        #expect(try CBORDecoder(maximumCodableDepth: 2).decode([Int].self, from: ints) == [1])

        let map = CBOR.map([.textString("k"): .textString("v")]).encode()
        #expect(nestingPath { _ = try CBORDecoder(maximumCodableDepth: 1).decode([String: String].self, from: map) } == ["k"])
        #expect(try CBORDecoder(maximumCodableDepth: 2).decode([String: String].self, from: map) == ["k": "v"])

        // `Optional` decodes its wrapped value through its own single-value
        // container, one level further down.
        #expect(nestingPath { _ = try CBORDecoder(maximumCodableDepth: 2).decode([Int?].self, from: ints) } == ["Index 0"])
        #expect(try CBORDecoder(maximumCodableDepth: 3).decode([Int?].self, from: ints) == [1])
    }
}

/// The coding path of the `typeMismatch` that `body` throws, or `nil`.
private func mismatchPath(_ body: () throws -> Void) -> [String]? {
    do {
        try body()
    } catch DecodingError.typeMismatch(_, let context) {
        return context.codingPath.map(\.stringValue)
    } catch {}
    return nil
}

/// The coding path of the nesting-limit error that `body` throws, or `nil`.
private func nestingPath(_ body: () throws -> Void) -> [String]? {
    do {
        try body()
    } catch DecodingError.dataCorrupted(let context) where context.debugDescription.contains("nesting") {
        return context.codingPath.map(\.stringValue)
    } catch {}
    return nil
}
