// iOS 18 兼容层。
//
// 上游把最低系统版本定在 26/27，处处直接用 Liquid Glass 与 iOS 27 的场景 API。
// 这份文件把那些调用换成 18 上能跑的等价实现：玻璃效果用材质加描边近似，
// 纯装饰性的新修饰符变成空操作，场景类 API 退化成保守值。
// 源码只在调用点改名字，逻辑不动。
import SwiftUI

@available(iOS, deprecated: 26.0, message: "iOS 18 兼容层")
struct IOSGlassContainer<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        content
    }
}

extension View {
    /// 近似 `.glassEffect(...)`：半透明材质 + 一圈高光描边 + 轻微投影。
    func iosGlass(rounded radius: CGFloat, tint: Color? = nil, interactive: Bool = true) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .background {
                shape.fill(.ultraThinMaterial)
                    .overlay(shape.fill((tint ?? .clear).opacity(tint == nil ? 0 : 0.55)))
            }
            .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.8))
            .shadow(color: .black.opacity(interactive ? 0.14 : 0.08), radius: 10, y: 3)
    }

    func iosGlassCapsule(tint: Color? = nil, interactive: Bool = true) -> some View {
        self
            .background {
                Capsule().fill(.ultraThinMaterial)
                    .overlay(Capsule().fill((tint ?? .clear).opacity(tint == nil ? 0 : 0.55)))
            }
            .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.8))
            .shadow(color: .black.opacity(interactive ? 0.14 : 0.08), radius: 10, y: 3)
    }

    /// iOS 26 的 `.navigationSubtitle(...)`：18 上没有对应位置，弃用。
    func iosNavigationSubtitle(_ subtitle: String) -> some View { self }

    /// iOS 26 的 `.containerCornerOffset(...)`：18 上窗口控件不覆盖内容，空操作。
    func iosContainerCornerOffset(_ edges: Edge.Set, sizeToFit: Bool) -> some View { self }

    /// iOS 26 的 `.labelIconToTitleSpacing(...)`。
    func iosLabelIconSpacing(_ spacing: CGFloat) -> some View { self }

    /// iOS 26 的 `.scrollEdgeEffectStyle(...)`。
    func iosScrollEdgeEffectStyle() -> some View { self }
}

extension ButtonStyle where Self == BorderedProminentButtonStyle {
    /// `.glassProminent` 在 18 上的近似。
    static var iosGlassProminent: BorderedProminentButtonStyle { .borderedProminent }
}

extension ButtonStyle where Self == BorderedButtonStyle {
    /// `.glass` 在 18 上的近似。
    static var iosGlassButton: BorderedButtonStyle { .bordered }
}
