import Foundation

/// 只做一件事：把包内自带的 MFi 身份（certificate.p7b、leaf.cer、
/// private.x963）读出来。以前还有一套「从 Documents 导入再存进
/// Keychain」的路径，自带身份后没人再走，已整套删除。
enum AccessoryIdentityStore {
    private static let maximumIdentityFileSize = 65_536

    /// Loads an MFi identity bundled inside the app (certificate.p7b, leaf.cer, private.x963).
    /// Used so a sideloaded build works without a per-device import step.
    static func loadFromBundle() throws -> AccessoryIdentity {
        guard let chainURL = Bundle.main.url(forResource: "certificate", withExtension: "p7b"),
              let leafURL = Bundle.main.url(forResource: "leaf", withExtension: "cer"),
              let keyURL = Bundle.main.url(forResource: "private", withExtension: "x963") else {
            throw StoreError.identityMissing
        }
        let chain = try readBounded(chainURL)
        let leaf = try readBounded(leafURL)
        var keyData = try readBounded(keyURL)
        defer { keyData.resetBytes(in: 0..<keyData.count) }
        return try AccessoryIdentity(certificateChain: chain, leafCertificate: leaf, privateKeyX963: keyData)
    }

    private static func readBounded(_ url: URL) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, let size = values.fileSize,
              size > 0, size <= maximumIdentityFileSize else {
            throw StoreError.invalidStagingFile(url.lastPathComponent)
        }
        let data = try Data(contentsOf: url, options: [.uncached])
        guard !data.isEmpty, data.count <= maximumIdentityFileSize else {
            throw StoreError.invalidStagingFile(url.lastPathComponent)
        }
        return data
    }

    private enum StoreError: LocalizedError {
        case identityMissing
        case invalidStagingFile(String)

        var errorDescription: String? {
            switch self {
            case .identityMissing: return CWL("包内未找到 MFi 身份文件")
            case .invalidStagingFile(let name): return CWL("身份文件缺失或无效：{1}", [String(describing: name)])
            }
        }
    }
}
