import Testing
import CBOR

private struct Measurement: Codable, Equatable {
    var celsius: Double
    var ratio: Float
    var samples: [Double]
}

private func decode<T: Decodable>(_ type: T.Type, _ value: CBOR) throws -> T {
    try CBORDecoder().decode(type, from: value.encode())
}

/// The description and coding path of the `dataCorrupted` error `body` throws,
/// or `nil` if it throws something else or nothing.
private func corruption(_ body: () throws -> Void) -> (description: String, path: [String])? {
    do {
        try body()
    } catch DecodingError.dataCorrupted(let context) {
        return (context.debugDescription, context.codingPath.map(\.stringValue))
    } catch {
        return nil
    }
    return nil
}

@Suite("Codable Double and Float")
struct CodableFloatingPointTests {
    // MARK: Integers

    @Test("Double decodes an integer it holds exactly, across the CBOR range", arguments: [
        (CBOR.unsignedInt(0), 0.0),
        (.unsignedInt(1 << 53), 0x1p53),
        (.unsignedInt(1 << 63), 0x1p63),
        (.negativeInt(0), -1),
        (.negativeInt((1 << 53) - 1), -0x1p53),
        (.negativeInt(.max), -0x1p64),
    ])
    func doubleFromInteger(_ value: CBOR, _ expected: Double) throws {
        #expect(try decode(Double.self, value) == expected)
    }

    @Test("Float decodes an integer it holds exactly, across the CBOR range", arguments: [
        (CBOR.unsignedInt(7), Float(7)),
        (.unsignedInt(1 << 24), 0x1p24),
        (.unsignedInt(1 << 63), 0x1p63),
        (.negativeInt(41), -42),
        (.negativeInt(.max), -0x1p64),
    ])
    func floatFromInteger(_ value: CBOR, _ expected: Float) throws {
        #expect(try decode(Float.self, value) == expected)
    }

    @Test("Double throws for an integer it would have to round", arguments: [
        CBOR.unsignedInt((1 << 53) + 1),
        .unsignedInt(.max),
        .negativeInt(1 << 53),
    ])
    func doubleRejectsInexactInteger(_ value: CBOR) {
        let error = corruption { _ = try decode(Double.self, value) }
        #expect(error?.description == "Parsed CBOR integer cannot be represented exactly as Double.")
    }

    @Test("Float throws for an integer it would have to round", arguments: [
        CBOR.unsignedInt((1 << 24) + 1),
        .unsignedInt(.max),
        .negativeInt(1 << 24),
    ])
    func floatRejectsInexactInteger(_ value: CBOR) {
        let error = corruption { _ = try decode(Float.self, value) }
        #expect(error?.description == "Parsed CBOR integer cannot be represented exactly as Float.")
    }

    @Test("integers decode as Double and Float in keyed and unkeyed containers")
    func integersInContainers() throws {
        let value: CBOR = ["celsius": 21, "ratio": -3, "samples": [1, 2.5, -7]]
        let expected = Measurement(celsius: 21, ratio: -3, samples: [1, 2.5, -7])
        #expect(try decode(Measurement.self, value) == expected)
    }

    @Test("an inexact integer reports where it was")
    func inexactIntegerPath() {
        let keyed: CBOR = ["celsius": 21, "ratio": .unsignedInt((1 << 24) + 1), "samples": []]
        #expect(corruption { _ = try decode(Measurement.self, keyed) }?.path == ["ratio"])

        let unkeyed: CBOR = ["celsius": 21, "ratio": 1, "samples": [1, .unsignedInt((1 << 53) + 1)]]
        #expect(corruption { _ = try decode(Measurement.self, unkeyed) }?.path == ["samples", "Index 1"])
    }

    @Test("the encoder still writes Double and Float as floats")
    func encoderUnchanged() throws {
        let encoder = CBOREncoder()
        #expect(try CBOR.decode(encoder.encode(21.0)) == .double(21))
        #expect(try CBOR.decode(encoder.encode(Float(21))) == .float(21))
    }

    @Test("Double and Float still reject values that are not numbers")
    func nonNumbersStillMismatch() {
        for value: CBOR in ["21", true, .null, [21]] {
            #expect {
                _ = try decode(Double.self, value)
            } throws: { error in
                guard case DecodingError.typeMismatch = error else { return false }
                return true
            }
            #expect {
                _ = try decode(Float.self, value)
            } throws: { error in
                guard case DecodingError.typeMismatch = error else { return false }
                return true
            }
        }
    }

    // MARK: Narrowing a double to Float

    @Test("Float throws for a double too large for it", arguments: [
        1e100,
        -1e100,
        Double(Float.greatestFiniteMagnitude) * 2,
    ])
    func floatRejectsOutOfRange(_ value: Double) {
        let error = corruption { _ = try decode(Float.self, .double(value)) }
        #expect(error?.description == "Parsed CBOR number does not fit in Float.")
    }

    @Test("Float rounds a double it can hold, and keeps infinities and NaN")
    func floatNarrowing() throws {
        #expect(try decode(Float.self, .double(0.1)) == Float(0.1))
        #expect(try decode(Float.self, .double(1e-300)) == 0)

        let largest = Double(Float.greatestFiniteMagnitude)
        #expect(try decode(Float.self, .double(largest)) == .greatestFiniteMagnitude)
        // Above the largest Float, but close enough to round down to it.
        let roundsDown = largest + Double(Float.greatestFiniteMagnitude.ulp) / 4
        #expect(try decode(Float.self, .double(roundsDown)) == .greatestFiniteMagnitude)

        #expect(try decode(Float.self, .double(.infinity)) == .infinity)
        #expect(try decode(Float.self, .double(-.infinity)) == -.infinity)
        #expect(try decode(Float.self, .double(.nan)).isNaN)
    }
}
