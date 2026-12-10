import Testing
import CBOR
#if FoundationSupport
import Foundation
#endif

private struct Packet: Codable, Equatable {
    var payload: [UInt8]
    var chunks: [[UInt8]]
    var checksum: [UInt8]?
    var missing: [UInt8]?
}

@Suite("Codable [UInt8]")
struct CodableByteArrayTests {
    @Test("[UInt8] encodes as a byte string, with the usual length head")
    func topLevel() throws {
        let encoder = CBOREncoder()
        #expect(try encoder.encode([UInt8]([0x01, 0x02, 0xC8])) == bytes(fromHex: "430102c8"))
        #expect(try encoder.encode([UInt8]()) == [0x40])
        let long = [UInt8](repeating: 0xAB, count: 300)
        #expect(try encoder.encode(long) == [0x59, 0x01, 0x2C] + long)
    }

    @Test("[UInt8] is a byte string when keyed, in an array and optional")
    func nested() throws {
        let packet = Packet(payload: [0xDE, 0xAD], chunks: [[0x01], []], checksum: [0xFF], missing: nil)
        let encoded = try CBOREncoder().encode(packet)
        let value = try CBOR.decode(encoded)
        #expect(value["payload"] == .byteString([0xDE, 0xAD]))
        #expect(value["chunks"] == [.byteString([0x01]), .byteString([])])
        #expect(value["checksum"] == .byteString([0xFF]))
        #expect(value.mapValue?.count == 3)
        #expect(try CBORDecoder().decode(Packet.self, from: encoded) == packet)
    }

    @Test("[UInt8] decodes from definite and indefinite-length byte strings")
    func fromByteStrings() throws {
        let decoder = CBORDecoder()
        #expect(try decoder.decode([UInt8].self, from: bytes(fromHex: "4401020304")) == [1, 2, 3, 4])
        #expect(try decoder.decode([UInt8].self, from: bytes(fromHex: "5f42010243030405ff")) == [1, 2, 3, 4, 5])
        #expect(try decoder.decode([UInt8].self, from: [0x40]) == [])
    }

    @Test("[UInt8] still decodes from an array of integers, as plain Codable shapes it")
    func fromArrayOfIntegers() throws {
        let decoder = CBORDecoder()
        // [1, 2, 200]
        #expect(try decoder.decode([UInt8].self, from: bytes(fromHex: "83010218c8")) == [1, 2, 200])
        let older: CBOR = ["payload": [222, 173], "chunks": [[1], []]]
        let packet = Packet(payload: [0xDE, 0xAD], chunks: [[0x01], []], checksum: nil, missing: nil)
        #expect(try decoder.decode(Packet.self, from: older.encode()) == packet)
    }

    @Test("an array element outside 0...255 is rejected")
    func outOfRange() {
        // [256]
        #expect(throws: DecodingError.self) {
            try CBORDecoder().decode([UInt8].self, from: bytes(fromHex: "81190100"))
        }
    }

    @Test("any other item is a type mismatch for [UInt8]")
    func typeMismatch() {
        // "abc"
        do {
            _ = try CBORDecoder().decode([UInt8].self, from: bytes(fromHex: "63616263"))
            Issue.record("a text string decoded as [UInt8]")
        } catch DecodingError.typeMismatch(let type, let context) {
            #expect(ObjectIdentifier(type) == ObjectIdentifier([UInt8].self))
            #expect(context.debugDescription == "Expected to decode Array<UInt8> but found a text string instead.")
        } catch {
            Issue.record("unexpected error: \(error)")
        }
    }

    @Test("other collections of bytes are still arrays")
    func otherCollectionsUnchanged() throws {
        #expect(try CBOREncoder().encode(ContiguousArray<UInt8>([1, 2])) == bytes(fromHex: "820102"))
    }

    #if FoundationSupport
    @Test("[UInt8] and Data encode to the same bytes and read each other")
    func matchesData() throws {
        let raw: [UInt8] = [0x00, 0x01, 0xFE, 0xFF]
        let fromArray = try CBOREncoder().encode(raw)
        #expect(try CBOREncoder().encode(Data(raw)) == fromArray)
        #expect(try CBORDecoder().decode(Data.self, from: fromArray) == Data(raw))
        #expect(try CBORDecoder().decode([UInt8].self, from: CBOREncoder().encode(Data(raw))) == raw)
    }
    #endif
}
