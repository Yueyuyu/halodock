import AppKit
import SwiftUI

/// 严格对齐 ui-design-lab/systems/pulse-desktop/foundations/tokens.css 与 web/model.js。
enum PulseTokens {
    static let surface = Color(red: 0, green: 0, blue: 0)                        // #000000
    static let ink = Color(red: 1, green: 1, blue: 1)                            // #FFFFFF
    static let muted = Color(red: 160.0 / 255, green: 160.0 / 255, blue: 160.0 / 255) // #A0A0A0
    static let line = Color(red: 48.0 / 255, green: 48.0 / 255, blue: 48.0 / 255)     // #303030
    static let track = Color(red: 46.0 / 255, green: 46.0 / 255, blue: 46.0 / 255)    // #2E2E2E
    static let hover = Color.white.opacity(22.0 / 255.0)                         // #ffffff16
    static let grabMark = Color(red: 102.0 / 255, green: 102.0 / 255, blue: 102.0 / 255) // #666666
    static let green = Color(red: 0, green: 0.90, blue: 0.55)                    // #00E68C
    static let amber = Color(red: 1, green: 0.76, blue: 0.15)                    // #FFC226
    static let red = Color(red: 1, green: 0.31, blue: 0.26)                      // #FF4F42
    static let spent = Color(red: 0.85, green: 0.09, blue: 0.13)                 // #D91721
    static let claude = Color(red: 224.0 / 255, green: 122.0 / 255, blue: 95.0 / 255) // #E07A5F

    static func color(for tone: PulseQuotaTone) -> Color {
        switch tone {
        case .healthy: return green
        case .caution: return amber
        case .critical: return red
        case .spent: return spent
        case .unknown: return muted
        }
    }
}

/// 1:1 移植 ui-design-lab/systems/pulse-desktop/web/upstream/pulse.js 的 berthPath（n=4 48段超椭圆 + 24×38 flare）。
struct DockBerthShape: Shape {
    var side: DockSide = .right
    var openness: CGFloat = 1.0

    func path(in rect: CGRect) -> Path {
        let width = Double(rect.width)
        let height = Double(rect.height)
        let open = Double(openness)
        let f = min(24.0 * open, height / 2.0)
        let r = max(min(6.0 + 20.0 * open, min(width, (height - 2.0 * f) / 2.0)), 0.0)
        let fw = max(min(38.0 * open, width - r), 0.0)
        let k = 0.55

        func pt(_ x: Double, _ y: Double) -> CGPoint {
            let mappedX = (side == .left) ? (width - x) : x
            return CGPoint(x: rect.minX + mappedX, y: rect.minY + y)
        }

        var p = Path()
        p.move(to: pt(r, f))
        p.addLine(to: pt(width - fw, f))
        p.addCurve(to: pt(width, 0),
                   control1: pt(width - fw * (1.0 - k), f),
                   control2: pt(width, f * k))
        p.addLine(to: pt(width, height))
        p.addCurve(to: pt(width - fw, height - f),
                   control1: pt(width, height - f * k),
                   control2: pt(width - fw * (1.0 - k), height - f))
        p.addLine(to: pt(r, height - f))

        let corners: [(Double, Double, Double)] = [
            (r, height - f - r, Double.pi / 2.0),
            (r, f + r, Double.pi)
        ]
        for (cx, cy, start) in corners {
            for i in 0...48 {
                let a = start + (Double(i) / 48.0) * (Double.pi / 2.0)
                let c = cos(a), s = sin(a)
                let x = cx + r * (c >= 0 ? 1.0 : -1.0) * sqrt(abs(c))
                let y = cy + r * (s >= 0 ? 1.0 : -1.0) * sqrt(abs(s))
                p.addLine(to: pt(x, y))
            }
        }
        p.closeSubpath()
        return p
    }
}

/// 1:1 移植 ui-design-lab/systems/pulse-desktop/web/upstream/pulse.js 的 bubblePath（body + 20×40 pointer 一体路径）。
struct UsageBubbleShape: Shape {
    var side: DockSide = .right
    var pointerCentre: CGFloat = 40.0

