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
                baseCoat: CatRGBA(r: 0.97, g: 0.84, b: 0.67),
                bellyHighlight: CatRGBA(r: 1.00, g: 0.98, b: 0.93, a: 0.95),
                rimHighlight: CatRGBA(r: 1.00, g: 0.98, b: 0.92, a: 0.52),
                underShade: CatRGBA(r: 0.82, g: 0.63, b: 0.45, a: 0.28),
                depthShade: CatRGBA(r: 0.84, g: 0.69, b: 0.53),
                primaryPatch: CatRGBA(r: 0.93, g: 0.60, b: 0.34),
                secondaryPatch: CatRGBA(r: 0.85, g: 0.50, b: 0.25),
                stripeAccent: CatRGBA(r: 0.78, g: 0.43, b: 0.19, a: 0.72),
                innerEar: CatRGBA(r: 0.96, g: 0.69, b: 0.71, a: 0.94),
                nose: CatRGBA(r: 0.94, g: 0.53, b: 0.57),
                cheekBlush: CatRGBA(r: 0.97, g: 0.61, b: 0.63, a: 0.44),
                outline: CatRGBA(r: 0.23, g: 0.16, b: 0.14),
                whisker: CatRGBA(r: 0.28, g: 0.20, b: 0.17, a: 0.62),
                stickerBorder: CatRGBA(r: 1.00, g: 1.00, b: 1.00, a: 0.99),
                outerRimTint: CatRGBA(r: 0.56, g: 0.42, b: 0.32, a: 0.18),
                occlusionArc: CatRGBA(r: 0.48, g: 0.31, b: 0.20, a: 0.22),
                rimArcHighlight: CatRGBA(r: 1.00, g: 0.99, b: 0.94, a: 0.36),
                eyeIris: nil
            )

        case .calicoRagdoll:
            return CatColorPalette(
                baseCoat: CatRGBA(r: 0.95, g: 0.91, b: 0.86),
                bellyHighlight: CatRGBA(r: 0.99, g: 0.97, b: 0.94, a: 0.94),
                rimHighlight: CatRGBA(r: 1.00, g: 0.99, b: 0.97, a: 0.54),
                underShade: CatRGBA(r: 0.80, g: 0.73, b: 0.67, a: 0.30),
                depthShade: CatRGBA(r: 0.83, g: 0.78, b: 0.72),
                primaryPatch: CatRGBA(r: 0.89, g: 0.56, b: 0.33),
                secondaryPatch: CatRGBA(r: 0.37, g: 0.28, b: 0.25),
                stripeAccent: CatRGBA(r: 0.45, g: 0.34, b: 0.30, a: 0.75),
                innerEar: CatRGBA(r: 0.96, g: 0.67, b: 0.72, a: 0.94),
                nose: CatRGBA(r: 0.92, g: 0.52, b: 0.58),
                cheekBlush: CatRGBA(r: 0.96, g: 0.62, b: 0.67, a: 0.44),
                outline: CatRGBA(r: 0.20, g: 0.16, b: 0.16),
                whisker: CatRGBA(r: 0.25, g: 0.20, b: 0.20, a: 0.62),
                stickerBorder: CatRGBA(r: 1.00, g: 1.00, b: 1.00, a: 0.99),
                outerRimTint: CatRGBA(r: 0.46, g: 0.38, b: 0.34, a: 0.24),
                occlusionArc: CatRGBA(r: 0.42, g: 0.33, b: 0.29, a: 0.24),
                rimArcHighlight: CatRGBA(r: 1.00, g: 0.99, b: 0.97, a: 0.30),
                eyeIris: nil
            )

        case .smokyBlue:
            return CatColorPalette(
                baseCoat: CatRGBA(r: 0.58, g: 0.65, b: 0.74),
                bellyHighlight: CatRGBA(r: 0.94, g: 0.96, b: 0.99, a: 0.95),
                rimHighlight: CatRGBA(r: 0.86, g: 0.92, b: 0.99, a: 0.66),
                underShade: CatRGBA(r: 0.39, g: 0.45, b: 0.55, a: 0.34),
                depthShade: CatRGBA(r: 0.45, g: 0.52, b: 0.62),
                primaryPatch: CatRGBA(r: 0.47, g: 0.54, b: 0.64),
                secondaryPatch: CatRGBA(r: 0.38, g: 0.44, b: 0.54),
                stripeAccent: CatRGBA(r: 0.35, g: 0.41, b: 0.51, a: 0.70),
                innerEar: CatRGBA(r: 0.90, g: 0.66, b: 0.71, a: 0.92),
                nose: CatRGBA(r: 0.84, g: 0.53, b: 0.60),
                cheekBlush: CatRGBA(r: 0.92, g: 0.64, b: 0.70, a: 0.38),
                outline: CatRGBA(r: 0.14, g: 0.16, b: 0.21),
                whisker: CatRGBA(r: 0.20, g: 0.23, b: 0.29, a: 0.66),
                stickerBorder: CatRGBA(r: 1.00, g: 1.00, b: 1.00, a: 0.99),
                outerRimTint: CatRGBA(r: 0.28, g: 0.34, b: 0.44, a: 0.14),
                occlusionArc: CatRGBA(r: 0.22, g: 0.27, b: 0.36, a: 0.28),
                rimArcHighlight: CatRGBA(r: 0.88, g: 0.94, b: 1.00, a: 0.72),
                eyeIris: CatRGBA(r: 0.96, g: 0.72, b: 0.22, a: 1.0)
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
    public let depthShade: CatRGBA
    public let primaryPatch: CatRGBA
    public let secondaryPatch: CatRGBA
    public let stripeAccent: CatRGBA
    public let innerEar: CatRGBA
    public let nose: CatRGBA
    public let cheekBlush: CatRGBA
    public let outline: CatRGBA
    public let whisker: CatRGBA
    public let stickerBorder: CatRGBA
    public let outerRimTint: CatRGBA
    public let occlusionArc: CatRGBA
    public let rimArcHighlight: CatRGBA
    public let eyeIris: CatRGBA?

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
        whisker: CatRGBA,
        stickerBorder: CatRGBA,
        outerRimTint: CatRGBA? = nil,
        occlusionArc: CatRGBA? = nil,
        rimArcHighlight: CatRGBA? = nil,
        eyeIris: CatRGBA? = nil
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
        self.whisker = whisker
        self.stickerBorder = stickerBorder
        self.outerRimTint = outerRimTint ?? CatRGBA(r: outline.r, g: outline.g, b: outline.b, a: 0.16)
        self.occlusionArc = occlusionArc ?? CatRGBA(r: outline.r, g: outline.g, b: outline.b, a: 0.22)
        self.rimArcHighlight = rimArcHighlight ?? rimHighlight
        self.eyeIris = eyeIris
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
