import CommonCrypto
import Foundation

/// Opens AES-128 segments by hand, to show that anyone with the link can.
enum SimpleEncryption {
    struct DecryptionFailed: Error {}

    /// Without an IV in the playlist, HLS uses the segment's number: 16 bytes,
    /// biggest part first.
    static func initializationVector(forSegment number: UInt64) -> Data {
        Data(count: 8) + withUnsafeBytes(of: number.bigEndian) { Data($0) }
    }

    static func decrypt(_ segment: Data, key: Data, initializationVector: Data) throws -> Data {
        var output = Data(count: segment.count + kCCBlockSizeAES128)
        let capacity = output.count
        var length = 0
        let status = output.withUnsafeMutableBytes { output in
            segment.withUnsafeBytes { input in
                key.withUnsafeBytes { key in
                    initializationVector.withUnsafeBytes { iv in
                        CCCrypt(
                            CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                            key.baseAddress, key.count, iv.baseAddress,
                            input.baseAddress, input.count,
                            output.baseAddress, capacity, &length
                        )
                    }
                }
            }
        }
        guard status == kCCSuccess else { throw DecryptionFailed() }
        return output.prefix(length)
    }
}

extension Data {
    /// The first bytes as readable pairs, such as "47 40 11".
    func hex(first count: Int = 16) -> String {
        prefix(count).map { String(format: "%02x", $0) }.joined(separator: " ")
    }
}