    func path(in rect: CGRect) -> Path {
        let width = Double(rect.width)
        let height = Double(rect.height)
        let r = 20.0
        let pw = 20.0
        let maxHalf = max(0.0, (height - 2.0 * r) / 2.0)
        let half = min(20.0, maxHalf)
        let isLeft = (side == .left)
        let x = isLeft ? pw : 0.0
        let w = max(r * 2.0, width - pw)
        let c = min(max(Double(pointerCentre), r + half), max(height - r - half, r + half))
        let base = isLeft ? x : (x + w)
        let tip = isLeft ? 0.0 : width
        let reach = tip - base
        let sweep = isLeft ? -half : half

        func pt(_ px: Double, _ py: Double) -> CGPoint {
            CGPoint(x: rect.minX + px, y: rect.minY + py)
        }

        func appendCorner(_ path: inout Path, cx: Double, cy: Double, start: Double) {
            for i in 0...48 {
                let a = start + (Double(i) / 48.0) * (Double.pi / 2.0)
                let cv = cos(a), sv = sin(a)
                let px = cx + r * (cv >= 0 ? 1.0 : -1.0) * sqrt(abs(cv))
                let py = cy + r * (sv >= 0 ? 1.0 : -1.0) * sqrt(abs(sv))
                path.addLine(to: pt(px, py))
            }
        }

        func appendPointer(_ path: inout Path) {
            guard half > 0.5 else { return }
            path.addLine(to: pt(base, c - sweep))
            path.addCurve(to: pt(tip, c),
                          control1: pt(base + reach * 0.24, c - sweep * 0.44),
                          control2: pt(base + reach * 0.55, c - sweep * 0.24))
            path.addCurve(to: pt(base, c + sweep),
                          control1: pt(base + reach * 0.55, c + sweep * 0.24),
                          control2: pt(base + reach * 0.24, c + sweep * 0.44))
        }

        // 单一连续闭合轮廓，避免浅色描边时指针根部出现内部接缝。
        var body = Path()
        body.move(to: pt(x + r, 0))
        body.addLine(to: pt(x + w - r, 0))
        appendCorner(&body, cx: x + w - r, cy: r, start: -Double.pi / 2.0)
        if !isLeft { appendPointer(&body) }
        appendCorner(&body, cx: x + w - r, cy: height - r, start: 0.0)
        appendCorner(&body, cx: x + r, cy: height - r, start: Double.pi / 2.0)
        if isLeft { appendPointer(&body) }
        appendCorner(&body, cx: x + r, cy: r, start: Double.pi)
        body.closeSubpath()
        return body
    }
}

/// 1:1 移植 ui-design-lab/systems/pulse-desktop/assets/openai.svg 公开品牌标志（白底单色）。
struct OpenAIBrandGlyph: View {
    var size: CGFloat = 16
    var tint: Color = PulseTokens.ink

    private static let svgImage: NSImage? = {
        let svg = """
        <svg fill="#FFFFFF" fill-rule="evenodd" height="64" viewBox="0 0 24 24" width="64" xmlns="http://www.w3.org/2000/svg"><path d="M9.205 8.658v-2.26c0-.19.072-.333.238-.428l4.543-2.616c.619-.357 1.356-.523 2.117-.523 2.854 0 4.662 2.212 4.662 4.566 0 .167 0 .357-.024.547l-4.71-2.759a.797.797 0 00-.856 0l-5.97 3.473zm10.609 8.8V12.06c0-.333-.143-.57-.429-.737l-5.97-3.473 1.95-1.118a.433.433 0 01.476 0l4.543 2.617c1.309.76 2.189 2.378 2.189 3.948 0 1.808-1.07 3.473-2.76 4.163zM7.802 12.703l-1.95-1.142c-.167-.095-.239-.238-.239-.428V5.899c0-2.545 1.95-4.472 4.591-4.472 1 0 1.927.333 2.712.928L8.23 5.067c-.285.166-.428.404-.428.737v6.898zM12 15.128l-2.795-1.57v-3.33L12 8.658l2.795 1.57v3.33L12 15.128zm1.796 7.23c-1 0-1.927-.332-2.712-.927l4.686-2.712c.285-.166.428-.404.428-.737v-6.898l1.974 1.142c.167.095.238.238.238.428v5.233c0 2.545-1.974 4.472-4.614 4.472zm-5.637-5.303l-4.544-2.617c-1.308-.761-2.188-2.378-2.188-3.948A4.482 4.482 0 014.21 6.327v5.423c0 .333.143.571.428.738l5.947 3.449-1.95 1.118a.432.432 0 01-.476 0zm-.262 3.9c-2.688 0-4.662-2.021-4.662-4.519 0-.19.024-.38.047-.57l4.686 2.71c.286.167.571.167.856 0l5.97-3.448v2.26c0 .19-.07.333-.237.428l-4.543 2.616c-.619.357-1.356.523-2.117.523zm5.899 2.83a5.947 5.947 0 005.827-4.756C22.287 18.339 24 15.84 24 13.296c0-1.665-.713-3.282-1.998-4.448.119-.5.19-.999.19-1.498 0-3.401-2.759-5.947-5.946-5.947-.642 0-1.26.095-1.88.31A5.962 5.962 0 0010.205 0a5.947 5.947 0 00-5.827 4.757C1.713 5.447 0 7.945 0 10.49c0 1.666.713 3.283 1.998 4.448-.119.5-.19 1-.19 1.499 0 3.401 2.759 5.946 5.946 5.946.642 0 1.26-.095 1.88-.309a5.96 5.96 0 004.162 1.713z"/></svg>
        """
        guard let data = svg.data(using: .utf8), let image = NSImage(data: data) else { return nil }
        image.isTemplate = true
        return image
    }()

