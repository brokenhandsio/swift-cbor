import Benchmark
import CBOR

// MARK: - Fixtures
//
// Decode inputs are constructed as raw byte arrays (valid canonical CBOR) so they
// never depend on this library's own encoder.

/// A COSE EC2 P-256 public key (RFC 9052 §7), in CTAP2 canonical order:
/// {1: 2, 3: -7, -1: 1, -2: h'a1…'(32), -3: h'b2…'(32)}.
let coseKeyBytes: [UInt8] = {
    var bytes: [UInt8] = [
        0xa5,             // map(5)
        0x01, 0x02,       // 1: 2
        0x03, 0x26,       // 3: -7
        0x20, 0x01,       // -1: 1
        0x21, 0x58, 0x20, // -2: bytes(32)
    ]
    bytes += Array(repeating: 0xa1, count: 32)
    bytes += [0x22, 0x58, 0x20] // -3: bytes(32)
    bytes += Array(repeating: 0xb2, count: 32)
    return bytes
}()

/// The same COSE key as an in-memory value, for the encode benchmarks.
let coseKeyValue: CBOR = [
    .unsignedInt(1): .unsignedInt(2),
    .unsignedInt(3): .negativeInt(6),
    .negativeInt(0): .unsignedInt(1),
    .negativeInt(1): .byteString(Array(repeating: 0xa1, count: 32)),
    .negativeInt(2): .byteString(Array(repeating: 0xb2, count: 32)),
]

/// A 1000-element array of small unsigned integers (each a single CBOR byte).
let intArrayBytes: [UInt8] = [0x99, 0x03, 0xe8] + (0..<1000).map { UInt8($0 % 24) }
let intArrayValue: CBOR = .array((0..<1000).map { .unsignedInt(UInt64($0 % 24)) })

/// A 128-entry integer-keyed map, for the encode benchmark.
let mapValue: CBOR = {
    var map: [CBOR: CBOR] = .init(minimumCapacity: 128)
    for index in 0..<128 {
        map[.unsignedInt(UInt64(index))] = .unsignedInt(UInt64(index &* 3))
    }
    return .map(map)
}()

struct Person: Codable {
    var name: String
    var age: Int
    var scores: [Double]
    var active: Bool
}

let person = Person(name: "Ada Lovelace", age: 36, scores: [1.5, 2.25, -3.0, 99.0], active: true)

/// Encoding of `Point(x: 1, y: 2)`: a2 6178 01 6179 02.
let pointBytes: [UInt8] = [0xa2, 0x61, 0x78, 0x01, 0x61, 0x79, 0x02]
struct Point: Codable { var x: Int; var y: Int }

/// A stored WebAuthn-style credential. Its two `[UInt8]` fields are coded as
/// byte strings rather than arrays of integers.
struct Credential: Codable {
    var id: [UInt8]
    var publicKey: [UInt8]
    var signCount: UInt32
}

let credential = Credential(
    id: Array(repeating: 0xc3, count: 32),
    publicKey: coseKeyBytes,
    signCount: 1_000_000
)

/// Encoding of `credential`, keys in canonical order:
/// {"id": h'c3…'(32), "publicKey": h'a5…'(77), "signCount": 1000000}.
let credentialBytes: [UInt8] = {
    var bytes: [UInt8] = [0xa3]                                 // map(3)
    bytes += [0x62] + Array("id".utf8)                          // "id"
    bytes += [0x58, 0x20] + Array(repeating: 0xc3, count: 32)   // bytes(32)
    bytes += [0x69] + Array("publicKey".utf8)                   // "publicKey"
    bytes += [0x58, UInt8(coseKeyBytes.count)] + coseKeyBytes   // bytes(77)
    bytes += [0x69] + Array("signCount".utf8)                   // "signCount"
    bytes += [0x1a, 0x00, 0x0f, 0x42, 0x40]                     // 1000000
    return bytes
}()

// MARK: - Benchmarks

let benchmarks: @Sendable () -> Void = {
    // Instruction count and allocation count are deterministic across runs, so they
    // make reliable regression gates — unlike wall-clock time, which is noisy.
    // Peak resident memory tracks the high-water mark of the working set.
    Benchmark.defaultConfiguration.metrics = [
        .instructions, .mallocCountTotal, .peakMemoryResident,
    ]
    Benchmark.defaultConfiguration.maxIterations = 100_000

    // Allocation counts are deterministic for a given build, but the *p90* of
    // them is not: the counts are small integers, so the 90th percentile lands
    // on one side or the other of a discrete step depending on how the samples
    // fall. Two CI runs of identical code were observed to differ by exactly 2
    // on every benchmark. With no tolerance, that jitter fails the build in
    // both directions — including when the numbers improve.
    //
    // 4 absorbs the observed movement while staying far below a real
    // regression, which for these benchmarks means an allocation per element
    // rather than a couple per run.
    Benchmark.defaultConfiguration.thresholds = [
        .mallocCountTotal: .init(absolute: [.p90: 4]),
    ]

    Benchmark("Decode/COSE key") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try CBOR.decode(coseKeyBytes))
        }
    }

    Benchmark("Decode/1000-int array") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try CBOR.decode(intArrayBytes))
        }
    }

    Benchmark("Encode/COSE key") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(coseKeyValue.encode())
        }
    }

    Benchmark("Encode/1000-int array") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(intArrayValue.encode())
        }
    }

    Benchmark("Encode/128-entry map") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(mapValue.encode())
        }
    }

    Benchmark("RoundTrip/COSE key decode+encode") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try CBOR.decode(coseKeyBytes).encode())
        }
    }

    Benchmark("Codable/encode Person") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try CBOREncoder().encode(person))
        }
    }

    Benchmark("Codable/decode Point") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try CBORDecoder().decode(Point.self, from: pointBytes))
        }
    }

    Benchmark("Codable/encode Credential") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try CBOREncoder().encode(credential))
        }
    }

    Benchmark("Codable/decode Credential") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try CBORDecoder().decode(Credential.self, from: credentialBytes))
        }
    }
}
