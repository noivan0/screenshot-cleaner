import CryptoKit
import Foundation
import LocalAuthentication
import Photos
import Security
import UIKit

/// 암호화 보관함(금고). 사진 원본을 AES-GCM으로 암호화해 앱 안에 복사한다.
/// 전부 온디바이스 — 서버·계정 없음.
///
/// 유실 0 원칙:
/// - 복사 → 암호화 저장 → 다시 읽어 복호화·해시 검증 → 메타 기록 순서를 지킨다.
/// - 이 서비스는 사진첩 원본을 절대 지우지 않는다. 원본 삭제는 검증이 끝난 뒤
///   사용자가 화면에서 따로 확인했을 때만 PhotoLibraryService 경유로 일어난다.
/// - 내보내기(복호화)를 항상 제공한다. 키는 이 기기 Keychain에만 있어
///   백업 복원으로는 열 수 없으므로 보관함 폴더는 백업에서 제외한다
///   (기기 교체 전 내보내기가 필요하다는 안내는 화면 문구로 알린다).
@MainActor
final class VaultService: ObservableObject {

    /// 금고 항목 메타데이터. 사진 내용·OCR 텍스트는 담지 않는다.
    struct VaultItem: Identifiable, Codable, Equatable {
        let id: UUID
        let createdAt: Date
        /// 원본 사진의 localIdentifier. 원본 삭제 제안·연결 확인용이며 없어도 된다.
        let originalLocalIdentifier: String?
        /// 원본(평문) 바이트 수.
        let byteSize: Int64
        /// 원본 SHA-256 해시(hex). 복호화 무결성 검증용.
        let sha256Hex: String
        let pixelWidth: Int
        let pixelHeight: Int

        var fileName: String { "\(id.uuidString).vault" }
    }

    enum VaultError: Error, Equatable {
        case locked
        case authenticationFailed
        case keychainFailed(status: OSStatus)
        case verificationFailed
        case corruptedItem
        case ioFailed
        case originalUnavailable
    }

    @Published private(set) var isUnlocked = false
    @Published private(set) var items: [VaultItem] = []

    private let fileManager = FileManager.default
    private let keychainService = "com.kimdoosi.sift.vault"
    private let keychainAccount = "vault-master-key"

    // MARK: - 저장 위치

