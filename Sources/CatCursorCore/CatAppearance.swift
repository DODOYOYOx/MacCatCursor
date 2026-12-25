import Foundation

/// Pure RGBA tuple so `CatCursorCore` remains lightweight and `Sendable`.
public struct CatRGBA: Sendable, Equatable {
    public let r: Double
    public let g: Double
    public let b: Double
    public let a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }
}

/// Eye rendering style so Obsidian keeps a clean luminous amber orb/ring without cluttered pupils,
/// while lighter coats preserve crisp pupils and expressive eyelid lines.
public enum CatEyeStyle: String, Sendable, Equatable {
    case pupilWithEyelid
    case cleanAmberOrb
}

/// Four original matte sticker cat color palettes selectable from the menu bar.
public enum CatPaletteID: String, CaseIterable, Identifiable, Sendable, Equatable {
    case obsidian
    case apricotCream
    case calicoRagdoll
    case smokyBlue

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .obsidian:
            return "曜石黑"
        case .apricotCream:
            return "暖橘虎斑"
        case .calicoRagdoll:
            return "三花布偶"
        case .smokyBlue:
            return "烟灰蓝猫"
        }
    }

    /// Unified warm-white die-cut sticker border (`#F6F6F3`).
    public static let warmStickerWhite = CatRGBA(r: 246.0 / 255.0, g: 246.0 / 255.0, b: 243.0 / 255.0, a: 1.0)

    public var colors: CatColorPalette {
        switch self {
        case .obsidian:
            return CatColorPalette(
                baseCoat: CatRGBA(r: 9.0 / 255.0, g: 9.0 / 255.0, b: 11.0 / 255.0),       // #09090B pure matte carbon black
                bellyHighlight: CatRGBA(r: 15.0 / 255.0, g: 15.0 / 255.0, b: 18.0 / 255.0), // #0F0F12 ultra-subtle charcoal accent
                rimHighlight: CatRGBA(r: 0.24, g: 0.24, b: 0.26, a: 0.72),
                underShade: CatRGBA(r: 4.0 / 255.0, g: 4.0 / 255.0, b: 5.0 / 255.0, a: 0.45),
                depthShade: CatRGBA(r: 4.0 / 255.0, g: 4.0 / 255.0, b: 5.0 / 255.0),       // #040405 neutral far-side shadow
                primaryPatch: CatRGBA(r: 15.0 / 255.0, g: 15.0 / 255.0, b: 18.0 / 255.0), // #0F0F12 pure neutral charcoal velvet
                secondaryPatch: CatRGBA(r: 7.0 / 255.0, g: 7.0 / 255.0, b: 9.0 / 255.0),   // #070709
                stripeAccent: CatRGBA(r: 20.0 / 255.0, g: 20.0 / 255.0, b: 23.0 / 255.0, a: 0.85),
                innerEar: CatRGBA(r: 0.76, g: 0.50, b: 0.56, a: 0.94),
                nose: CatRGBA(r: 0.88, g: 0.52, b: 0.58),
                cheekBlush: CatRGBA(r: 0.88, g: 0.49, b: 0.56, a: 0.32),
                outline: CatRGBA(r: 4.0 / 255.0, g: 4.0 / 255.0, b: 5.0 / 255.0),
                facialStroke: CatRGBA(r: 0.92, g: 0.92, b: 0.90),                          // Crisp warm-silver expression lines
                whisker: CatRGBA(r: 0.64, g: 0.64, b: 0.66, a: 0.74),                      // Neutral graphite whiskers
                stickerBorder: Self.warmStickerWhite,
                outerRimTint: CatRGBA(r: 0.04, g: 0.04, b: 0.05, a: 0.14),
                occlusionArc: CatRGBA(r: 63.0 / 255.0, g: 63.0 / 255.0, b: 68.0 / 255.0, a: 0.96), // #3F3F44 restrained neutral gray rim line
                rimArcHighlight: CatRGBA(r: 0.25, g: 0.25, b: 0.27, a: 0.85),
                eyeIris: CatRGBA(r: 234.0 / 255.0, g: 183.0 / 255.0, b: 60.0 / 255.0, a: 1.0),     // #EAB73C high-saturation warm amber gold
                eyeStyle: .cleanAmberOrb
            )

        case .apricotCream:
            return CatColorPalette(
                baseCoat: CatRGBA(r: 0.96, g: 0.68, b: 0.31),            // Saturated warm tangerine-apricot
                bellyHighlight: CatRGBA(r: 1.00, g: 0.98, b: 0.94, a: 0.98),
                rimHighlight: CatRGBA(r: 1.00, g: 0.96, b: 0.88, a: 0.50),
                underShade: CatRGBA(r: 0.84, g: 0.51, b: 0.19, a: 0.32),
                depthShade: CatRGBA(r: 0.84, g: 0.53, b: 0.20),          // Pure darker orange, never gray
                primaryPatch: CatRGBA(r: 0.92, g: 0.49, b: 0.17),        // Rich caramel-orange patch
                secondaryPatch: CatRGBA(r: 0.80, g: 0.39, b: 0.12),
                stripeAccent: CatRGBA(r: 0.69, g: 0.30, b: 0.08, a: 0.92), // Crisp sharp caramel tabby stripes
                innerEar: CatRGBA(r: 0.97, g: 0.67, b: 0.69, a: 0.95),
                nose: CatRGBA(r: 0.94, g: 0.51, b: 0.55),
                cheekBlush: CatRGBA(r: 0.97, g: 0.57, b: 0.58, a: 0.46),
                outline: CatRGBA(r: 0.22, g: 0.14, b: 0.11),
                facialStroke: CatRGBA(r: 0.22, g: 0.14, b: 0.11),
                whisker: CatRGBA(r: 0.29, g: 0.18, b: 0.13, a: 0.66),
                stickerBorder: Self.warmStickerWhite,
                outerRimTint: CatRGBA(r: 0.64, g: 0.34, b: 0.14, a: 0.18),
                occlusionArc: CatRGBA(r: 0.55, g: 0.25, b: 0.08, a: 0.46), // Clean deep amber arcs
                rimArcHighlight: CatRGBA(r: 1.00, g: 0.98, b: 0.92, a: 0.36),
                eyeIris: nil,
                eyeStyle: .pupilWithEyelid
            )

        case .calicoRagdoll:
            return CatColorPalette(
                baseCoat: CatRGBA(r: 0.95, g: 0.90, b: 0.83),            // Warm creamy ivory
                bellyHighlight: CatRGBA(r: 0.99, g: 0.97, b: 0.94, a: 0.96),
                rimHighlight: CatRGBA(r: 1.00, g: 0.99, b: 0.97, a: 0.52),
                underShade: CatRGBA(r: 0.82, g: 0.75, b: 0.67, a: 0.30),
                depthShade: CatRGBA(r: 0.84, g: 0.77, b: 0.68),          // Clean warm taupe-cream
                primaryPatch: CatRGBA(r: 0.93, g: 0.52, b: 0.23),        // Crisp ginger-orange block
                secondaryPatch: CatRGBA(r: 0.34, g: 0.24, b: 0.20),      // Crisp cocoa-brown block
                stripeAccent: CatRGBA(r: 0.42, g: 0.30, b: 0.25, a: 0.84),
                innerEar: CatRGBA(r: 0.96, g: 0.67, b: 0.72, a: 0.95),
                nose: CatRGBA(r: 0.92, g: 0.51, b: 0.57),
                cheekBlush: CatRGBA(r: 0.96, g: 0.60, b: 0.66, a: 0.44),
                outline: CatRGBA(r: 0.19, g: 0.15, b: 0.14),
                facialStroke: CatRGBA(r: 0.19, g: 0.15, b: 0.14),
                whisker: CatRGBA(r: 0.25, g: 0.20, b: 0.19, a: 0.64),
                stickerBorder: Self.warmStickerWhite,
                outerRimTint: CatRGBA(r: 0.44, g: 0.33, b: 0.28, a: 0.26), // Crisp edge separation inside warm-white border
                occlusionArc: CatRGBA(r: 0.44, g: 0.30, b: 0.23, a: 0.44), // Clean warm cocoa arcs
                rimArcHighlight: CatRGBA(r: 1.00, g: 0.99, b: 0.96, a: 0.32),
                eyeIris: nil,
                eyeStyle: .pupilWithEyelid
            )

        case .smokyBlue:
            return CatColorPalette(
                baseCoat: CatRGBA(r: 0.51, g: 0.59, b: 0.70),            // Pure velvety slate-blue matte
                bellyHighlight: CatRGBA(r: 0.93, g: 0.96, b: 0.99, a: 0.96),
                rimHighlight: CatRGBA(r: 0.86, g: 0.92, b: 0.99, a: 0.68),
                underShade: CatRGBA(r: 0.36, g: 0.43, b: 0.54, a: 0.34),
                depthShade: CatRGBA(r: 0.39, g: 0.46, b: 0.57),          // Clean deeper slate-blue
                primaryPatch: CatRGBA(r: 0.43, g: 0.51, b: 0.62),
                secondaryPatch: CatRGBA(r: 0.35, g: 0.42, b: 0.53),
                stripeAccent: CatRGBA(r: 0.33, g: 0.40, b: 0.51, a: 0.80),
                innerEar: CatRGBA(r: 0.90, g: 0.66, b: 0.72, a: 0.94),
                nose: CatRGBA(r: 0.85, g: 0.52, b: 0.60),
                cheekBlush: CatRGBA(r: 0.92, g: 0.63, b: 0.70, a: 0.38),
                outline: CatRGBA(r: 0.12, g: 0.14, b: 0.19),
                facialStroke: CatRGBA(r: 0.12, g: 0.14, b: 0.19),
                whisker: CatRGBA(r: 0.18, g: 0.21, b: 0.28, a: 0.68),
                stickerBorder: Self.warmStickerWhite,
                outerRimTint: CatRGBA(r: 0.24, g: 0.30, b: 0.40, a: 0.18),
                occlusionArc: CatRGBA(r: 0.82, g: 0.89, b: 0.98, a: 0.58), // Refined silver-blue arcs
                rimArcHighlight: CatRGBA(r: 0.88, g: 0.94, b: 1.00, a: 0.72),
                eyeIris: CatRGBA(r: 0.97, g: 0.73, b: 0.20, a: 1.0),     // Luminous amber-gold eyes
                eyeStyle: .pupilWithEyelid
            )
        }
    }
}

