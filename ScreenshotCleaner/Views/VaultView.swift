import Photos
import PhotosUI
import SwiftUI
import UIKit

/// 암호화 보관함 화면. Face ID(또는 기기 암호)로 열어야 내용이 보인다.
/// 사진은 복사해서 넣고, 원본 삭제는 복사가 검증된 뒤 따로 물어본다.
struct VaultView: View {
    @Binding var showingPaywall: Bool
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @EnvironmentObject private var ocrService: OCRService
    @EnvironmentObject private var store: StoreService
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var vault = VaultService()

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showingPicker = false
    @State private var showingLimitAlert = false
    @State private var pendingOriginalIDs: [String] = []
    @State private var showingOriginalDeleteConfirm = false
    @State private var selectedItem: VaultService.VaultItem?
    @State private var errorMessage: String?

    private let columns = [
        GridItem(.flexible(), spacing: DS.space2),
        GridItem(.flexible(), spacing: DS.space2),
        GridItem(.flexible(), spacing: DS.space2),
    ]

    var body: some View {
        NavigationStack {
            Group {
                if vault.isUnlocked {
                    unlockedContent
                } else {
                    lockedContent
                }
            }
            .background(DS.background)
            .navigationTitle("vault.title")
            .toolbar {
                if vault.isUnlocked {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("vault.lock", systemImage: "lock.fill") {
                            vault.lock()
                        }
                    }
                }
            }
            .task {
                #if DEBUG
                if DemoSeed.isEnabled && !vault.isUnlocked {
                    vault.seedDemoItems(DemoSeed.vaultEntries())
                }
                #endif
            }
            .onChange(of: scenePhase) { _, phase in
                // 앱을 벗어나면 보관함을 잠근다. 열려 있던 상세도 닫는다.
                if phase != .active && vault.isUnlocked {
                    selectedItem = nil
                    vault.lock()
                }
            }
            .photosPicker(
                isPresented: $showingPicker,
                selection: $pickerItems,
                matching: .images,
                photoLibrary: .shared()
            )
            .onChange(of: pickerItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                Task { await addPicked(newItems) }
            }
            .sheet(item: $selectedItem) { item in
                VaultDetailView(item: item, vault: vault)
            }
            .alert("vault.limit_title", isPresented: $showingLimitAlert) {
                Button("paywall.upgrade") { showingPaywall = true }
                Button("action.cancel", role: .cancel) {}
            } message: {
                Text(String(
                    format: String(localized: "vault.limit_message_format"),
                    PureLogic.freeVaultLimit
                ))
            }
            .alert("vault.added_title", isPresented: $showingOriginalDeleteConfirm) {
                Button("vault.delete_original", role: .destructive) {
                    Task { await deleteOriginals() }
                }
                Button("vault.keep_original", role: .cancel) {
                    pendingOriginalIDs.removeAll()
                }
            } message: {
                Text(String(
                    format: String(localized: "vault.added_message_format"),
                    pendingOriginalIDs.count
                ))
            }
            .alert(
                "vault.error_title",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("action.ok", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    // MARK: - 잠긴 화면

    private var lockedContent: some View {
        ScrollView {
            VStack(spacing: DS.space4) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(DS.accent)
                    .frame(width: 88, height: 88)
                    .background(DS.accentTint)
                    .clipShape(Circle())
                    .padding(.top, DS.space8)
                Text("vault.locked_title")
                    .font(.title3.weight(.semibold))
                Text("vault.locked_body")
                    .font(.subheadline)
                    .foregroundStyle(DS.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    Task { await unlock() }
                } label: {
                    Label("vault.unlock", systemImage: "faceid")
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, DS.space2)
                Text("vault.recovery_note")
                    .font(.footnote)
                    .foregroundStyle(DS.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, DS.space6)
            .padding(.bottom, DS.space8)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - 열린 화면

    private var unlockedContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: DS.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(countText)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                    if !store.isPro {
                        Text("vault.free_limit_note")
                            .font(.caption)
                            .foregroundStyle(DS.secondary)
                    }
                }
                Spacer()
                Button {
                    if PureLogic.canAddToVault(
                        currentCount: vault.items.count,
                        isPro: store.isPro
                    ) {
                        showingPicker = true
                    } else {
                        showingLimitAlert = true
                    }
                } label: {
                    Label("vault.add", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, DS.space4)
                        .frame(height: 40)
                        .background(DS.accentFill)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, DS.space4)
            .padding(.top, DS.space2)
            .padding(.bottom, DS.space4)

            if vault.items.isEmpty {
                DSEmptyState(
                    systemImage: "lock.shield",
                    titleKey: "vault.empty_title",
                    messageKey: "vault.empty_body"
                )
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: DS.space2) {
                        ForEach(vault.items) { item in
                            VaultCell(item: item, vault: vault)
                                .aspectRatio(0.78, contentMode: .fit)
                                .onTapGesture { selectedItem = item }
                        }
                    }
                    .padding(.horizontal, DS.space4)

                    HStack(alignment: .top, spacing: DS.space3) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(DS.accent)
                        Text("vault.backup_note")
                            .font(.footnote)
                            .foregroundStyle(DS.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(DS.space3)
                    .dsCard()
                    .padding(.horizontal, DS.space4)
                    .padding(.vertical, DS.space4)
                }
            }
        }
    }

    private var countText: String {
        if store.isPro {
            return String(
                format: String(localized: "vault.count_pro_format"),
                vault.items.count
            )
        }
        return String(
            format: String(localized: "vault.count_format"),
            vault.items.count,
            PureLogic.freeVaultLimit
        )
    }

    // MARK: - 동작

    private func unlock() async {
        do {
            try await vault.unlock()
        } catch VaultService.VaultError.authenticationCancelled {
            // 사용자가 취소한 것은 오류가 아니다.
        } catch VaultService.VaultError.passcodeNotSet {
            errorMessage = String(localized: "vault.error_no_passcode")
        } catch {
            errorMessage = String(localized: "vault.error_auth")
        }
    }

    /// 고른 사진을 금고에 복사한다. 무료 한도를 넘기는 만큼은 넣지 않고 알린다.
    /// 복사가 검증된 원본만 삭제 확인 대상으로 모은다.
    private func addPicked(_ picked: [PhotosPickerItem]) async {
        defer { pickerItems = [] }
        var addedOriginalIDs: [String] = []
        var hitLimit = false
        for pickedItem in picked {
            if !PureLogic.canAddToVault(
                currentCount: vault.items.count,
                isPro: store.isPro
            ) {
                hitLimit = true
                break
            }
            guard let data = try? await pickedItem.loadTransferable(type: Data.self) else {
                errorMessage = String(localized: "vault.error_generic")
                continue
            }
            let image = UIImage(data: data)
            do {
                let item = try await vault.add(
                    imageData: data,
                    originalLocalIdentifier: pickedItem.itemIdentifier,
                    pixelWidth: Int(image?.size.width ?? 0),
                    pixelHeight: Int(image?.size.height ?? 0)
                )
                if let originalID = item.originalLocalIdentifier {
                    addedOriginalIDs.append(originalID)
                }
            } catch {
                errorMessage = String(localized: "vault.error_generic")
            }
        }
        if hitLimit {
            showingLimitAlert = true
        } else if !addedOriginalIDs.isEmpty {
            pendingOriginalIDs = addedOriginalIDs
            showingOriginalDeleteConfirm = true
        }
    }

    /// 사용자가 확인한 경우에만 원본을 지운다(기존 삭제 경로 경유).
    /// 다른 삭제와 같은 무료 한도를 적용하고, 제한된 접근 등으로 원본을
    /// 찾지 못하면 조용히 넘기지 않고 알린다.
    private func deleteOriginals() async {
        let ids = pendingOriginalIDs
        pendingOriginalIDs.removeAll()
        guard UsageLimits.canDelete(count: ids.count, isPro: store.isPro) else {
            showingPaywall = true
            return
        }
        let result = PHAsset.fetchAssets(
            withLocalIdentifiers: ids,
            options: nil
        )
        var items: [ScreenshotItem] = []
        result.enumerateObjects { asset, _, _ in
            items.append(ScreenshotItem(asset: asset))
        }
        guard items.count == ids.count else {
            errorMessage = String(localized: "vault.original_delete_unavailable")
            return
        }
        switch await photoLibrary.delete(items) {
        case .deleted:
            UsageLimits.consumeDeletions(count: items.count, isPro: store.isPro)
            ocrService.purgeCache(for: items.map { $0.id })
            photoLibrary.refreshAfterDeletion()
        case .cancelled:
            break
        case .failed:
            errorMessage = String(localized: "delete.failed")
        }
    }
}

/// 금고 셀. 복호화한 썸네일만 보여준다.
private struct VaultCell: View {
    let item: VaultService.VaultItem
    let vault: VaultService
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                DS.card
                    .overlay {
                        Image(systemName: "lock.fill")
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: DS.radiusThumb))
        .overlay(
            RoundedRectangle(cornerRadius: DS.radiusThumb)
                .strokeBorder(DS.hairline, lineWidth: 0.5)
        )
        .task(id: item.id) {
            image = await vault.thumbnailImage(for: item)
        }
    }
}