    var body: some View {
        if let image = Self.svgImage {
            Image(nsImage: image)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "sparkles")
                .font(.system(size: size * 0.8))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

/// 还原 Antigravity 品牌图标（去除白底后的蓝底主调 + 左上绿、顶峰黄、右上珊瑚红，纯径向渐变避免各平台滤镜偏色）。
struct AntigravityBrandGlyph: View {
    var size: CGFloat = 16
    var muted: Bool = false

    private static let svgImage: NSImage? = {
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="64" height="64"><defs><linearGradient id="agBase" x1="12" y1="23" x2="12" y2="1" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#4A9BFF"/><stop offset="55%" stop-color="#2F80FF"/><stop offset="100%" stop-color="#4285F4"/></linearGradient><radialGradient id="agGreen" cx="6.2" cy="8.8" r="7.2" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#34A853" stop-opacity="0.95"/><stop offset="55%" stop-color="#34A853" stop-opacity="0.45"/><stop offset="100%" stop-color="#34A853" stop-opacity="0"/></radialGradient><radialGradient id="agYellow" cx="10.8" cy="2.0" r="6.0" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#FBBC05" stop-opacity="0.98"/><stop offset="52%" stop-color="#FBBC05" stop-opacity="0.45"/><stop offset="100%" stop-color="#FBBC05" stop-opacity="0"/></radialGradient><radialGradient id="agRed" cx="16.4" cy="5.0" r="6.2" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#EA4335" stop-opacity="0.96"/><stop offset="52%" stop-color="#EA4335" stop-opacity="0.42"/><stop offset="100%" stop-color="#EA4335" stop-opacity="0"/></radialGradient><radialGradient id="agBlueCore" cx="12.0" cy="16.5" r="10.2" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#358BFF" stop-opacity="0.88"/><stop offset="60%" stop-color="#358BFF" stop-opacity="0.35"/><stop offset="100%" stop-color="#358BFF" stop-opacity="0"/></radialGradient><clipPath id="agClip"><path d="M21.751 22.607c1.34 1.005 3.35.335 1.508-1.508C17.73 15.74 18.904 1 12.037 1 5.17 1 6.342 15.74.815 21.1c-2.01 2.009.167 2.511 1.507 1.506 5.192-3.517 4.857-9.714 9.715-9.714 4.857 0 4.522 6.197 9.714 9.715z"/></clipPath></defs><g clip-path="url(#agClip)"><rect x="-2" y="0" width="28" height="24" fill="url(#agBase)"/><rect x="-2" y="0" width="28" height="24" fill="url(#agGreen)"/><rect x="-2" y="0" width="28" height="24" fill="url(#agYellow)"/><rect x="-2" y="0" width="28" height="24" fill="url(#agRed)"/><rect x="-2" y="0" width="28" height="24" fill="url(#agBlueCore)"/></g></svg>
        """
        guard let data = svg.data(using: .utf8), let image = NSImage(data: data) else { return nil }
        return image
    }()

    var body: some View {
        if let image = Self.svgImage {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .opacity(muted ? 0.55 : 1.0)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "arrow.up.forward.circle")
                .font(.system(size: size * 0.8))
                .foregroundStyle(muted ? PulseTokens.muted : PulseTokens.green)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

/// 1:1 移植 ui-design-lab/systems/pulse-desktop/assets/grok.svg 公开品牌标志（白底单色）。
struct GrokBrandGlyph: View {
    var size: CGFloat = 16
    var tint: Color = PulseTokens.ink

    private static let svgImage: NSImage? = {
        let svg = """
        <svg fill="#FFFFFF" fill-rule="evenodd" height="64" viewBox="0 0 24 24" width="64" xmlns="http://www.w3.org/2000/svg"><path d="M9.27 15.29l7.978-5.897c.391-.29.95-.177 1.137.272.98 2.369.542 5.215-1.41 7.169-1.951 1.954-4.667 2.382-7.149 1.406l-2.711 1.257c3.889 2.661 8.611 2.003 11.562-.953 2.341-2.344 3.066-5.539 2.388-8.42l.006.007c-.983-4.232.242-5.924 2.75-9.383.06-.082.12-.164.179-.248l-3.301 3.305v-.01L9.267 15.292M7.623 16.723c-2.792-2.67-2.31-6.801.071-9.184 1.761-1.763 4.647-2.483 7.166-1.425l2.705-1.25a7.808 7.808 0 00-1.829-1A8.975 8.975 0 005.984 5.83c-2.533 2.536-3.33 6.436-1.962 9.764 1.022 2.487-.653 4.246-2.34 6.022-.599.63-1.199 1.259-1.682 1.925l7.62-6.815"/></svg>
        """
        guard let data = svg.data(using: .utf8), let image = NSImage(data: data) else { return nil }
        image.isTemplate = true
        return image
    }()

    var body: some View {
        if let image = Self.svgImage {
            Image(nsImage: image)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "circle.slash")
                .font(.system(size: size * 0.8))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

/// 1:1 移植 ui-design-lab/systems/pulse-desktop/assets/cursor.svg 公开品牌标志。
struct CursorBrandGlyph: View {
    var size: CGFloat = 16
    var tint: Color = PulseTokens.ink

    private static let svgImage: NSImage? = {
        let svg = """
        <svg fill="#FFFFFF" fill-rule="evenodd" height="64" viewBox="0 0 24 24" width="64" xmlns="http://www.w3.org/2000/svg"><path d="M22.106 5.68L12.5.135a.998.998 0 00-.998 0L1.893 5.68a.84.84 0 00-.419.726v11.186c0 .3.16.577.42.727l9.607 5.547a.999.999 0 00.998 0l9.608-5.547a.84.84 0 00.42-.727V6.407a.84.84 0 00-.42-.726zm-.603 1.176L12.228 22.92c-.063.108-.228.064-.228-.061V12.34a.59.59 0 00-.295-.51l-9.11-5.26c-.107-.062-.063-.228.062-.228h18.55c.264 0 .428.286.296.514z"/></svg>
        """
        guard let data = svg.data(using: .utf8), let image = NSImage(data: data) else { return nil }
        image.isTemplate = true
        return image
    }()

    var body: some View {
        if let image = Self.svgImage {
            Image(nsImage: image)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Text("C")
                .font(.system(size: size * 0.82, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

/// 1:1 移植 ui-design-lab/systems/pulse-desktop/assets/claude.svg 公开品牌标志。
struct ClaudeBrandGlyph: View {
    var size: CGFloat = 16
    var tint: Color = PulseTokens.ink

    private static let svgImage: NSImage? = {
        let svg = """
        <svg fill="#FFFFFF" fill-rule="evenodd" height="64" viewBox="0 0 24 24" width="64" xmlns="http://www.w3.org/2000/svg"><path d="M4.709 15.955l4.72-2.647.08-.23-.08-.128H9.2l-.79-.048-2.698-.073-2.339-.097-2.266-.122-.571-.121L0 11.784l.055-.352.48-.321.686.06 1.52.103 2.278.158 1.652.097 2.449.255h.389l.055-.157-.134-.098-.103-.097-2.358-1.596-2.552-1.688-1.336-.972-.724-.491-.364-.462-.158-1.008.656-.722.881.06.225.061.893.686 1.908 1.476 2.491 1.833.365.304.145-.103.019-.073-.164-.274-1.355-2.446-1.446-2.49-.644-1.032-.17-.619a2.97 2.97 0 01-.104-.729L6.283.134 6.696 0l.996.134.42.364.62 1.414 1.002 2.229 1.555 3.03.456.898.243.832.091.255h.158V9.01l.128-1.706.237-2.095.23-2.695.08-.76.376-.91.747-.492.584.28.48.685-.067.444-.286 1.851-.559 2.903-.364 1.942h.212l.243-.242.985-1.306 1.652-2.064.73-.82.85-.904.547-.431h1.033l.76 1.129-.34 1.166-1.064 1.347-.881 1.142-1.264 1.7-.79 1.36.073.11.188-.02 2.856-.606 1.543-.28 1.841-.315.833.388.091.395-.328.807-1.969.486-2.309.462-3.439.813-.042.03.049.061 1.549.146.662.036h1.622l3.02.225.79.522.474.638-.079.485-1.215.62-1.64-.389-3.829-.91-1.312-.329h-.182v.11l1.093 1.068 2.006 1.81 2.509 2.33.127.578-.322.455-.34-.049-2.205-1.657-.851-.747-1.926-1.62h-.128v.17l.444.649 2.345 3.521.122 1.08-.17.353-.608.213-.668-.122-1.374-1.925-1.415-2.167-1.143-1.943-.14.08-.674 7.254-.316.37-.729.28-.607-.461-.322-.747.322-1.476.389-1.924.315-1.53.286-1.9.17-.632-.012-.042-.14.018-1.434 1.967-2.18 2.945-1.726 1.845-.414.164-.717-.37.067-.662.401-.589 2.388-3.036 1.44-1.882.93-1.086-.006-.158h-.055L4.132 18.56l-1.13.146-.487-.456.061-.746.231-.243 1.908-1.312-.006.006z"/></svg>
        """
        guard let data = svg.data(using: .utf8), let image = NSImage(data: data) else { return nil }
        image.isTemplate = true
        return image
    }()

    var body: some View {
        if let image = Self.svgImage {
            Image(nsImage: image)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Text("A")
                .font(.system(size: size * 0.82, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

/// 1:1 移植 ui-design-lab/systems/pulse-desktop/assets/kimi.svg 公开品牌标志。
struct KimiBrandGlyph: View {
    var size: CGFloat = 16
    var tint: Color = PulseTokens.ink

    private static let svgImage: NSImage? = {
        let svg = """
        <svg fill="#FFFFFF" fill-rule="evenodd" height="64" viewBox="0 0 24 24" width="64" xmlns="http://www.w3.org/2000/svg"><path d="M11.065 11.199l7.257-7.2c.137-.136.06-.41-.116-.41H14.3a.164.164 0 00-.117.051l-7.82 7.756c-.122.12-.302.013-.302-.179V3.82c0-.127-.083-.23-.185-.23H3.186c-.103 0-.186.103-.186.23V19.77c0 .128.083.23.186.23h2.69c.103 0 .186-.102.186-.23v-3.25c0-.069.025-.135.069-.178l2.424-2.406a.158.158 0 01.205-.023l6.484 4.772a7.677 7.677 0 003.453 1.283c.108.012.2-.095.2-.23v-3.06c0-.117-.07-.212-.164-.227a5.028 5.028 0 01-2.027-.807l-5.613-4.064c-.117-.078-.132-.279-.028-.381z"/></svg>
        """
        guard let data = svg.data(using: .utf8), let image = NSImage(data: data) else { return nil }
        image.isTemplate = true
        return image
    }()

    var muted: Bool = false

    var body: some View {
        if let image = Self.svgImage {
            ZStack {
                Image(nsImage: image)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(tint)
                KimiBrandDot(size: size, muted: muted)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
        } else {
            Text("K")
                .font(.system(size: size * 0.82, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

struct PulseAppBrandGlyph: View {
    let appID: PulseAppID
    var size: CGFloat = 16
    var muted: Bool = false
    var inkColor: Color = PulseTokens.ink
    var mutedColor: Color = PulseTokens.muted
    var claudeTint: Color = PulseTokens.claude
    var showBacking: Bool = false
    var backingFill: Color = .clear
    var backingStroke: Color = .clear

    private var tint: Color { muted ? mutedColor : inkColor }

    @ViewBuilder
    private var glyphContent: some View {
        switch appID {
        case .codex:
            OpenAIBrandGlyph(size: size, tint: tint)
        case .cursor:
            CursorBrandGlyph(size: size, tint: tint)
        case .claude:
            ClaudeBrandGlyph(size: size, tint: muted ? mutedColor : claudeTint)
        case .grokBot:
            GrokBrandGlyph(size: size, tint: tint)
        case .kimi:
            KimiBrandGlyph(size: size, tint: tint, muted: muted)
        case .antigravity:
            AntigravityBrandGlyph(size: size, muted: muted)
        case .zcode:
            ZCodeBrandGlyph(size: size, muted: muted)
        case .doubaoWork:
            DoubaoBrandGlyph(size: size, muted: muted)
        case .workbuddy:
            WorkBuddyBrandGlyph(size: size, muted: muted)
        }
    }

    var body: some View {
        if showBacking && !muted {
            let badgeSize = size + 5.0
            ZStack {
                Circle()
                    .fill(backingFill)
                    .overlay(
                        Circle()
                            .stroke(backingStroke, lineWidth: 0.75)
                    )
                    .frame(width: badgeSize, height: badgeSize)
                glyphContent
                    .scaleEffect(0.84)
            }
            .frame(width: badgeSize, height: badgeSize)
        } else {
            glyphContent
        }
    }
}

/// 1:1 移植 ui-design-lab/systems/pulse-desktop/web/Icons.jsx 的 16×16 线性图标。
enum PulseIconName {
    case pin, close, star, check, attention, running, unavailable, dock
}

struct PulseVectorIcon: View {
    let name: PulseIconName
    var filled: Bool = false
    var size: CGFloat = 16

    var body: some View {
        Canvas { context, canvasSize in
            let sx = canvasSize.width / 16.0
            let sy = canvasSize.height / 16.0
            func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * sx, y: y * sy) }
            let strokeStyle = StrokeStyle(lineWidth: 1.6 * min(sx, sy), lineCap: .round, lineJoin: .round)

            switch name {
            case .close:
                var p = Path()
                p.move(to: pt(4, 4)); p.addLine(to: pt(12, 12))
                p.move(to: pt(12, 4)); p.addLine(to: pt(4, 12))
                context.stroke(p, with: .foreground, style: strokeStyle)

            case .pin:
                var body = Path()
                body.move(to: pt(6, 2))
                body.addLine(to: pt(12, 4))
                body.addLine(to: pt(10, 7))
                body.addLine(to: pt(11, 10))
                body.addLine(to: pt(8, 9))
                body.addLine(to: pt(5, 11))
                body.addLine(to: pt(4, 8))
                body.addLine(to: pt(7, 6))
                body.closeSubpath()
                if filled { context.fill(body, with: .foreground) }
                context.stroke(body, with: .foreground, style: strokeStyle)
                var stem = Path()
                stem.move(to: pt(5, 11)); stem.addLine(to: pt(2, 14))
                context.stroke(stem, with: .foreground, style: strokeStyle)

            case .star:
                var star = Path()
                star.move(to: pt(8, 2))
                star.addLine(to: pt(9.8, 5.6))
                star.addLine(to: pt(13.8, 6.2))
                star.addLine(to: pt(10.9, 9.0))
                star.addLine(to: pt(11.6, 13.0))
                star.addLine(to: pt(8.0, 11.1))
                star.addLine(to: pt(4.4, 13.0))
                star.addLine(to: pt(5.1, 9.0))
                star.addLine(to: pt(2.2, 6.2))
                star.addLine(to: pt(6.2, 5.6))
                star.closeSubpath()
                if filled { context.fill(star, with: .foreground) }
                context.stroke(star, with: .foreground, style: strokeStyle)

            case .check:
                var p = Path()
                p.move(to: pt(3.5, 8)); p.addLine(to: pt(6.5, 11)); p.addLine(to: pt(12.5, 5))
                context.stroke(p, with: .foreground, style: strokeStyle)

            case .attention:
                var p = Path()
                p.move(to: pt(8, 3)); p.addLine(to: pt(8, 9))
                p.move(to: pt(8, 12)); p.addLine(to: pt(8, 12.15))
                context.stroke(p, with: .foreground, style: strokeStyle)

            case .running:
                var arc = Path()
                arc.addArc(center: pt(8, 8), radius: 5 * min(sx, sy),
                           startAngle: .degrees(-90), endAngle: .degrees(180), clockwise: false)
                context.stroke(arc, with: .foreground, style: strokeStyle)
                var hand = Path()
                hand.move(to: pt(8, 5)); hand.addLine(to: pt(8, 8)); hand.addLine(to: pt(10, 9))
                context.stroke(hand, with: .foreground, style: strokeStyle)

            case .unavailable:
                var p = Path()
                p.move(to: pt(4, 8)); p.addLine(to: pt(12, 8))
                context.stroke(p, with: .foreground, style: strokeStyle)

            case .dock:
                let rect = CGRect(x: 2.5 * sx, y: 3.0 * sy, width: 11.0 * sx, height: 10.0 * sy)
                context.stroke(Path(roundedRect: rect, cornerRadius: 2 * min(sx, sy)), with: .foreground, style: strokeStyle)
                var div = Path()
                div.move(to: pt(10, 3)); div.addLine(to: pt(10, 13))
                context.stroke(div, with: .foreground, style: strokeStyle)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
