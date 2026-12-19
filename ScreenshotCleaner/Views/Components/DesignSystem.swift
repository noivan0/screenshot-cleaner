import SwiftUI
import UIKit

/// Sievly 디자인 시스템. 정본 문서: 저장소 밖 DESIGN_SYSTEM.md.
/// 액센트 1개 예산, 8pt 간격, 시스템 컴포넌트 우선, 장식 금지.
enum DS {
    // MARK: 색 (대비 실측값은 DESIGN_SYSTEM.md)
    static let accent = Color.accentColor
    /// 채운 버튼 배경. 다크에서도 흰 글자 대비 5.18:1을 유지하려고 고정한다.
    static let accentFill = Color(red: 0.761, green: 0.255, blue: 0.047) // #C2410C
    static let accentTint = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.761, green: 0.255, blue: 0.047, alpha: 0.28)
            : UIColor(red: 1.0, green: 0.953, blue: 0.910, alpha: 1) // #FFF3E8
    })
    static let ink = Color.primary
    /// 보조 본문. 시스템 secondary보다 진하게 잡아 본문 대비 4.5:1을 넘긴다.
    static let secondary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.682, green: 0.682, blue: 0.698, alpha: 1) // #AEAEB2
            : UIColor(red: 0.388, green: 0.388, blue: 0.400, alpha: 1) // #636366
    })
    static let background = Color(.systemGroupedBackground)
    static let card = Color(.secondarySystemGroupedBackground)
    static let hairline = Color(.separator)
    static let destructive = Color(red: 0.843, green: 0, blue: 0.082) // #D70015
    static let success = Color(red: 0.141, green: 0.541, blue: 0.239) // #248A3D

    // MARK: 간격 (8pt 스케일, 4는 하프 스텝)
    static let space1: CGFloat = 4
    static let space2: CGFloat = 8
    static let space3: CGFloat = 12
    static let space4: CGFloat = 16
    static let space6: CGFloat = 24
    static let space8: CGFloat = 32

    // MARK: 모서리
    static let radiusCard: CGFloat = 16
    static let radiusThumb: CGFloat = 14
    static let radiusButton: CGFloat = 14
    static let radiusChip: CGFloat = 16
}

/// 주요 행동 버튼: 높이 50, accentFill, headline.
struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = DS.accentFill

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(tint)
            .clipShape(RoundedRectangle(cornerRadius: DS.radiusButton))
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

/// 보조 버튼: 카드 배경 + hairline.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(DS.ink)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: DS.radiusButton))
            .overlay(
                RoundedRectangle(cornerRadius: DS.radiusButton)
                    .strokeBorder(DS.hairline, lineWidth: 0.5)
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension View {
    /// 카드 표면: radius 16 + hairline, 그림자 없음.
    func dsCard() -> some View {
        background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: DS.radiusCard))
            .overlay(
                RoundedRectangle(cornerRadius: DS.radiusCard)
                    .strokeBorder(DS.hairline, lineWidth: 0.5)
            )
    }

    /// 썸네일 테두리.
    func dsThumbBorder(selected: Bool = false) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: DS.radiusThumb)
                .strokeBorder(
                    selected ? DS.accent : DS.hairline,
                    lineWidth: selected ? 2.5 : 0.5
                )
        )
    }
}

/// 분류·필터 칩. 선택 상태는 tint 배경으로만 말한다(채운 액센트 금지).
struct DSChip: View {
    let titleKey: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(LocalizedStringKey(titleKey))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isSelected ? DS.accent : DS.secondary)
                .padding(.horizontal, DS.space3)
                .frame(height: 32)
                .background(isSelected ? DS.accentTint : DS.card)
                .clipShape(Capsule())
                .overlay(
                    Capsule().strokeBorder(
                        isSelected ? DS.accent.opacity(0.45) : DS.hairline,
                        lineWidth: 0.5
                    )
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// 빈 상태·권한 안내 공통형. 행동은 최대 1개.
struct DSEmptyState: View {
    let systemImage: String
    let titleKey: String
    let messageKey: String
    var actionTitleKey: String?
    var action: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(LocalizedStringKey(titleKey), systemImage: systemImage)
        } description: {
            Text(LocalizedStringKey(messageKey))
        } actions: {
            if let actionTitleKey, let action {
                Button(LocalizedStringKey(actionTitleKey), action: action)
                    .buttonStyle(.borderedProminent)
                    .tint(DS.accentFill)
            }
        }
    }
}

/// 목록 행 아이콘: accentTint 사각형 + accent 심볼 (무지개 금지).
struct DSRowIcon: View {
    let systemImage: String

    var body: some View {
        Image(systemName: systemImage)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(DS.accent)
            .frame(width: 30, height: 30)
            .background(DS.accentTint)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
