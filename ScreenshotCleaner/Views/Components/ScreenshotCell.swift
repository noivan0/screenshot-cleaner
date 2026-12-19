import SwiftUI

/// 썸네일 셀: 이미지 + 분류·날짜 캡션.
/// 선택은 링+체크, 보관은 북마크 배지로 색 외 신호를 병행한다.
struct ScreenshotCell: View {
    let item: ScreenshotItem
    let category: ScreenshotCategory?
    let isKept: Bool
    let isSelected: Bool
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @State private var thumbnail: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.space2) {
            ZStack(alignment: .topLeading) {
                Group {
                    if let thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFill()
                    } else {
                        DS.card
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity)
                .aspectRatio(0.62, contentMode: .fit)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: DS.radiusThumb))
                .dsThumbBorder(selected: isSelected)

                if isKept {
                    Image(systemName: "bookmark.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(DS.success)
                        .clipShape(Circle())
                        .padding(DS.space2)
                        .accessibilityLabel(Text("library.filter.kept"))
                }

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(DS.accentFill)
                        .clipShape(Circle())
                        .padding(DS.space2)
                        .frame(maxWidth: .infinity, alignment: .topTrailing)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                if let category, category != .all {
                    Text(LocalizedStringKey(category.titleKey))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DS.ink)
                        .lineLimit(1)
                }
                Text(item.creationDate?.formatted(
                    .dateTime.month(.abbreviated).day()
                ) ?? "")
                    .font(.caption)
                    .foregroundStyle(DS.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 2)
        }
        .contentShape(Rectangle())
        .task(id: item.id) {
            thumbnail = await photoLibrary.thumbnail(
                for: item,
                size: CGSize(width: 360, height: 580)
            )
        }
    }
}