    /// Application Support/Vault. 없으면 만들고 백업 제외를 건다.
    private func vaultDirectory() throws -> URL {
        guard let base = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            throw VaultError.ioFailed
        }
        let directory = base.appendingPathComponent("Vault", isDirectory: true)
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.complete]
            )
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var mutableDirectory = directory
            try? mutableDirectory.setResourceValues(values)
        }
        return directory
    }

    private func metadataURL() throws -> URL {
        try vaultDirectory().appendingPathComponent("metadata.vault")
    }

    private func metadataBackupURL() throws -> URL {
        try vaultDirectory().appendingPathComponent("metadata.bak.vault")
    }

    // MARK: - 잠금·해제

    /// Face ID(없으면 기기 암호)로 잠금을 푼다. 성공하면 메타데이터를 읽어 온다.
    /// 키 자체에는 생체 접근제어를 걸지 않는다 — 얼굴 재등록으로 키가 무효화되면
    /// 보관함 전체를 잃기 때문이다. 대신 이 세션 게이트 + 기기 잠금 상태
    /// (WhenUnlockedThisDeviceOnly)로 보호한다.
    func unlock() async throws {
        if isUnlocked { return }
        let context = LAContext()
        context.localizedFallbackTitle = String(localized: "vault.use_passcode")
        var authError: NSError?
        let policy: LAPolicy
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &authError) {
            policy = .deviceOwnerAuthenticationWithBiometrics
        } else {
            // 생체인증이 없거나 꺼져 있으면 기기 암호로 확인한다.
            policy = .deviceOwnerAuthentication
        }
        let reason = String(localized: "vault.unlock_reason")
        let success: Bool
        do {
            success = try await context.evaluatePolicy(policy, localizedReason: reason)
        } catch {
            throw VaultError.authenticationFailed
        }
        guard success else { throw VaultError.authenticationFailed }
        items = try loadMetadata()
        isUnlocked = true
    }

    /// 잠그면 메모리에서 항목 목록을 비운다.
    func lock() {
        isUnlocked = false
        items = []
    }

    // MARK: - 넣기 (복사 → 검증 → 메타 기록)

    /// 이미지 데이터를 금고에 복사한다. 원본 삭제는 하지 않는다.
    /// 저장 후 다시 읽어 복호화·해시가 맞을 때만 메타에 기록하고 반환한다.
    @discardableResult
    func add(
        imageData: Data,
        originalLocalIdentifier: String?,
        pixelWidth: Int,
        pixelHeight: Int
    ) throws -> VaultItem {
        guard isUnlocked else { throw VaultError.locked }
        let key = try loadOrCreateKey()
        let item = VaultItem(
            id: UUID(),
            createdAt: Date(),
            originalLocalIdentifier: originalLocalIdentifier,
            byteSize: Int64(imageData.count),
            sha256Hex: Self.sha256Hex(imageData),
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight
        )
        let sealed = try AES.GCM.seal(imageData, using: key)
        guard let combined = sealed.combined else { throw VaultError.ioFailed }
        let fileURL = try vaultDirectory().appendingPathComponent(item.fileName)
        do {
            try combined.write(
                to: fileURL,
                options: [.atomic, .completeFileProtection]
            )
            // 검증: 방금 쓴 파일을 다시 읽어 복호화하고 해시를 대조한다.
            let written = try Data(contentsOf: fileURL)
            let box = try AES.GCM.SealedBox(combined: written)
            let opened = try AES.GCM.open(box, using: key)
            guard Self.sha256Hex(opened) == item.sha256Hex else {
                throw VaultError.verificationFailed
            }
        } catch {
            try? fileManager.removeItem(at: fileURL)
            if let vaultError = error as? VaultError { throw vaultError }
            throw VaultError.ioFailed
        }
        items.insert(item, at: 0)
        do {
            try saveMetadata()
        } catch {
            // 메타 기록에 실패하면 방금 쓴 파일도 되돌린다(고아 파일 방지).
            items.removeAll { $0.id == item.id }
            try? fileManager.removeItem(at: fileURL)
            throw error
        }
        return item
    }

    /// 사진첩 자산을 금고에 복사한다. iCloud 원본은 내려받아서라도 복사한다.
    /// 원본 삭제는 하지 않는다 — 반환된 항목으로 화면이 사용자에게 따로 묻는다.
    @discardableResult
    func addFromPhotoLibrary(asset: PHAsset) async throws -> VaultItem {
        guard isUnlocked else { throw VaultError.locked }
        guard let data = await Self.originalData(for: asset) else {
            throw VaultError.originalUnavailable
        }
        return try add(
            imageData: data,
            originalLocalIdentifier: asset.localIdentifier,
            pixelWidth: asset.pixelWidth,
            pixelHeight: asset.pixelHeight
        )
    }

    // MARK: - 꺼내기·지우기

    /// 복호화된 원본 데이터를 반환한다(내보내기·표시용). 해시까지 검증한다.
    func exportData(for item: VaultItem) throws -> Data {
        guard isUnlocked else { throw VaultError.locked }
        let key = try loadOrCreateKey()
        let fileURL = try vaultDirectory().appendingPathComponent(item.fileName)
        guard let combined = try? Data(contentsOf: fileURL) else {
            throw VaultError.corruptedItem
        }
        let opened: Data
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            opened = try AES.GCM.open(box, using: key)
        } catch {
            throw VaultError.corruptedItem
        }
        guard Self.sha256Hex(opened) == item.sha256Hex else {
            throw VaultError.corruptedItem
        }
        return opened
    }

    /// 복호화된 이미지. 표시·공유용.
    func exportImage(for item: VaultItem) throws -> UIImage {
        let data = try exportData(for: item)
        guard let image = UIImage(data: data) else { throw VaultError.corruptedItem }
        return image
    }

    /// 금고 안의 복사본만 지운다. 사진첩 원본과는 무관하다.
    func delete(_ item: VaultItem) throws {
        guard isUnlocked else { throw VaultError.locked }
        let fileURL = try vaultDirectory().appendingPathComponent(item.fileName)
        try? fileManager.removeItem(at: fileURL)
        items.removeAll { $0.id == item.id }
        try saveMetadata()
    }

    // MARK: - 메타데이터 (암호화 저장)

    private func loadMetadata() throws -> [VaultItem] {
        let key = try loadOrCreateKey()
        for url in [try metadataURL(), try metadataBackupURL()] {
            guard let combined = try? Data(contentsOf: url) else { continue }
            if let box = try? AES.GCM.SealedBox(combined: combined),
               let opened = try? AES.GCM.open(box, using: key),
               let decoded = try? JSONDecoder().decode([VaultItem].self, from: opened) {
                return decoded.sorted { $0.createdAt > $1.createdAt }
            }
        }
        // 메타 파일이 아예 없으면 빈 금고다. 있는데 못 읽으면 손상으로 본다.
        let mainExists = fileManager.fileExists(atPath: try metadataURL().path)
        if mainExists { throw VaultError.corruptedItem }
        return []
    }

    private func saveMetadata() throws {
        let key = try loadOrCreateKey()
        let encoded = try JSONEncoder().encode(items)
        let sealed = try AES.GCM.seal(encoded, using: key)
        guard let combined = sealed.combined else { throw VaultError.ioFailed }
        let mainURL = try metadataURL()
        let backupURL = try metadataBackupURL()
        // 직전 메타를 백업으로 남긴 뒤 교체한다.
        if fileManager.fileExists(atPath: mainURL.path) {
            try? fileManager.removeItem(at: backupURL)
            try? fileManager.copyItem(at: mainURL, to: backupURL)
        }
        try combined.write(to: mainURL, options: [.atomic, .completeFileProtection])
    }

    // MARK: - 키 (Keychain)

    /// 256비트 대칭키를 Keychain에서 읽거나 처음 한 번 만들어 넣는다.
    /// 이 기기에서만, 기기 잠금이 풀린 상태에서만 읽힌다.
    private func loadOrCreateKey() throws -> SymmetricKey {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 {
            return SymmetricKey(data: data)
        }
        guard status == errSecItemNotFound else {
            throw VaultError.keychainFailed(status: status)
        }
        let key = SymmetricKey(size: .bits256)
        let keyData = key.withUnsafeBytes { Data($0) }
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: keyData,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw VaultError.keychainFailed(status: addStatus)
        }
        return key
    }

    // MARK: - 도우미

    private static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// 원본 데이터 요청. continuation 1회 resume 보장.
    private nonisolated static func originalData(for asset: PHAsset) async -> Data? {
        await withCheckedContinuation { continuation in
            let lock = NSLock()
            var resumed = false
            let options = PHImageRequestOptions()
            options.version = .original
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestImageDataAndOrientation(
                for: asset,
                options: options
            ) { data, _, _, _ in
                lock.lock()
                let shouldResume = !resumed
                resumed = true
                lock.unlock()
                if shouldResume {
                    continuation.resume(returning: data)
                }
            }
        }
    }
}
