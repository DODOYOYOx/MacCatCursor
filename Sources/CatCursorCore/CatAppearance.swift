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

/// Three original sticker cat color palettes selectable from the menu bar.
public enum CatPaletteID: String, CaseIterable, Identifiable, Sendable, Equatable {
    case apricotCream
    case calicoRagdoll
    case smokyBlue

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .apricotCream:
            return "奶杏橘猫"
        case .calicoRagdoll:
            return "三花布偶"
        case .smokyBlue:
            return "烟灰蓝猫"
        }
    }

    public var colors: CatColorPalette {
        switch self {
        case .apricotCream:
            return CatColorPalette(
                baseCoat: CatRGBA(r: 0.99, g: 0.95, b: 0.89),
                bellyHighlight: CatRGBA(r: 1.00, g: 0.99, b: 0.96, a: 0.92),
                rimHighlight: CatRGBA(r: 1.00, g: 0.99, b: 0.95, a: 0.52),
                underShade: CatRGBA(r: 0.84, g: 0.69, b: 0.55, a: 0.24),
                primaryPatch: CatRGBA(r: 0.94, g: 0.63, b: 0.37),
                secondaryPatch: CatRGBA(r: 0.86, g: 0.52, b: 0.27),
                stripeAccent: CatRGBA(r: 0.80, g: 0.45, b: 0.22, a: 0.88),
                innerEar: CatRGBA(r: 0.96, g: 0.69, b: 0.71, a: 0.94),
                nose: CatRGBA(r: 0.94, g: 0.53, b: 0.57),
                cheekBlush: CatRGBA(r: 0.97, g: 0.63, b: 0.65, a: 0.46),
                outline: CatRGBA(r: 0.23, g: 0.16, b: 0.14),
                whisker: CatRGBA(r: 0.25, g: 0.18, b: 0.16, a: 0.68),
                stickerBorder: CatRGBA(r: 1.00, g: 1.00, b: 1.00, a: 0.98)
            )

        case .calicoRagdoll:
            return CatColorPalette(
                baseCoat: CatRGBA(r: 0.98, g: 0.97, b: 0.95),
                bellyHighlight: CatRGBA(r: 1.00, g: 1.00, b: 0.99, a: 0.95),
                rimHighlight: CatRGBA(r: 1.00, g: 1.00, b: 1.00, a: 0.55),
                underShade: CatRGBA(r: 0.79, g: 0.73, b: 0.69, a: 0.24),
                primaryPatch: CatRGBA(r: 0.88, g: 0.57, b: 0.34),
                secondaryPatch: CatRGBA(r: 0.35, g: 0.27, b: 0.25),
                stripeAccent: CatRGBA(r: 0.42, g: 0.32, b: 0.29, a: 0.86),
                innerEar: CatRGBA(r: 0.96, g: 0.67, b: 0.72, a: 0.94),
                nose: CatRGBA(r: 0.92, g: 0.52, b: 0.58),
                cheekBlush: CatRGBA(r: 0.96, g: 0.62, b: 0.67, a: 0.45),
                outline: CatRGBA(r: 0.20, g: 0.16, b: 0.16),
                whisker: CatRGBA(r: 0.24, g: 0.19, b: 0.19, a: 0.65),
                stickerBorder: CatRGBA(r: 1.00, g: 1.00, b: 1.00, a: 0.98)
            )

        case .smokyBlue:
            return CatColorPalette(
                baseCoat: CatRGBA(r: 0.69, g: 0.75, b: 0.82),
                bellyHighlight: CatRGBA(r: 0.92, g: 0.94, b: 0.97, a: 0.92),
                rimHighlight: CatRGBA(r: 0.94, g: 0.97, b: 1.00, a: 0.48),
                underShade: CatRGBA(r: 0.45, g: 0.51, b: 0.60, a: 0.28),
                primaryPatch: CatRGBA(r: 0.49, g: 0.56, b: 0.66),
                secondaryPatch: CatRGBA(r: 0.39, g: 0.45, b: 0.55),
                stripeAccent: CatRGBA(r: 0.34, g: 0.40, b: 0.49, a: 0.88),
                innerEar: CatRGBA(r: 0.90, g: 0.66, b: 0.71, a: 0.92),
                nose: CatRGBA(r: 0.84, g: 0.53, b: 0.60),
                cheekBlush: CatRGBA(r: 0.92, g: 0.64, b: 0.70, a: 0.42),
                outline: CatRGBA(r: 0.16, g: 0.19, b: 0.24),
                whisker: CatRGBA(r: 0.18, g: 0.21, b: 0.27, a: 0.70),
                stickerBorder: CatRGBA(r: 1.00, g: 1.00, b: 1.00, a: 0.98)
            )
        }
    }
}

/// Complete original color specification for a sticker cat theme.
public struct CatColorPalette: Sendable, Equatable {
    public let baseCoat: CatRGBA
    public let bellyHighlight: CatRGBA
    public let rimHighlight: CatRGBA
    public let underShade: CatRGBA
    public let primaryPatch: CatRGBA
    public let secondaryPatch: CatRGBA
    public let stripeAccent: CatRGBA
    public let innerEar: CatRGBA
    public let nose: CatRGBA
    public let cheekBlush: CatRGBA
    public let outline: CatRGBA
    public let whisker: CatRGBA
    public let stickerBorder: CatRGBA

    public init(
        baseCoat: CatRGBA,
        bellyHighlight: CatRGBA,
        rimHighlight: CatRGBA,
        underShade: CatRGBA,
        primaryPatch: CatRGBA,
        secondaryPatch: CatRGBA,
        stripeAccent: CatRGBA,
        innerEar: CatRGBA,
        nose: CatRGBA,
        cheekBlush: CatRGBA,
        outline: CatRGBA,
        whisker: CatRGBA,
        stickerBorder: CatRGBA
    ) {
        self.baseCoat = baseCoat
        self.bellyHighlight = bellyHighlight
        self.rimHighlight = rimHighlight
        self.underShade = underShade
        self.primaryPatch = primaryPatch
        self.secondaryPatch = secondaryPatch
        self.stripeAccent = stripeAccent
        self.innerEar = innerEar
        self.nose = nose
        self.cheekBlush = cheekBlush
        self.outline = outline
        self.whisker = whisker
        self.stickerBorder = stickerBorder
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
            return 0.82
        case .medium:
            return 1.00
        case .large:
            return 1.24
        }
    }
}
