import Foundation
import SceneKit
import UIKit

/// A real 3D flight deck, parented to the aircraft transform rather than
/// painted over the whole screen. The pilot can look away from the panels,
/// and the screens disappear naturally behind the window frames.
final class NativeCockpit {
    let root = SCNNode()
    let eye: SCNVector3

    private let screens: [SCNMaterial]
    private let yoke: SCNNode
    private let isFighter: Bool

    init(profile: BrowserFlightProfile) {
        isFighter = profile.kind == "fighter"
        eye = SCNVector3(isFighter ? 0 : -0.67,
                         profile.bodyHeight + (isFighter ? 1.27 : 1.36),
                         -profile.pilotZ + (isFighter ? 0.09 : 0.65))
        root.name = "Native flight deck"
        let cabin = SCNNode()
        cabin.position = eye
        root.addChildNode(cabin)

        let shell = Self.material(UIColor(red: 0.13, green: 0.19, blue: 0.24, alpha: 1))
        let bezel = Self.material(UIColor(red: 0.038, green: 0.075, blue: 0.105, alpha: 1))
        let trim = Self.material(UIColor(red: 0.40, green: 0.47, blue: 0.51, alpha: 1), metal: 0.54)
        let fabric = Self.material(UIColor(red: 0.16, green: 0.22, blue: 0.27, alpha: 1))
        let deckWidth: CGFloat = isFighter ? 1.7 : 3.65

        Self.box(cabin, width: deckWidth, height: 0.72, length: 0.58,
                 x: isFighter ? 0 : 0.54, y: -0.87, z: -1.83, material: shell)
        // Windscreen frames, side rails, glare shield and the overhead.
        Self.box(cabin, width: deckWidth + 0.15, height: 0.12, length: 0.43,
                 x: isFighter ? 0 : 0.54, y: -0.29, z: -1.87, material: bezel)
        Self.box(cabin, width: deckWidth + 0.05, height: 0.14, length: 0.21,
                 x: isFighter ? 0 : 0.54, y: 1.03, z: -1.57, material: trim)
        for sign: Float in [-1, 1] {
            let edgeX = (isFighter ? 0.9 : 2.33) * sign + (isFighter ? 0 : 0.54)
            let upright = Self.box(cabin, width: 0.10, height: 1.5, length: 0.13,
                                   x: edgeX, y: 0.34, z: -1.47, material: trim)
            upright.eulerAngles.z = sign * 0.16
            Self.box(cabin, width: 0.23, height: 0.14, length: 2.1,
                     x: edgeX, y: -0.48, z: -0.48, material: shell)
        }
        if !isFighter {
            let centrePost = Self.box(cabin, width: 0.095, height: 1.15, length: 0.10,
                                      x: 0.54, y: 0.44, z: -1.55, material: trim)
            centrePost.eulerAngles.z = -0.08
            Self.box(cabin, width: 0.8, height: 0.22, length: 1.6,
                     x: 0.55, y: -1.32, z: -0.62, material: fabric)
            // The overhead is physical geometry, not a fixed 2D picture.
            Self.box(cabin, width: 1.3, height: 0.055, length: 0.85,
                     x: 0.48, y: 0.91, z: -0.49, material: shell)
            for column in 0..<6 {
                for row in 0..<3 {
                    Self.box(cabin, width: 0.09, height: 0.015, length: 0.045,
                             x: -0.06 + Float(column) * 0.20,
                             y: 0.932, z: -0.8 + Float(row) * 0.24, material: trim)
                }
            }
        }

        let count = isFighter ? 2 : 3
        let screenWidth: CGFloat = isFighter ? 0.63 : 0.92
        let spacing: Float = isFighter ? 0.72 : 1.08
        var built: [SCNMaterial] = []
        for index in 0..<count {
            let x = isFighter ? Float(index) * spacing - 0.36 : Float(index) * spacing - 0.54
            Self.box(cabin, width: screenWidth + 0.12, height: 0.67, length: 0.085,
                     x: x, y: -0.76, z: -1.485, material: bezel)
            let display = SCNPlane(width: screenWidth, height: 0.55)
            let glass = SCNMaterial()
            glass.lightingModel = .constant
            glass.diffuse.contents = UIColor.black
            glass.isDoubleSided = true
            display.firstMaterial = glass
            let node = SCNNode(geometry: display)
            node.position = SCNVector3(x, -0.75, -1.426)
            cabin.addChildNode(node)
            built.append(glass)
            for knob: Float in [-1, 1] {
                let dial = SCNCylinder(radius: 0.027, height: 0.035)
                dial.firstMaterial = trim
                let dialNode = SCNNode(geometry: dial)
                dialNode.eulerAngles.x = .pi / 2
                dialNode.position = SCNVector3(x + knob * Float(screenWidth / 2 + 0.035), -1.035, -1.38)
                cabin.addChildNode(dialNode)
            }
        }
        screens = built

        // Moving yoke and a throttle pedestal, both part of the scene mesh.
        let control = SCNNode()
        control.position = SCNVector3(isFighter ? 0 : -0.66, -0.95, -0.94)
        cabin.addChildNode(control)
        yoke = control
        Self.box(control, width: 0.075, height: 0.38, length: 0.08,
                 x: 0, y: -0.09, z: 0, material: trim)
        let ring = SCNTorus(ringRadius: 0.19, pipeRadius: 0.035)
        ring.firstMaterial = shell
        let wheel = SCNNode(geometry: ring)
        wheel.position.y = 0.16
        control.addChildNode(wheel)
        Self.box(control, width: 0.25, height: 0.08, length: 0.09,
                 x: 0, y: 0.16, z: 0, material: trim)
        if !isFighter {
            for x: Float in [0.34, 0.63] {
                Self.box(cabin, width: 0.06, height: 0.26, length: 0.075,
                         x: x, y: -1.20, z: -0.64, material: trim)
                Self.box(cabin, width: 0.16, height: 0.08, length: 0.12,
                         x: x, y: -1.07, z: -0.64, material: shell)
            }
        }
    }

