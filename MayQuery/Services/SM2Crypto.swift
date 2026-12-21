import Foundation

enum SM2Error: LocalizedError {
    case emptyPassword
    case invalidPublicKey
    case encryptionFailed

    var errorDescription: String? {
        switch self {
        case .emptyPassword:
            return "密码为空"
        case .invalidPublicKey:
            return "SM2 公钥格式无效"
        case .encryptionFailed:
            return "SM2 加密失败"
        }
    }
}

/// SM2 加密（C1C3C2，输出与 sm-crypto 的 sm2.doEncrypt(password, publicKey, 1) 一致）。
/// 底层为纯 C 实现（Crypto/sm2.c + sm3.c），不依赖第三方库。
enum SM2Crypto {
    static let publicKeyHex = "04298364ec840088475eae92a591e01284d1abefcda348b47eb324bb521bb03b0b2a5bc393f6b71dabb8f15c99a0050818b56b23f31743b93df9cf8948f15ddb54"

    static func encrypt(_ plaintext: String) throws -> String {
        guard !plaintext.isEmpty else { throw SM2Error.emptyPassword }
        let message = Array(plaintext.utf8)
        guard let publicKey = hexBytes(publicKeyHex), publicKey.count == 65 else {
            throw SM2Error.invalidPublicKey
        }

        var output = [UInt8](repeating: 0, count: 96 + message.count)
        var outputLength = 0
        let status: Int32 = publicKey.withUnsafeBufferPointer { pubBuf in
            message.withUnsafeBufferPointer { msgBuf in
                output.withUnsafeMutableBufferPointer { outBuf in
                    may_sm2_encrypt(
                        pubBuf.baseAddress,
                        pubBuf.count,
                        msgBuf.baseAddress,
                        msgBuf.count,
                        outBuf.baseAddress,
                        outBuf.count,
                        &outputLength
                    )
                }
            }
        }
        guard status == 0, outputLength > 0, outputLength <= output.count else {
            throw SM2Error.encryptionFailed
        }
        return output.prefix(outputLength).map { String(format: "%02x", $0) }.joined()
    }

    static func hexBytes(_ hex: String) -> [UInt8]? {
        let chars = Array(hex)
        guard chars.count % 2 == 0 else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(chars.count / 2)
        var index = 0
        while index < chars.count {
            guard let hi = chars[index].hexDigitValue, let lo = chars[index + 1].hexDigitValue else {
                return nil
            }
            bytes.append(UInt8((hi << 4) | lo))
            index += 2
        }
        return bytes
    }
}