/// Complete original color specification for a matte sticker cat theme.
public struct CatColorPalette: Sendable, Equatable {
    public let baseCoat: CatRGBA
    public let bellyHighlight: CatRGBA
    public let rimHighlight: CatRGBA
    public let underShade: CatRGBA
    public let depthShade: CatRGBA
    public let primaryPatch: CatRGBA
    public let secondaryPatch: CatRGBA
    public let stripeAccent: CatRGBA
    public let innerEar: CatRGBA
    public let nose: CatRGBA
    public let cheekBlush: CatRGBA
    public let outline: CatRGBA
    public let facialStroke: CatRGBA
    public let whisker: CatRGBA
    public let stickerBorder: CatRGBA
    public let outerRimTint: CatRGBA
    public let occlusionArc: CatRGBA
    public let rimArcHighlight: CatRGBA
    public let eyeIris: CatRGBA?
    public let eyeStyle: CatEyeStyle

    public init(
        baseCoat: CatRGBA,
        bellyHighlight: CatRGBA,
        rimHighlight: CatRGBA,
        underShade: CatRGBA,
        depthShade: CatRGBA? = nil,
        primaryPatch: CatRGBA,
        secondaryPatch: CatRGBA,
        stripeAccent: CatRGBA,
        innerEar: CatRGBA,
        nose: CatRGBA,
        cheekBlush: CatRGBA,
        outline: CatRGBA,
        facialStroke: CatRGBA? = nil,
        whisker: CatRGBA,
        stickerBorder: CatRGBA,
        outerRimTint: CatRGBA? = nil,
        occlusionArc: CatRGBA? = nil,
        rimArcHighlight: CatRGBA? = nil,
        eyeIris: CatRGBA? = nil,
        eyeStyle: CatEyeStyle = .pupilWithEyelid
    ) {
        self.baseCoat = baseCoat
        self.bellyHighlight = bellyHighlight
        self.rimHighlight = rimHighlight
        self.underShade = underShade
        self.depthShade = depthShade ?? underShade
        self.primaryPatch = primaryPatch
        self.secondaryPatch = secondaryPatch
        self.stripeAccent = stripeAccent
        self.innerEar = innerEar
        self.nose = nose
        self.cheekBlush = cheekBlush
        self.outline = outline
        self.facialStroke = facialStroke ?? outline
        self.whisker = whisker
        self.stickerBorder = stickerBorder
        self.outerRimTint = outerRimTint ?? CatRGBA(r: outline.r, g: outline.g, b: outline.b, a: 0.16)
        self.occlusionArc = occlusionArc ?? CatRGBA(r: outline.r, g: outline.g, b: outline.b, a: 0.22)
        self.rimArcHighlight = rimArcHighlight ?? rimHighlight
        self.eyeIris = eyeIris
        self.eyeStyle = eyeStyle
    }
}

/// Three size presets rendered inside the fixed `320×320pt` overlay panel.
public enum CatSizePreset: String, CaseIterable, Identifiable, Sendable, Equatable {
    case small
    case medium
    case large

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .small:
            return "小"
        case .medium:
            return "中"
        case .large:
            return "大"
        }
    }

    public var scaleFactor: Double {
        switch self {
        case .small:
            return 1.20
        case .medium:
            return 1.55
        case .large:
            return 1.85
        }
    }

    /// Refined warm-white (`#F6F6F3`) die-cut sticker border thickness in points,
    /// gently modulated rather than linearly bloated with `scaleFactor`.
    public var stickerBorderWidth: Double {
        switch self {
        case .small:
            return 2.50
        case .medium:
            return 2.90
        case .large:
            return 3.30
        }
    }
}