/// 금고 항목 상세: 크게 보기, 내보내기(공유), 복사본 삭제.
private struct VaultDetailView: View {
    let item: VaultService.VaultItem
    let vault: VaultService
    @Environment(\.dismiss) private var dismiss

    @State private var image: UIImage?
    @State private var exportFile: ExportFile?
    @State private var showingDeleteConfirm = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: DS.space4) {
                ZStack {
                    DS.background
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } else {
                        ProgressView()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: DS.radiusCard))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.radiusCard)
                        .strokeBorder(DS.hairline, lineWidth: 0.5)
                )

                HStack(spacing: DS.space3) {
                    Button {
                        prepareExport()
                    } label: {
                        Label("vault.export", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button(role: .destructive) {
                        showingDeleteConfirm = true
                    } label: {
                        Label("vault.delete_copy", systemImage: "trash")
                            .foregroundStyle(DS.destructive)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                Text(String(
                    format: String(localized: "vault.detail_size_format"),
                    ByteCountFormatter.string(
                        fromByteCount: item.byteSize,
                        countStyle: .file
                    )
                ))
                .font(.footnote)
                .foregroundStyle(DS.secondary)
            }
            .padding(DS.space4)
            .background(DS.background)
            .navigationTitle("vault.detail_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("action.done") { dismiss() }
                }
            }
            .task {
                image = try? vault.exportImage(for: item)
            }
            .sheet(item: $exportFile) { file in
                ShareSheet(items: [file.url])
                    .onDisappear {
                        // 복호화된 임시 파일을 남기지 않는다.
                        try? FileManager.default.removeItem(at: file.url)
                    }
            }
            .alert("vault.delete_copy_title", isPresented: $showingDeleteConfirm) {
                Button("action.delete", role: .destructive) {
                    deleteCopy()
                }
                Button("action.cancel", role: .cancel) {}
            } message: {
                Text("vault.delete_copy_message")
            }
            .alert(
                "vault.error_title",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("action.ok", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    /// 복호화한 원본을 임시 파일로 써서 공유 시트로 내보낸다.
    private func prepareExport() {
        do {
            let data = try vault.exportData(for: item)
            let ext = PureLogic.imageFileExtension(for: data)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("vault-export-\(item.id.uuidString).\(ext)")
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            exportFile = ExportFile(url: url)
        } catch {
            errorMessage = String(localized: "vault.error_generic")
        }
    }

    private func deleteCopy() {
        do {
            try vault.delete(item)
            dismiss()
        } catch {
            errorMessage = String(localized: "vault.error_generic")
        }
    }
}

/// 내보내기 임시 파일. sheet(item:) 식별자용 래퍼.
private struct ExportFile: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// 시스템 공유 시트.
private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(
        _ uiViewController: UIActivityViewController,
        context: Context
    ) {}
}
