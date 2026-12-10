//
//  NotchShape.swift
//  boringNotch
//

import SwiftUI

struct NotchShape: Shape {
    private var topCornerRadius: CGFloat
    private var bottomCornerRadius: CGFloat

    init(
        topCornerRadius: CGFloat? = nil,
        bottomCornerRadius: CGFloat? = nil
    ) {
        self.topCornerRadius = topCornerRadius ?? 6
        self.bottomCornerRadius = bottomCornerRadius ?? 14
    }

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(topCornerRadius, bottomCornerRadius) }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + topCornerRadius, y: rect.minY + topCornerRadius),
            control: CGPoint(x: rect.minX + topCornerRadius, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.minX + topCornerRadius, y: rect.maxY - bottomCornerRadius))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + topCornerRadius + bottomCornerRadius, y: rect.maxY),
            control: CGPoint(x: rect.minX + topCornerRadius, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - topCornerRadius - bottomCornerRadius, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - topCornerRadius, y: rect.maxY - bottomCornerRadius),
            control: CGPoint(x: rect.maxX - topCornerRadius, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - topCornerRadius, y: rect.minY + topCornerRadius))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - topCornerRadius, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        return path
    }
}

struct FloatingNotchShape: Shape {
    var openness: CGFloat
    let notchSize: CGSize
    let topCornerRadius: CGFloat
    let bottomCornerRadius: CGFloat
    let cardRadius: CGFloat
    var isGlow = false
    var cardOnly = false

    var animatableData: CGFloat {
        get { openness }
        set { openness = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let notch = NotchShape(topCornerRadius: topCornerRadius, bottomCornerRadius: bottomCornerRadius)
        if cardOnly {
            guard openness > 0.001 else { return Path() }
            let progress = min(max(openness, 0), 1)
            let flare = topCornerRadius * max(1 - progress * 4, 0)
            var card = rect.insetBy(dx: flare, dy: 0)
            card.origin.y += floatingCardTop * progress
            card.size.height = max(rect.maxY - card.minY, 1)
            let topRadius = min(cardRadius * progress, card.height / 2)
            let bottomRadius = min(bottomCornerRadius + (cardRadius - bottomCornerRadius) * progress, card.height / 2)
            return Self.card(in: card, topRadius: topRadius, bottomRadius: bottomRadius)
        }

        guard openness > 0.001 else { return notch.path(in: rect) }

        let progress = min(max(openness, 0), 1)
        let notchWidth = min(notchSize.width, rect.width)
        let notchRect = CGRect(x: rect.midX - notchWidth / 2, y: rect.minY, width: notchWidth, height: notchSize.height)
        let flare = topCornerRadius * max(1 - progress * 4, 0)
        var card = rect.insetBy(dx: flare, dy: 0)
        card.origin.y += (floatingCardTop + (isGlow ? 44 : 0)) * progress
        card.size.height = max(rect.maxY - card.minY, 1)
        let topRadius = min(cardRadius * progress, card.height / 2)
        let bottomRadius = min(bottomCornerRadius + (cardRadius - bottomCornerRadius) * progress, card.height / 2)

        var path = isGlow ? Path() : notch.path(in: notchRect)
        path.addPath(Self.card(in: card, topRadius: topRadius, bottomRadius: bottomRadius))
        if flare > 0.01 {
            path.move(to: CGPoint(x: card.minX - flare, y: card.minY))
            path.addQuadCurve(to: CGPoint(x: card.minX, y: card.minY + flare), control: CGPoint(x: card.minX, y: card.minY))
            path.addLine(to: CGPoint(x: card.minX, y: card.minY))
            path.closeSubpath()
            path.move(to: CGPoint(x: card.maxX, y: card.minY))
            path.addLine(to: CGPoint(x: card.maxX, y: card.minY + flare))
            path.addQuadCurve(to: CGPoint(x: card.maxX + flare, y: card.minY), control: CGPoint(x: card.maxX, y: card.minY))
            path.closeSubpath()
        }
        return path
    }
}

private extension FloatingNotchShape {
    static func card(in rect: CGRect, topRadius: CGFloat, bottomRadius: CGFloat) -> Path {
        var path = Path()
        let top = topRadius * 0.45
        let bottom = bottomRadius * 0.45
        path.move(to: CGPoint(x: rect.minX + topRadius, y: rect.minY))
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY + topRadius), control1: CGPoint(x: rect.minX + top, y: rect.minY), control2: CGPoint(x: rect.minX, y: rect.minY + top))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - bottomRadius))
        path.addCurve(to: CGPoint(x: rect.minX + bottomRadius, y: rect.maxY), control1: CGPoint(x: rect.minX, y: rect.maxY - bottom), control2: CGPoint(x: rect.minX + bottom, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - bottomRadius, y: rect.maxY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - bottomRadius), control1: CGPoint(x: rect.maxX - bottom, y: rect.maxY), control2: CGPoint(x: rect.maxX, y: rect.maxY - bottom))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + topRadius))
        path.addCurve(to: CGPoint(x: rect.maxX - topRadius, y: rect.minY), control1: CGPoint(x: rect.maxX, y: rect.minY + top), control2: CGPoint(x: rect.maxX - top, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