    func update(yokeX: Float, yokeY: Float, speed: Float, altitude: Float,
                heading: Float, pitch: Float, bank: Float, verticalSpeed: Float,
                throttle: Float, gear: Float, flaps: Float, health: Float) {
        yoke.eulerAngles = SCNVector3(-yokeY * 0.17, 0, -yokeX * 0.34)
        for (index, material) in screens.enumerated() {
            material.diffuse.contents = Self.makeInstrument(index: index, isFighter: isFighter,
                speed: speed, altitude: altitude, heading: heading,
                pitch: pitch, bank: bank, verticalSpeed: verticalSpeed,
                throttle: throttle, gear: gear, flaps: flaps, health: health)
        }
    }

    private static func makeInstrument(index: Int, isFighter: Bool,
                                       speed: Float, altitude: Float, heading: Float,
                                       pitch: Float, bank: Float, verticalSpeed: Float,
                                       throttle: Float, gear: Float, flaps: Float,
                                       health: Float) -> UIImage {
        let size = CGSize(width: 360, height: 238)
        return UIGraphicsImageRenderer(size: size).image { renderer in
            let g = renderer.cgContext
            let screen = CGRect(origin: .zero, size: size)
            g.setFillColor(UIColor(red: 0.022, green: 0.064, blue: 0.088, alpha: 1).cgColor)
            g.fill(screen)
            func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ pointSize: CGFloat = 17,
                       _ color: UIColor = UIColor(red: 0.68, green: 0.89, blue: 0.78, alpha: 1)) {
                (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [
                    .font: UIFont.monospacedSystemFont(ofSize: pointSize, weight: .semibold),
                    .foregroundColor: color
                ])
            }
            func line(_ a: CGPoint, _ b: CGPoint, _ color: UIColor, width: CGFloat = 2) {
                g.setStrokeColor(color.cgColor)
                g.setLineWidth(width)
                g.move(to: a); g.addLine(to: b); g.strokePath()
            }
            let mint = UIColor(red: 0.57, green: 0.95, blue: 0.73, alpha: 1)
            let cream = UIColor(red: 0.98, green: 0.92, blue: 0.73, alpha: 1)
            if index == 0 {
                label("PRIMARY FLIGHT DISPLAY", 12, 8, 15)
                g.saveGState()
                g.clip(to: CGRect(x: 25, y: 33, width: 310, height: 154))
                g.translateBy(x: 180, y: 108)
                g.rotate(by: CGFloat(-bank))
                g.translateBy(x: 0, y: CGFloat(pitch) * 190)
                g.setFillColor(UIColor(red: 0.16, green: 0.42, blue: 0.66, alpha: 1).cgColor)
                g.fill(CGRect(x: -400, y: -500, width: 800, height: 500))
                g.setFillColor(UIColor(red: 0.52, green: 0.35, blue: 0.23, alpha: 1).cgColor)
                g.fill(CGRect(x: -400, y: 0, width: 800, height: 500))
                line(CGPoint(x: -400, y: 0), CGPoint(x: 400, y: 0), cream, width: 3)
                for step in [-30, -20, -10, 10, 20, 30] {
                    let y = CGFloat(step) * 2.0
                    line(CGPoint(x: -28, y: y), CGPoint(x: 28, y: y), cream)
                }
                g.restoreGState()
                line(CGPoint(x: 121, y: 108), CGPoint(x: 161, y: 108), cream, width: 4)
                line(CGPoint(x: 199, y: 108), CGPoint(x: 239, y: 108), cream, width: 4)
                label("\(Int(speed * 1.94384)) KT", 12, 200, 23, mint)
                label("\(Int(altitude * 3.28084)) FT", 188, 200, 23, mint)
            } else if index == 1 {
                label("NAV / HEADING", 12, 8, 16)
                let degrees = (heading * 180 / .pi).truncatingRemainder(dividingBy: 360)
                label(String(format: "%03d°", (Int(degrees.rounded()) + 360) % 360), 253, 8, 20, cream)
                let centre = CGPoint(x: 180, y: 129)
                let radius: CGFloat = 77
                g.setStrokeColor(UIColor(red: 0.37, green: 0.64, blue: 0.62, alpha: 1).cgColor)
                g.setLineWidth(2)
                g.strokeEllipse(in: CGRect(x: centre.x-radius, y: centre.y-radius,
                                          width: 2*radius, height: 2*radius))
                for mark in 0..<36 {
                    let angle = CGFloat(mark) * .pi / 18 - CGFloat(heading)
                    let inner = mark % 3 == 0 ? radius - 14 : radius - 7
                    line(CGPoint(x: centre.x + inner * sin(angle), y: centre.y - inner * cos(angle)),
                         CGPoint(x: centre.x + radius * sin(angle), y: centre.y - radius * cos(angle)),
                         mint, width: mark % 3 == 0 ? 2 : 1)
                }
                line(CGPoint(x: 180, y: 95), CGPoint(x: 180, y: 142), cream, width: 4)
                line(CGPoint(x: 180, y: 95), CGPoint(x: 170, y: 109), cream, width: 3)
                line(CGPoint(x: 180, y: 95), CGPoint(x: 190, y: 109), cream, width: 3)
                label("VS \(Int(verticalSpeed * 196.85)) FT/MIN", 45, 211, 17, mint)
            } else {
                label("ENGINE / SYSTEMS", 12, 8, 16)
                label("N1  \(Int(throttle * 100))%", 28, 54, 35, mint)
                g.setFillColor(UIColor(red: 0.12, green: 0.27, blue: 0.29, alpha: 1).cgColor)
                g.fill(CGRect(x: 24, y: 103, width: 308, height: 13))
                g.setFillColor(mint.cgColor)
                g.fill(CGRect(x: 24, y: 103, width: 308 * CGFloat(max(0, min(1, throttle))), height: 13))
                label(gear > 0.5 ? "GEAR DOWN" : "GEAR UP", 25, 132, 23,
                      gear > 0.5 ? mint : cream)
                label("FLAPS \(Int(flaps))", 205, 132, 22, mint)
                label("AIRFRAME \(Int(max(0, health)))%", 25, 187, 22,
                      health < 50 ? .orange : mint)
            }
            g.setStrokeColor(UIColor(red: 0.17, green: 0.37, blue: 0.42, alpha: 1).cgColor)
            g.setLineWidth(3)
            g.stroke(screen.insetBy(dx: 2, dy: 2))
        }
    }

    private static func material(_ color: UIColor, metal: CGFloat = 0.12) -> SCNMaterial {
        let result = SCNMaterial()
        result.lightingModel = .physicallyBased
        result.diffuse.contents = color
        result.metalness.contents = metal
        result.roughness.contents = 0.67
        return result
    }

    @discardableResult
    private static func box(_ parent: SCNNode, width: CGFloat, height: CGFloat, length: CGFloat,
                            x: Float, y: Float, z: Float, material: SCNMaterial) -> SCNNode {
        let geometry = SCNBox(width: width, height: height, length: length, chamferRadius: 0.018)
        geometry.firstMaterial = material
        let node = SCNNode(geometry: geometry)
        node.position = SCNVector3(x, y, z)
        parent.addChildNode(node)
        return node
    }
}
