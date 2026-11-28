import Foundation
import SceneKit
import UIKit

/// The same Mapzen elevation raster and Wick origin as the browser simulator.
/// The raster is original game data, not an invented procedural island.
final class HighlandTerrain {
    static let shared = HighlandTerrain()

    private let originX: Float = 113_276
    private let originZ: Float = 78_830
    private let rasterX0: Float = -178_200
    private let rasterZ0: Float = -234_300
    private let spacing: Float = 1_100
    private let sampleWidth = 310
    private let sampleHeight = 379
    private let samples: [UInt16]

    private init() {
        guard let url = Bundle.main.url(forResource: "highland-dem", withExtension: "bin"),
              let data = try? Data(contentsOf: url) else {
            samples = []
            return
        }
        let bytes = [UInt8](data)
        var decoded = [UInt16]()
        decoded.reserveCapacity(bytes.count / 2)
        for index in stride(from: 0, to: bytes.count - 1, by: 2) {
            decoded.append(UInt16(bytes[index]) | UInt16(bytes[index + 1]) << 8)
        }
        samples = decoded
    }

    private func elevation(x: Float, z: Float) -> Float {
        guard samples.count == sampleWidth * sampleHeight else { return 36 }
        let fx = (x + originX - rasterX0) / spacing
        let fz = (z + originZ - rasterZ0) / spacing
        if fx < 0 || fz < 0 || fx >= Float(sampleWidth - 1) || fz >= Float(sampleHeight - 1) {
            return 0
        }
        let ix = Int(fx), iz = Int(fz)
        let u = fx - Float(ix), v = fz - Float(iz)
        let samplesAndWeights: [(Int, Float)] = [
            (iz * sampleWidth + ix, (1 - u) * (1 - v)),
            (iz * sampleWidth + ix + 1, u * (1 - v)),
            ((iz + 1) * sampleWidth + ix, (1 - u) * v),
            ((iz + 1) * sampleWidth + ix + 1, u * v)
        ]
        var coverage: Float = 0
        var value: Float = 0
        for (index, weight) in samplesAndWeights {
            let sample = Float(samples[index])
            if sample > 0 { coverage += weight }
            value += sample * weight
        }
        if coverage < 0.42 { return 0 }
        return max(0.02, (value / coverage - 1) * 0.5)
    }

    private func smooth(_ start: Float, _ end: Float, _ value: Float) -> Float {
        let t = max(0, min(1, (value - start) / (end - start)))
        return t * t * (3 - 2 * t)
    }

    /// Native version of the game's Highland runway elevation blending.
    func height(x: Float, z: Float) -> Float {
        let raw = elevation(x: x, z: z)
        let dx = abs(x), dz = abs(z - 200)
        let outer = hypot(max(0, dx - 1_200), max(0, dz - 2_250))
        let blend = smooth(0, 1_500, outer)
        let airportHeight = 38 * (1 - blend) + raw * blend
        if airportHeight <= 0.025 { return 0 }
        // Tiny surface undulations at field scale, faded out at the runway.
        let micro = (sin(x * 0.021 + z * 0.008) * 0.28 +
                     cos(z * 0.025 - x * 0.016) * 0.18) * blend
        return max(0.02, airportHeight + micro)
    }

    private func colour(x: Float, z: Float, height: Float) -> (Float, Float, Float) {
        if height < 0.03 { return (0.09, 0.28, 0.33) }
        let patch = 0.5 + 0.22 * sin(x * 0.00092 + sin(z * 0.0011)) +
                    0.17 * sin(z * 0.00145 + x * 0.00057) +
                    0.09 * sin((x - z) * 0.0032)
        let small = sin(x * 0.068 + z * 0.023) * sin(z * 0.052 - x * 0.017) * 0.038
        let t = max(0, min(1, patch))
        var r = 0.19 + t * 0.19 + small
        var g = 0.29 + t * 0.17 + small
        var b = 0.18 + t * 0.09 + small * 0.45
        let rock = smooth(160, 570, height)
        r = r * (1 - rock) + 0.47 * rock
        g = g * (1 - rock) + 0.47 * rock
        b = b * (1 - rock) + 0.42 * rock
        let surf = 1 - smooth(1, 11, height)
        r = r * (1 - surf) + 0.52 * surf
        g = g * (1 - surf) + 0.58 * surf
        b = b * (1 - surf) + 0.48 * surf
        return (r, g, b)
    }

    func makeGround() -> SCNNode {
        let span: Float = 30_000
        let divisions = 280
        let side = divisions + 1
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var colours: [Float] = []
        var indices: [Int32] = []
        vertices.reserveCapacity(side * side)
        normals.reserveCapacity(side * side)
        colours.reserveCapacity(side * side * 4)
        indices.reserveCapacity(divisions * divisions * 6)

        for row in 0...divisions {
            let z = (Float(row) / Float(divisions) - 0.5) * span
            for column in 0...divisions {
                let x = (Float(column) / Float(divisions) - 0.5) * span
                let h = height(x: x, z: z)
                let y = h < 0.03 ? -2.8 : h - 0.17
                vertices.append(SCNVector3(x, y, z))
                let hx = height(x: x + 16, z: z) - height(x: x - 16, z: z)
                let hz = height(x: x, z: z + 16) - height(x: x, z: z - 16)
                let length = max(0.0001, sqrt(hx * hx + hz * hz + 32 * 32))
                normals.append(SCNVector3(-hx / length, 32 / length, -hz / length))
                let (r, g, b) = colour(x: x, z: z, height: h)
                colours += [r, g, b, 1]
            }
        }
        for row in 0..<divisions {
            for column in 0..<divisions {
                let a = Int32(row * side + column)
                let b = a + 1
                let c = a + Int32(side)
                let d = c + 1
                indices += [a, d, b, a, c, d]
            }
        }
        let colourData = colours.withUnsafeBytes { Data($0) }
        let colourSource = SCNGeometrySource(data: colourData, semantic: .color,
                                             vectorCount: vertices.count,
                                             usesFloatComponents: true,
                                             componentsPerVector: 4,
                                             bytesPerComponent: 4,
                                             dataOffset: 0, dataStride: 16)
        let mesh = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices),
                                         SCNGeometrySource(normals: normals), colourSource],
                               elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor(white: 0.78, alpha: 1)
        material.roughness.contents = 1
        material.isDoubleSided = true
        mesh.firstMaterial = material
        return SCNNode(geometry: mesh)
    }

    func makeWater() -> SCNNode {
        let water = SCNPlane(width: 32_000, height: 32_000)
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor(red: 0.13, green: 0.40, blue: 0.48, alpha: 1)
        material.metalness.contents = 0.35
        material.roughness.contents = 0.28
        water.firstMaterial = material
        let node = SCNNode(geometry: water)
        node.eulerAngles.x = -.pi / 2
        node.position.y = -0.10
        return node
    }

    static func skyGradient() -> UIImage {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 512))
        return image.image { context in
            let colours = [
                UIColor(red: 0.20, green: 0.39, blue: 0.66, alpha: 1).cgColor,
                UIColor(red: 0.45, green: 0.66, blue: 0.83, alpha: 1).cgColor,
                UIColor(red: 0.74, green: 0.83, blue: 0.85, alpha: 1).cgColor
            ]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: colours as CFArray,
                                         locations: [0, 0.68, 1]) {
                context.cgContext.drawLinearGradient(gradient,
                    start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 512), options: [])
            }
        }
    }
}
