import CryptoKit
import ImageIO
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
        /// 사용자가 인증을 취소함. 오류 알림을 띄우지 않는다.
        case authenticationCancelled
        /// 기기 암호가 없어 잠금을 걸 수 없음.
        case passcodeNotSet
        case keychainFailed(status: OSStatus)
        case verificationFailed
        case corruptedItem
        case ioFailed
        case originalUnavailable
    }

    @Published private(set) var isUnlocked = false
    @Published private(set) var items: [VaultItem] = []
    #if DEBUG
    /// 데모 시드 전용 메모리 이미지. 파일·Keychain을 건드리지 않는다.
    private var demoImages: [UUID: Data] = [:]
    private var isDemoSeeded = false
    #endif

    private let fileManager = FileManager.default
    private let keychainService = "com.kimdoosi.sievly.vault"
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
    ///
    /// 정책은 .deviceOwnerAuthentication 하나로 쓴다: 생체인증이 되면 먼저
    /// 시도하고, 실패·취소하면 기기 암호 입력으로 넘어간다.
    /// (.deviceOwnerAuthenticationWithBiometrics는 "기기 암호 사용" 버튼을
    /// 눌러도 암호 입력이 뜨지 않고 userFallback 오류만 돌아온다.)
    func unlock() async throws {
        if isUnlocked { return }
        let context = LAContext()
        var authError: NSError?
        guard context.canEvaluatePolicy(
            .deviceOwnerAuthentication, error: &authError
        ) else {
            if authError?.code == LAError.passcodeNotSet.rawValue {
                throw VaultError.passcodeNotSet
            }
            throw VaultError.authenticationFailed
        }
        let reason = String(localized: "vault.unlock_reason")
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: reason
            )
            guard success else { throw VaultError.authenticationFailed }
        } catch let error as LAError {
            switch error.code {
            case .userCancel, .systemCancel, .appCancel:
                throw VaultError.authenticationCancelled
            case .passcodeNotSet:
                throw VaultError.passcodeNotSet
            default:
                throw VaultError.authenticationFailed
            }
        }
        items = try loadMetadata()
        isUnlocked = true
    }

    /// 잠그면 메모리에서 항목 목록을 비운다.
    func lock() {
        #if DEBUG
        // 데모 시드는 인증 없이 다시 열 수 없어 잠그지 않는다.
        if isDemoSeeded { return }
        #endif
        isUnlocked = false
        items = []
    }

    // MARK: - 넣기 (복사 → 검증 → 메타 기록)

    /// 이미지 데이터를 금고에 복사한다. 원본 삭제는 하지 않는다.
    /// 저장 후 다시 읽어 복호화·해시가 맞을 때만 메타에 기록하고 반환한다.
    /// 암호화·검증은 큰 사진에서도 화면이 멈추지 않게 백그라운드에서 한다.
    @discardableResult
    func add(
        imageData: Data,
        originalLocalIdentifier: String?,
        pixelWidth: Int,
        pixelHeight: Int
    ) async throws -> VaultItem {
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
        let fileURL = try vaultDirectory().appendingPathComponent(item.fileName)
        do {
            try await Task.detached(priority: .userInitiated) {
                let sealed = try AES.GCM.seal(imageData, using: key)
                guard let combined = sealed.combined else {
                    throw VaultError.ioFailed
                }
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
            }.value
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
        return try await add(
            imageData: data,
            originalLocalIdentifier: asset.localIdentifier,
            pixelWidth: asset.pixelWidth,
            pixelHeight: asset.pixelHeight
        )
    }

    // MARK: - 꺼내기·지우기

    /// 복호화된 원본 데이터를 반환한다(내보내기·표시용). 해시까지 검증한다.
    func exportData(for item: VaultItem) throws -> Data {
        #if DEBUG
        if let demoData = demoImages[item.id] { return demoData }
        #endif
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

    /// 그리드용 썸네일. 원본 전체를 디코딩하지 않고 ImageIO로 축소해
    /// 읽는다(큰 사진이 많아도 메모리가 튀지 않는다). 복호화·축소는
    /// 백그라운드에서 한다.
    func thumbnailImage(for item: VaultItem, maxPixel: Int = 360) async -> UIImage? {
        #if DEBUG
        if let demoData = demoImages[item.id] {
            return Self.downsampledImage(from: demoData, maxPixel: maxPixel)
        }
        #endif
        guard isUnlocked,
              let key = try? loadOrCreateKey(),
              let fileURL = try? vaultDirectory()
                .appendingPathComponent(item.fileName)
        else { return nil }
        return await Task.detached(priority: .userInitiated) {
            guard let combined = try? Data(contentsOf: fileURL),
                  let box = try? AES.GCM.SealedBox(combined: combined),
                  let opened = try? AES.GCM.open(box, using: key)
            else { return nil }
            return Self.downsampledImage(from: opened, maxPixel: maxPixel)
        }.value
    }

    private nonisolated static func downsampledImage(
        from data: Data,
        maxPixel: Int
    ) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(
                source, 0, options as CFDictionary
              )
        else { return UIImage(data: data) }
        return UIImage(cgImage: cgImage)
    }

    /// 금고 안의 복사본만 지운다. 사진첩 원본과는 무관하다.
    func delete(_ item: VaultItem) throws {
        #if DEBUG
        if demoImages.removeValue(forKey: item.id) != nil {
            items.removeAll { $0.id == item.id }
            return
        }
        #endif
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

    #if DEBUG
    /// 데모 시드 전용: 인증·Keychain 없이 메모리 항목으로 열린 상태를 만든다.
    func seedDemoItems(_ entries: [(data: Data, width: Int, height: Int)]) {
        isDemoSeeded = true
        demoImages = [:]
        items = entries.map { entry in
            let item = VaultItem(
                id: UUID(),
                createdAt: Date(),
                originalLocalIdentifier: nil,
                byteSize: Int64(entry.data.count),
                sha256Hex: Self.sha256Hex(entry.data),
                pixelWidth: entry.width,
                pixelHeight: entry.height
            )
            demoImages[item.id] = entry.data
            return item
        }
        isUnlocked = true
    }
    #endif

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

    private nonisolated static func sha256Hex(_ data: Data) -> String {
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
