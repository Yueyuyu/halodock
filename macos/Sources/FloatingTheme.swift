import Foundation

struct FloatingRGBColor: Equatable, Hashable {
    let red: Double
    let green: Double
    let blue: Double

    static let defaultBlack = FloatingRGBColor(red: 0, green: 0, blue: 0)
    static let pureWhite = FloatingRGBColor(red: 1, green: 1, blue: 1)

    init(red: Double, green: Double, blue: Double) {
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
    }

    init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        if cleaned.count == 3 {
            cleaned = cleaned.map { "\($0)\($0)" }.joined()
        }
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }

    /// HSL -> sRGB（h: 0...360, s: 0...1, l: 0...1）
    init(h: Double, s: Double, l: Double) {
        let hue = ((h.truncatingRemainder(dividingBy: 360.0)) + 360.0).truncatingRemainder(dividingBy: 360.0)
        let sat = min(max(s, 0.0), 1.0)
        let lig = min(max(l, 0.0), 1.0)
        if sat <= 0.0001 {
            self.init(red: lig, green: lig, blue: lig)
            return
        }
        let c = (1.0 - abs(2.0 * lig - 1.0)) * sat
        let x = c * (1.0 - abs((hue / 60.0).truncatingRemainder(dividingBy: 2.0) - 1.0))
        let m = lig - c / 2.0
        let (r1, g1, b1): (Double, Double, Double)
        switch hue {
        case 0..<60: (r1, g1, b1) = (c, x, 0)
        case 60..<120: (r1, g1, b1) = (x, c, 0)
        case 120..<180: (r1, g1, b1) = (0, c, x)
        case 180..<240: (r1, g1, b1) = (0, x, c)
        case 240..<300: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        self.init(red: r1 + m, green: g1 + m, blue: b1 + m)
    }

    var hexString: String {
        let r = Int((red * 255.0).rounded())
        let g = Int((green * 255.0).rounded())
        let b = Int((blue * 255.0).rounded())
        return String(format: "#%02X%02X%02X", min(max(r, 0), 255), min(max(g, 0), 255), min(max(b, 0), 255))
    }

    /// sRGB -> HSL（h: 0...360, s: 0...1, l: 0...1）
    var hsl: (h: Double, s: Double, l: Double) {
        let maxC = max(red, max(green, blue))
        let minC = min(red, min(green, blue))
        let delta = maxC - minC
        let l = (maxC + minC) * 0.5
        if delta <= 0.0001 {
            return (0.0, 0.0, l)
        }
        let s = delta / (1.0 - abs(2.0 * l - 1.0))
        var h: Double
        if maxC == red {
            h = 60.0 * (((green - blue) / delta).truncatingRemainder(dividingBy: 6.0))
        } else if maxC == green {
            h = 60.0 * (((blue - red) / delta) + 2.0)
        } else {
            h = 60.0 * (((red - green) / delta) + 4.0)
        }
        if h < 0 { h += 360.0 }
        return (h, min(max(s, 0.0), 1.0), min(max(l, 0.0), 1.0))
    }

    /// WCAG 2.1 sRGB 相对亮度（0.0 = 纯黑，1.0 = 纯白）。
    var relativeLuminance: Double {
        func linearize(_ c: Double) -> Double {
            c <= 0.03928 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(red) + 0.7152 * linearize(green) + 0.0722 * linearize(blue)
    }

    /// WCAG 2.1 对比度（1.0 ... 21.0）。
    func contrastRatio(with other: FloatingRGBColor) -> Double {
        let l1 = max(relativeLuminance, other.relativeLuminance)
        let l2 = min(relativeLuminance, other.relativeLuminance)
        return (l1 + 0.05) / (l2 + 0.05)
    }

    func mixed(with other: FloatingRGBColor, amount t: Double) -> FloatingRGBColor {
        let w = min(max(t, 0.0), 1.0)
        return FloatingRGBColor(
            red: red + (other.red - red) * w,
            green: green + (other.green - green) * w,
            blue: blue + (other.blue - blue) * w
        )
    }

    static func hueDistance(_ h1: Double, _ h2: Double) -> Double {
        let d = abs(h1 - h2).truncatingRemainder(dividingBy: 360.0)
        return min(d, 360.0 - d)
    }

    static func rgbDistance(_ a: FloatingRGBColor, _ b: FloatingRGBColor) -> Double {
        let dr = a.red - b.red
        let dg = a.green - b.green
        let db = a.blue - b.blue
        return sqrt(dr * dr + dg * dg + db * db)
    }

    /// 选用黑白中对比度更高的一侧，避免中灰底上的小字落在低对比区。
    var isLightSurface: Bool {
        contrastRatio(with: .defaultBlack) >= contrastRatio(with: .pureWhite)
    }

    static func normalizedHex(_ raw: String?) -> String {
        guard let raw, let parsed = FloatingRGBColor(hex: raw) else {
            return defaultBlack.hexString
        }
        return parsed.hexString
    }
}

/// 方案 A 四层自适应色彩引擎（纯 Foundation 可单测，与 Windows 渲染层同公式）：
/// 1) 实时 WCAG 对比度求解（ink 与 muted >= 4.5:1、动态轨道阶梯）
/// 2) 语义优先 + 撞色自动避让（仅在底色高彩度且色相冲突时平滑避让，经典黑白与常见暗/亮色保持原语义色）
/// 3) 彩色品牌标智能托底检测（仅当该品牌主色与当前底色对比不足或同色相碰撞时激活轻柔对比圆托）
struct AdaptiveFloatingPalette: Equatable {
    let surface: FloatingRGBColor
    let isLight: Bool
    let ink: FloatingRGBColor
    let muted: FloatingRGBColor
    let green: FloatingRGBColor
    let amber: FloatingRGBColor
    let red: FloatingRGBColor
    let spent: FloatingRGBColor
    let proxyCyan: FloatingRGBColor
    let filteredTeal: FloatingRGBColor
    let claudeBrand: FloatingRGBColor
    let track: FloatingRGBColor
    let innerTrack: FloatingRGBColor
    let divider: FloatingRGBColor
    let line: FloatingRGBColor
    let subtleFill: FloatingRGBColor
    let subtleStroke: FloatingRGBColor
    let actionButtonBg: FloatingRGBColor
    let grabMark: FloatingRGBColor
    let outline: FloatingRGBColor
    let brandBackingFill: FloatingRGBColor
    let brandBackingStroke: FloatingRGBColor

    let avoidedGreenCollision: Bool
    let avoidedAmberCollision: Bool
    let avoidedRedCollision: Bool

    var hasAnyCollisionAdaptation: Bool {
        avoidedGreenCollision || avoidedAmberCollision || avoidedRedCollision
    }

    init(surface: FloatingRGBColor) {
        self.surface = surface
        let light = surface.isLightSurface
        self.isLight = light
        let bgHSL = surface.hsl

        // 第 1 层：主字色与次级字色实时 WCAG 求解
        let darkInkBase = FloatingRGBColor(red: 17.0 / 255.0, green: 24.0 / 255.0, blue: 39.0 / 255.0)
        let lightInkBase = FloatingRGBColor.pureWhite
        let chosenInk: FloatingRGBColor
        if light {
            let tinted = darkInkBase.mixed(with: FloatingRGBColor(h: bgHSL.h, s: min(bgHSL.s, 0.35), l: 0.08), amount: bgHSL.s > 0.12 ? 0.25 : 0.0)
            chosenInk = surface.contrastRatio(with: tinted) >= 7.0 ? tinted : FloatingRGBColor.defaultBlack
        } else {
            chosenInk = lightInkBase
        }
        self.ink = chosenInk

        // 次级字色：保证在纯黑/纯白与任意中间亮度彩色底上均 >= 4.5:1
        if surface == .defaultBlack {
            self.muted = FloatingRGBColor(red: 160.0 / 255.0, green: 160.0 / 255.0, blue: 160.0 / 255.0)
        } else if surface.hexString == "#F8FAFC" || surface.hexString == "#FFFFFF" {
            self.muted = FloatingRGBColor(red: 90.0 / 255.0, green: 100.0 / 255.0, blue: 114.0 / 255.0)
        } else {
            self.muted = Self.solveMixedMuted(bg: surface, ink: chosenInk, minContrast: 4.5)
        }

        // 动态轨道与分隔线：沿底色明度方向阶梯偏移，避免纯黑叠加在红/蓝底上发脏
        let toward: FloatingRGBColor = light ? FloatingRGBColor(red: 15.0 / 255.0, green: 23.0 / 255.0, blue: 42.0 / 255.0) : FloatingRGBColor.pureWhite
        let trackWeight = light ? 0.15 : (bgHSL.l < 0.05 ? 0.17 : 0.22)
        let innerTrackWeight = light ? 0.11 : (bgHSL.l < 0.05 ? 0.14 : 0.17)
        self.track = surface.mixed(with: toward, amount: trackWeight)
        self.innerTrack = surface.mixed(with: toward, amount: innerTrackWeight)
        self.divider = surface.mixed(with: toward, amount: light ? 0.16 : 0.18)
        self.line = surface.mixed(with: toward, amount: light ? 0.13 : 0.18)
        self.subtleFill = surface.mixed(with: toward, amount: light ? 0.075 : 0.10)
        self.subtleStroke = surface.mixed(with: toward, amount: light ? 0.15 : 0.16)
        self.actionButtonBg = surface.mixed(with: toward, amount: light ? 0.09 : 0.14)
        self.grabMark = surface.mixed(with: toward, amount: light ? 0.28 : 0.36)
        self.outline = surface.mixed(with: toward, amount: light ? 0.16 : 0.14)

        // 彩色品牌标智能圆托（仅在撞色时启用）：提供克制但清晰的高对比隔离底
        self.brandBackingFill = light
            ? FloatingRGBColor(red: 17.0 / 255.0, green: 24.0 / 255.0, blue: 39.0 / 255.0).mixed(with: surface, amount: 0.12)
            : FloatingRGBColor.pureWhite.mixed(with: surface, amount: 0.08)
        self.brandBackingStroke = surface.mixed(with: toward, amount: light ? 0.22 : 0.26)

        // 第 2 层：语义优先 + 同色相撞色避让 + WCAG 对比度求解
        let canonGreen = light
            ? FloatingRGBColor(red: 5.0 / 255.0, green: 150.0 / 255.0, blue: 105.0 / 255.0)   // #059669
            : FloatingRGBColor(red: 0.0, green: 0.90, blue: 0.55)                           // #00E68C
        let canonAmber = light
            ? FloatingRGBColor(red: 194.0 / 255.0, green: 103.0 / 255.0, blue: 4.0 / 255.0) // #C26704
            : FloatingRGBColor(red: 1.0, green: 0.76, blue: 0.15)                           // #FFC226
        let canonRed = light
            ? FloatingRGBColor(red: 220.0 / 255.0, green: 38.0 / 255.0, blue: 38.0 / 255.0) // #DC2626
            : FloatingRGBColor(red: 1.0, green: 0.31, blue: 0.26)                           // #FF4F42
        let canonSpent = light
            ? FloatingRGBColor(red: 185.0 / 255.0, green: 28.0 / 255.0, blue: 28.0 / 255.0) // #B91C1C
            : FloatingRGBColor(red: 0.92, green: 0.18, blue: 0.22)
        let canonCyan = light
            ? FloatingRGBColor(red: 2.0 / 255.0, green: 132.0 / 255.0, blue: 199.0 / 255.0) // #0284C7
            : FloatingRGBColor(red: 56.0 / 255.0, green: 189.0 / 255.0, blue: 248.0 / 255.0)// #38BDF8
        let canonTeal = light
            ? FloatingRGBColor(red: 13.0 / 255.0, green: 148.0 / 255.0, blue: 136.0 / 255.0)// #0D9488
            : FloatingRGBColor(red: 94.0 / 255.0, green: 214.0 / 255.0, blue: 185.0 / 255.0)
        let canonClaude = light
            ? FloatingRGBColor(red: 200.0 / 255.0, green: 90.0 / 255.0, blue: 63.0 / 255.0)  // #C85A3F
            : FloatingRGBColor(red: 224.0 / 255.0, green: 122.0 / 255.0, blue: 95.0 / 255.0)// #E07A5F

        // 绿色撞色避让（例如用户自选鲜绿/森林绿/薄荷绿底色 -> 避让为高对比冰蓝/青白或深钴蓝）
        let greenFallback = light
            ? FloatingRGBColor(red: 3.0 / 255.0, green: 105.0 / 255.0, blue: 161.0 / 255.0)  // #0369A1
            : FloatingRGBColor(red: 125.0 / 255.0, green: 211.0 / 255.0, blue: 252.0 / 255.0)// #7DD3FC
        let resolvedGreen = Self.resolveSemantic(
            bg: surface, base: canonGreen, fallback: greenFallback,
            hueMargin: 38.0, minContrast: 4.5, preferDark: light
        )
        self.green = resolvedGreen.color
        self.avoidedGreenCollision = resolvedGreen.shifted

        // 黄色/琥珀撞色避让（例如明黄/琥珀/暖橙底色 -> 避让为高对比靛紫/深紫蓝）
        let amberFallback = light
            ? FloatingRGBColor(red: 79.0 / 255.0, green: 70.0 / 255.0, blue: 229.0 / 255.0)  // #4F46E5
            : FloatingRGBColor(red: 165.0 / 255.0, green: 180.0 / 255.0, blue: 252.0 / 255.0)// #A5B4FC
        let resolvedAmber = Self.resolveSemantic(
            bg: surface, base: canonAmber, fallback: amberFallback,
            hueMargin: 40.0, minContrast: 4.5, preferDark: light
        )
        self.amber = resolvedAmber.color
        self.avoidedAmberCollision = resolvedAmber.shifted

        // 红色撞色避让（例如鲜红/珊瑚红底色 -> 避让为高对比明金或深绛紫）
        let redFallback = light
            ? FloatingRGBColor(red: 88.0 / 255.0, green: 28.0 / 255.0, blue: 135.0 / 255.0)  // #581C87
            : FloatingRGBColor(red: 254.0 / 255.0, green: 240.0 / 255.0, blue: 138.0 / 255.0)// #FEF08A
        let resolvedRed = Self.resolveSemantic(
            bg: surface, base: canonRed, fallback: redFallback,
            hueMargin: 36.0, minContrast: 4.5, preferDark: light
        )
        self.red = resolvedRed.color
        self.avoidedRedCollision = resolvedRed.shifted

        let resolvedSpent = Self.resolveSemantic(
            bg: surface, base: canonSpent, fallback: redFallback,
            hueMargin: 36.0, minContrast: 4.5, preferDark: light
        )
        self.spent = resolvedSpent.color

        // 代理青撞色避让（鲜蓝/天蓝底 -> 避让为高对比翠绿/薄荷白）
        let cyanFallback = light
            ? FloatingRGBColor(red: 6.0 / 255.0, green: 95.0 / 255.0, blue: 70.0 / 255.0)
            : FloatingRGBColor(red: 110.0 / 255.0, green: 231.0 / 255.0, blue: 183.0 / 255.0)
        self.proxyCyan = Self.resolveSemantic(
            bg: surface, base: canonCyan, fallback: cyanFallback,
            hueMargin: 36.0, minContrast: 3.8, preferDark: light
        ).color

        // 过滤青绿撞色避让
        self.filteredTeal = Self.resolveSemantic(
            bg: surface, base: canonTeal, fallback: greenFallback,
            hueMargin: 36.0, minContrast: 3.8, preferDark: light
        ).color

        // Claude 标志暖陶土色（若与底色撞色由圆托承托则保留原色，否则按底色做可读性校准）
        let claudeCanon = FloatingRGBColor(red: 224.0 / 255.0, green: 122.0 / 255.0, blue: 95.0 / 255.0)
        let claudeCollides = surface.contrastRatio(with: claudeCanon) < 2.2
            || (bgHSL.s >= 0.26 && FloatingRGBColor.hueDistance(bgHSL.h, claudeCanon.hsl.h) < 38.0 && surface.contrastRatio(with: claudeCanon) < 3.4)
        self.claudeBrand = claudeCollides
            ? claudeCanon
            : Self.solveReadableLightness(bg: surface, base: canonClaude, minContrast: 3.4, preferDark: light)
    }

    /// 检测彩色品牌标是否与当前底色撞色，撞色时由视图自动启用轻柔对比圆托（纯黑/白底常规标保持清爽零框）。
    func needsBrandBacking(for appID: PulseAppID) -> Bool {
        let anchor: FloatingRGBColor
        switch appID {
        case .antigravity:
            anchor = FloatingRGBColor(red: 47.0 / 255.0, green: 128.0 / 255.0, blue: 255.0 / 255.0) // #2F80FF
        case .claude:
            anchor = FloatingRGBColor(red: 224.0 / 255.0, green: 122.0 / 255.0, blue: 95.0 / 255.0) // #E07A5F
        case .workbuddy:
            anchor = FloatingRGBColor(red: 8.0 / 255.0, green: 200.0 / 255.0, blue: 151.0 / 255.0) // #08C897
        case .doubaoWork:
            anchor = FloatingRGBColor(red: 59.0 / 255.0, green: 108.0 / 255.0, blue: 246.0 / 255.0)
        case .zcode:
            // ZCode 是深灰圆角块(#262626)+浅白边，仅在相近深中灰底上需要托底
            let zTile = FloatingRGBColor(red: 38.0 / 255.0, green: 38.0 / 255.0, blue: 38.0 / 255.0)
            let c = surface.contrastRatio(with: zTile)
            return surface != .defaultBlack && c < 1.35
        case .codex, .cursor, .grokBot, .kimi:
            // 单色矢量标已 100% 跟随 theme.ink，对比度恒 >= 7:1，无需底托
            return false
        }

        let contrast = surface.contrastRatio(with: anchor)
        if contrast < 2.2 { return true }
        let bgHSL = surface.hsl
        let anHSL = anchor.hsl
        if bgHSL.s >= 0.26 && FloatingRGBColor.hueDistance(bgHSL.h, anHSL.h) < 38.0 && contrast < 3.4 {
            return true
        }
        return false
    }

    // MARK: - Contrast & Hue-Collision Solvers

    private static func solveMixedMuted(bg: FloatingRGBColor, ink: FloatingRGBColor, minContrast: Double) -> FloatingRGBColor {
        // 默认取 0.62 混合比，若不足 minContrast 则二分提高比例
        let baseMix = bg.mixed(with: ink, amount: 0.64)
        if bg.contrastRatio(with: baseMix) >= minContrast {
            return baseMix
        }
        var lo = 0.64
        var hi = 1.0
        for _ in 0..<12 {
            let mid = (lo + hi) * 0.5
            let cand = bg.mixed(with: ink, amount: mid)
            if bg.contrastRatio(with: cand) >= minContrast {
                hi = mid
            } else {
                lo = mid
            }
        }
        return bg.mixed(with: ink, amount: hi)
    }

    private static func resolveSemantic(
        bg: FloatingRGBColor,
        base: FloatingRGBColor,
        fallback: FloatingRGBColor,
        hueMargin: Double,
        minContrast: Double,
        preferDark: Bool
    ) -> (color: FloatingRGBColor, shifted: Bool) {
        let bgHSL = bg.hsl
        let baseHSL = base.hsl
        let hueDiff = FloatingRGBColor.hueDistance(bgHSL.h, baseHSL.h)
        let baseContrast = bg.contrastRatio(with: base)
        let rgbDist = FloatingRGBColor.rgbDistance(bg, base)

        let collides = bgHSL.s >= 0.26
            && bgHSL.l > 0.06 && bgHSL.l < 0.94
            && hueDiff < hueMargin
            && (baseContrast < 4.5 || rgbDist < 0.36)

        if collides {
            let solvedFallback = solveReadableLightness(bg: bg, base: fallback, minContrast: max(minContrast, 4.2), preferDark: preferDark)
            return (solvedFallback, true)
        }
        let solvedBase = solveReadableLightness(bg: bg, base: base, minContrast: minContrast, preferDark: preferDark)
        return (solvedBase, false)
    }

    static func solveReadableLightness(
        bg: FloatingRGBColor,
        base: FloatingRGBColor,
        minContrast: Double,
        preferDark: Bool
    ) -> FloatingRGBColor {
        if bg.contrastRatio(with: base) >= minContrast {
            return base
        }
        let hsl = base.hsl

        func search(pushDark: Bool) -> FloatingRGBColor {
            var lo = pushDark ? 0.06 : hsl.l
            var hi = pushDark ? hsl.l : 0.96
            var best = FloatingRGBColor(h: hsl.h, s: hsl.s, l: pushDark ? 0.06 : 0.96)
            for _ in 0..<14 {
                let mid = (lo + hi) * 0.5
                let cand = FloatingRGBColor(h: hsl.h, s: hsl.s, l: mid)
                if bg.contrastRatio(with: cand) >= minContrast {
                    best = cand
                    if pushDark { lo = mid } else { hi = mid }
                } else {
                    if pushDark { hi = mid } else { lo = mid }
                }
            }
            return best
        }

        let primary = search(pushDark: preferDark)
        if bg.contrastRatio(with: primary) >= minContrast {
            return primary
        }
        let alternate = search(pushDark: !preferDark)
        let bestHSL = bg.contrastRatio(with: primary) >= bg.contrastRatio(with: alternate) ? primary : alternate
        if bg.contrastRatio(with: bestHSL) >= minContrast {
            return bestHSL
        }
        // 极端中间亮度彩底兜底：向纯黑/纯白柔化靠近至满足对比度
        let extremeTarget = preferDark ? FloatingRGBColor.defaultBlack : FloatingRGBColor.pureWhite
        var lo = 0.0
        var hi = 1.0
        for _ in 0..<12 {
            let mid = (lo + hi) * 0.5
            let cand = bestHSL.mixed(with: extremeTarget, amount: mid)
            if bg.contrastRatio(with: cand) >= minContrast {
                hi = mid
            } else {
                lo = mid
            }
        }
        let blended = bestHSL.mixed(with: extremeTarget, amount: hi)
        return bg.contrastRatio(with: blended) >= bg.contrastRatio(with: bestHSL) ? blended : bestHSL
    }
}

/// 控制中心面板级 4 层自适应色板（纯 Foundation 可单测，与 Windows ControlCenterHtml 同公式）：
/// 从任意自定义底色（例如跟随浮窗底色）衍生出 4 级建筑层级（sidebarBg / windowBg / cardBg / cardElevatedBg），
/// 并以真实卡片底色 cardBg 为基准进行 WCAG 对比度与撞色避让求解，保证文字、进度条与品牌图标在任意底色上和谐可读。
struct AdaptiveControlCenterColors: Equatable {
    let isLight: Bool
    let windowBg: FloatingRGBColor
    let sidebarBg: FloatingRGBColor
    let cardBg: FloatingRGBColor
    let cardElevatedBg: FloatingRGBColor
    let subtleFill: FloatingRGBColor
    let ghostFill: FloatingRGBColor
    let ghostPressedFill: FloatingRGBColor
    let border: FloatingRGBColor
    let borderStrong: FloatingRGBColor
    let inkPrimary: FloatingRGBColor
    let inkSecondary: FloatingRGBColor
    let inkMuted: FloatingRGBColor
    let accentBlue: FloatingRGBColor
    let green: FloatingRGBColor
    let amber: FloatingRGBColor
    let red: FloatingRGBColor
    let cyan: FloatingRGBColor
    let accentButtonBg: FloatingRGBColor
    let accentButtonFg: FloatingRGBColor
    let ringTrack: FloatingRGBColor
    let ringInnerTrack: FloatingRGBColor
    let brandInk: FloatingRGBColor
    let claudeBrand: FloatingRGBColor
    let planBadgeBg: FloatingRGBColor
    let planBadgeFg: FloatingRGBColor
    let brandBackingFill: FloatingRGBColor
    let brandBackingStroke: FloatingRGBColor
    let cardPalette: AdaptiveFloatingPalette

    init(baseSurface: FloatingRGBColor) {
        let hex = baseSurface.hexString
        let light = baseSurface.isLightSurface
        self.isLight = light

        let wBg: FloatingRGBColor
        let sBg: FloatingRGBColor
        let cBg: FloatingRGBColor
        let ceBg: FloatingRGBColor

        if hex == "#000000" {
            // 纯黑浮窗 → 经典深曜控制中心层级
            wBg = FloatingRGBColor(red: 11.0 / 255.0, green: 13.0 / 255.0, blue: 17.0 / 255.0)
            sBg = FloatingRGBColor(red: 15.0 / 255.0, green: 18.0 / 255.0, blue: 24.0 / 255.0)
            cBg = FloatingRGBColor(red: 20.0 / 255.0, green: 24.0 / 255.0, blue: 31.0 / 255.0)
            ceBg = FloatingRGBColor(red: 26.0 / 255.0, green: 31.0 / 255.0, blue: 40.0 / 255.0)
        } else if hex == "#F8FAFC" || hex == "#FFFFFF" {
            // 极简白浮窗 → 经典清爽瓷白控制中心层级
            wBg = FloatingRGBColor(red: 244.0 / 255.0, green: 246.0 / 255.0, blue: 249.0 / 255.0)
            sBg = FloatingRGBColor(red: 235.0 / 255.0, green: 239.0 / 255.0, blue: 245.0 / 255.0)
            cBg = FloatingRGBColor.pureWhite
            ceBg = FloatingRGBColor(red: 241.0 / 255.0, green: 244.0 / 255.0, blue: 249.0 / 255.0)
        } else if light {
            // 浅色/高明度自定义色：适度柔化高饱和荧光，保留鲜明色相特征并构建三层浅纸质感
            let hsl = baseSurface.hsl
            let tameSat = min(hsl.s, 0.55)
            let tameLig = max(hsl.l, 0.84)
            wBg = hsl.s > 0.60 ? FloatingRGBColor(h: hsl.h, s: tameSat, l: tameLig) : baseSurface
            let darkAnchor = FloatingRGBColor(red: 17.0 / 255.0, green: 24.0 / 255.0, blue: 39.0 / 255.0)
            sBg = wBg.mixed(with: darkAnchor, amount: 0.055)
            cBg = wBg.mixed(with: FloatingRGBColor.pureWhite, amount: 0.68)
            ceBg = cBg.mixed(with: wBg, amount: 0.45)
        } else {
            // 深色/中深自定义色：在深沉画布上构建清晰卡片分层（如深海蓝、暗夜紫、松石墨、自定义酒红/靛蓝）
            let hsl = baseSurface.hsl
            let tameSat = min(hsl.s, 0.58)
            let tameLig = min(max(hsl.l, 0.07), 0.16)
            wBg = (hsl.s > 0.62 || hsl.l > 0.22) ? FloatingRGBColor(h: hsl.h, s: tameSat, l: tameLig) : baseSurface
            sBg = wBg.mixed(with: FloatingRGBColor.defaultBlack, amount: 0.22)
            cBg = wBg.mixed(with: FloatingRGBColor.pureWhite, amount: 0.065)
            ceBg = wBg.mixed(with: FloatingRGBColor.pureWhite, amount: 0.115)
        }

        self.windowBg = wBg
        self.sidebarBg = sBg
        self.cardBg = cBg
        self.cardElevatedBg = ceBg

        // 以卡片底色 cBg 为基准运行四层对比度与撞色避让引擎
        let cp = AdaptiveFloatingPalette(surface: cBg)
        self.cardPalette = cp

        let toward = light ? FloatingRGBColor(red: 17.0 / 255.0, green: 24.0 / 255.0, blue: 39.0 / 255.0) : FloatingRGBColor.pureWhite
        self.subtleFill = cBg.mixed(with: toward, amount: light ? 0.055 : 0.075)
        self.ghostFill = cBg.mixed(with: toward, amount: light ? 0.05 : 0.075)
        self.ghostPressedFill = cBg.mixed(with: toward, amount: light ? 0.10 : 0.14)
        self.border = wBg.mixed(with: toward, amount: light ? 0.11 : 0.10)
        self.borderStrong = wBg.mixed(with: toward, amount: light ? 0.18 : 0.17)

        self.inkPrimary = cp.ink
        self.inkSecondary = cBg.mixed(with: cp.ink, amount: light ? 0.72 : 0.70)
        self.inkMuted = cp.muted
        self.brandInk = cp.ink
        self.ringTrack = cp.track
        self.ringInnerTrack = cp.innerTrack
        self.brandBackingFill = cp.brandBackingFill
        self.brandBackingStroke = cp.brandBackingStroke

        self.green = cp.green
        self.amber = cp.amber
        self.red = cp.red
        self.cyan = cp.proxyCyan
        self.claudeBrand = cp.claudeBrand

        let canonBlue = light
            ? FloatingRGBColor(red: 37.0 / 255.0, green: 99.0 / 255.0, blue: 235.0 / 255.0)
            : FloatingRGBColor(red: 59.0 / 255.0, green: 130.0 / 255.0, blue: 246.0 / 255.0)
        self.accentBlue = AdaptiveFloatingPalette.solveReadableLightness(bg: cBg, base: canonBlue, minContrast: 3.6, preferDark: light)

        self.accentButtonBg = cp.green
        self.accentButtonFg = cp.green.contrastRatio(with: FloatingRGBColor.pureWhite) >= cp.green.contrastRatio(with: FloatingRGBColor.defaultBlack)
            ? FloatingRGBColor.pureWhite
            : FloatingRGBColor.defaultBlack

        self.planBadgeBg = light
            ? FloatingRGBColor(red: 24.0 / 255.0, green: 28.0 / 255.0, blue: 36.0 / 255.0)
            : cBg.mixed(with: FloatingRGBColor.pureWhite, amount: 0.16)
        self.planBadgeFg = FloatingRGBColor.pureWhite
    }

    func needsBrandBacking(for appID: PulseAppID) -> Bool {
        cardPalette.needsBrandBacking(for: appID)
    }
}

struct FloatingColorPreset: Identifiable, Equatable {
    let id: String
    let name: String
    let hex: String

    var rgb: FloatingRGBColor {
        FloatingRGBColor(hex: hex) ?? .defaultBlack
    }

    static let all: [FloatingColorPreset] = [
        FloatingColorPreset(id: "obsidian", name: "纯黑", hex: "#000000"),
        FloatingColorPreset(id: "porcelain", name: "极简白", hex: "#F8FAFC"),
        FloatingColorPreset(id: "midnight", name: "深海蓝", hex: "#0F172A"),
        FloatingColorPreset(id: "plum", name: "暗夜紫", hex: "#1A132B"),
        FloatingColorPreset(id: "pine", name: "松石墨", hex: "#0B1F1A"),
        FloatingColorPreset(id: "cream", name: "暖奶白", hex: "#FAF6F0"),
    ]
}

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

extension FloatingRGBColor {
    var swiftUIColor: Color {
        Color(red: red, green: green, blue: blue)
    }
}

struct FloatingSurfaceTheme: Equatable {
    let rgb: FloatingRGBColor
    let adaptive: AdaptiveFloatingPalette
    let isLight: Bool

    static let defaultDark = FloatingSurfaceTheme(rgb: .defaultBlack)

    init(rgb: FloatingRGBColor) {
        self.rgb = rgb
        self.adaptive = AdaptiveFloatingPalette(surface: rgb)
        self.isLight = adaptive.isLight
    }

    init(hex: String?) {
        self.init(rgb: FloatingRGBColor(hex: hex ?? "") ?? .defaultBlack)
    }

    var colorScheme: ColorScheme { isLight ? .light : .dark }
    var nsAppearanceName: NSAppearance.Name { isLight ? .aqua : .darkAqua }

    var surface: Color { adaptive.surface.swiftUIColor }
    var ink: Color { adaptive.ink.swiftUIColor }
    var muted: Color { adaptive.muted.swiftUIColor }
    var line: Color { adaptive.line.swiftUIColor }
    var divider: Color { adaptive.divider.swiftUIColor }
    var track: Color { adaptive.track.swiftUIColor }
    var innerTrack: Color { adaptive.innerTrack.swiftUIColor }
    var subtleFill: Color { adaptive.subtleFill.swiftUIColor }
    var subtleStroke: Color { adaptive.subtleStroke.swiftUIColor }
    var actionButtonBg: Color { adaptive.actionButtonBg.swiftUIColor }
    var grabMark: Color { adaptive.grabMark.swiftUIColor }
    var outline: Color { adaptive.outline.swiftUIColor }
    var needsOutline: Bool { isLight || rgb != .defaultBlack }

    var green: Color { adaptive.green.swiftUIColor }
    var amber: Color { adaptive.amber.swiftUIColor }
    var red: Color { adaptive.red.swiftUIColor }
    var spent: Color { adaptive.spent.swiftUIColor }
    var proxyCyan: Color { adaptive.proxyCyan.swiftUIColor }
    var filteredTeal: Color { adaptive.filteredTeal.swiftUIColor }
    var claudeBrand: Color { adaptive.claudeBrand.swiftUIColor }

    var brandBackingFill: Color { adaptive.brandBackingFill.swiftUIColor }
    var brandBackingStroke: Color { adaptive.brandBackingStroke.swiftUIColor }

    func needsBrandBacking(for appID: PulseAppID) -> Bool {
        adaptive.needsBrandBacking(for: appID)
    }

    func color(for tone: PulseQuotaTone) -> Color {
        switch tone {
        case .healthy: return green
        case .caution: return amber
        case .critical: return red
        case .spent: return spent
        case .unknown: return muted
        }
    }

    func color(for status: LayerHealthStatus) -> Color {
        switch status {
        case .healthy: return green
        case .degraded: return amber
        case .failed: return red
        case .filtered: return filteredTeal
        case .inactive, .probing: return muted
        }
    }

    func color(for severity: NetworkIncidentSeverity) -> Color {
        switch severity {
        case .critical: return red
        case .warning: return amber
        case .recovered: return green
        case .info: return proxyCyan
        }
    }

    static func hexFromSwiftUIColor(_ color: Color) -> String? {
        let ns = NSColor(color)
        guard let srgb = ns.usingColorSpace(.sRGB) ?? ns.usingColorSpace(.deviceRGB) else { return nil }
        return FloatingRGBColor(
            red: Double(srgb.redComponent),
            green: Double(srgb.greenComponent),
            blue: Double(srgb.blueComponent)
        ).hexString
    }
}

private struct FloatingThemeEnvironmentKey: EnvironmentKey {
    static let defaultValue = FloatingSurfaceTheme.defaultDark
}

extension EnvironmentValues {
    var floatingTheme: FloatingSurfaceTheme {
        get { self[FloatingThemeEnvironmentKey.self] }
        set { self[FloatingThemeEnvironmentKey.self] = newValue }
    }
}
#endif
