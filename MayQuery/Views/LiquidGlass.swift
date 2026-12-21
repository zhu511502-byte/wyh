import Foundation
import SwiftUI

/// 液态玻璃背景：系统分组背景 + 缓慢漂移的蓝/青/紫光斑。
struct LiquidGlassBackground: View {
    @State private var animate = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(UIColor.systemGroupedBackground)

                Circle()
                    .fill(Color(red: 0.20, green: 0.48, blue: 1.0).opacity(0.30))
                    .frame(width: geo.size.width * 0.95, height: geo.size.width * 0.95)
                    .blur(radius: 70)
                    .offset(
                        x: animate ? -geo.size.width * 0.28 : -geo.size.width * 0.12,
                        y: animate ? -geo.size.height * 0.26 : -geo.size.height * 0.16
                    )

                Circle()
                    .fill(Color(red: 0.35, green: 0.82, blue: 1.0).opacity(0.30))
                    .frame(width: geo.size.width * 0.80, height: geo.size.width * 0.80)
                    .blur(radius: 80)
                    .offset(
                        x: animate ? geo.size.width * 0.30 : geo.size.width * 0.14,
                        y: animate ? geo.size.height * 0.10 : geo.size.height * 0.22
                    )

                Circle()
                    .fill(Color(red: 0.66, green: 0.45, blue: 1.0).opacity(0.22))
                    .frame(width: geo.size.width * 0.70, height: geo.size.width * 0.70)
                    .blur(radius: 80)
                    .offset(
                        x: animate ? -geo.size.width * 0.12 : geo.size.width * 0.06,
                        y: animate ? geo.size.height * 0.32 : geo.size.height * 0.18
                    )
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 10).repeatForever(autoreverses: true)) {
                animate = true
            }
        }
    }
}

/// 液态玻璃卡片表面：
/// - iOS 26+（Xcode 26 / Swift 6.2 编译器）使用系统原生 Liquid Glass `glassEffect`；
/// - 低版本与当前 Xcode 16.4 构建使用高光描边 + 超薄材质 + 渐变的等效视觉。
struct GlassSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat = 22
    var tint: Color?
    var shadow: Bool = true

    @ViewBuilder
    private func fallback(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.42), Color.white.opacity(0.08), Color.white.opacity(0.20)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    if let tint {
                        shape.fill(tint.opacity(0.10))
                    }
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.85), Color.white.opacity(0.16), Color.white.opacity(0.55)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
            }
            .shadow(
                color: Color.black.opacity(shadow ? 0.12 : 0),
                radius: shadow ? 18 : 0,
                x: 0,
                y: shadow ? 9 : 0
            )
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    @ViewBuilder
    private func nativeGlass(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if let tint {
            content.glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else {
            content.glassEffect(.regular.interactive(), in: shape)
        }
    }
    #endif

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            nativeGlass(content)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }
}

extension View {
    func glassSurface(cornerRadius: CGFloat = 22, tint: Color? = nil, shadow: Bool = true) -> some View {
        modifier(GlassSurfaceModifier(cornerRadius: cornerRadius, tint: tint, shadow: shadow))
    }
}

struct GlassPrimaryButtonStyle: ButtonStyle {
    var tint: Color = .mayPrimary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint, tint.opacity(0.72)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.5), lineWidth: 1))
            .shadow(color: tint.opacity(0.35), radius: 12, x: 0, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

struct GlassIconButtonStyle: ButtonStyle {
    var tint: Color = .mayPrimary
    var size: CGFloat = 34

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .glassSurface(cornerRadius: size / 2, tint: tint, shadow: false)
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct GlassPillButtonStyle: ButtonStyle {
    var tint: Color = .mayPrimary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .glassSurface(cornerRadius: 16, tint: tint, shadow: false)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: configuration.isPressed)
    }
}
