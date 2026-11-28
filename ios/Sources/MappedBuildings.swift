import Foundation
import SceneKit
import UIKit

private struct MappedBuildingDocument: Decodable {
    let buildings: [MappedBuilding]
}

private struct MappedBuilding: Decodable {
    let h: Float
    let kind: Int
    let points: [[Float]]
}

private struct BuildingMesh {
    var vertices: [SCNVector3] = []
    var normals: [SCNVector3] = []
    var indices: [Int32] = []

    mutating func triangle(_ a: SCNVector3, _ b: SCNVector3, _ c: SCNVector3) {
        let base = Int32(vertices.count)
        vertices += [a, b, c]
        let ux = b.x - a.x, uy = b.y - a.y, uz = b.z - a.z
        let vx = c.x - a.x, vy = c.y - a.y, vz = c.z - a.z
        var nx = uy * vz - uz * vy
        var ny = uz * vx - ux * vz
        var nz = ux * vy - uy * vx
        let length = max(0.00001, sqrt(nx * nx + ny * ny + nz * nz))
        nx /= length; ny /= length; nz /= length
        normals += [SCNVector3(nx, ny, nz), SCNVector3(nx, ny, nz), SCNVector3(nx, ny, nz)]
        indices += [base, base + 1, base + 2]
    }

    mutating func quad(_ a: SCNVector3, _ b: SCNVector3,
                       _ c: SCNVector3, _ d: SCNVector3) {
        triangle(a, b, c)
        triangle(a, c, d)
    }

    func geometry(color: UIColor, roughness: CGFloat = 0.87,
                  metalness: CGFloat = 0.0) -> SCNGeometry? {
        guard !indices.isEmpty else { return nil }
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices),
                                             SCNGeometrySource(normals: normals)],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.metalness.contents = metalness
        material.roughness.contents = roughness
        material.isDoubleSided = true
        geometry.firstMaterial = material
        return geometry
    }
}

/// Draws actual OSM footprint polygons from the original game instead of
/// randomly placed cubes. Walls, sloping roofs and windows are batched into
/// a few meshes so thousands of real buildings remain feasible on iPhone.
enum MappedBuildings {
    static func populate(scene: SCNScene, detailGroup: SCNNode) {
        guard let url = Bundle.main.url(forResource: "wick-buildings", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let document = try? JSONDecoder().decode(MappedBuildingDocument.self, from: data) else { return }

        var walls = [BuildingMesh](repeating: BuildingMesh(), count: 4)
        var roofs = [BuildingMesh](repeating: BuildingMesh(), count: 4)
        var windows = BuildingMesh()
        var doors = BuildingMesh()

        for building in document.buildings {
            let polygon = building.points.filter { $0.count >= 2 }
            guard polygon.count >= 3, polygon.count < 26 else { continue }
            let kind = max(0, min(3, building.kind))
            let height = max(3.0, min(80.0, building.h))
            let count = polygon.count
            let x = polygon.reduce(Float(0)) { $0 + $1[0] } / Float(count)
            let z = polygon.reduce(Float(0)) { $0 + $1[1] } / Float(count)
            let highestGround = polygon.map { HighlandTerrain.shared.height(x: $0[0], z: $0[1]) }.max() ?? 0
            if highestGround < 0.03 { continue }
            let floorY = highestGround + 0.18
            let roofY = floorY + height
            let winding = polygon.enumerated().reduce(Float(0)) { result, item in
                let next = polygon[(item.offset + 1) % count]
                return result + item.element[0] * next[1] - next[0] * item.element[1]
            }
            let side: Float = winding >= 0 ? -1 : 1
            let roofRise: Float = height < 19 ? min(2.65, height * 0.20) : 0.25
            let peak = SCNVector3(x, roofY + roofRise, z)

            for index in 0..<count {
                let a = polygon[index]
                let b = polygon[(index + 1) % count]
                let ax = a[0], az = a[1], bx = b[0], bz = b[1]
                let baseA = SCNVector3(ax, HighlandTerrain.shared.height(x: ax, z: az) + 0.05, az)
                let baseB = SCNVector3(bx, HighlandTerrain.shared.height(x: bx, z: bz) + 0.05, bz)
                let topA = SCNVector3(ax, roofY, az)
                let topB = SCNVector3(bx, roofY, bz)
                walls[kind].quad(baseA, baseB, topB, topA)
                roofs[kind].triangle(topA, topB, peak)

                let dx = bx - ax, dz = bz - az
                let length = hypot(dx, dz)
                guard length > 5 else { continue }
                // Street-facing window glass on the real wall polygon.
                if hypot(x, z + 1_800) < 4_600 {
                    let nx = dz / length * 0.11 * side
                    let nz = -dx / length * 0.11 * side
                    let floors = max(1, min(3, Int(height / 3.6)))
                    let columns = min(6, Int(length / 4.2))
                    for floor in 0..<floors {
                        let y0 = floorY + Float(floor) * 3.2 + 1.15
                        if y0 + 1.5 >= roofY { continue }
                        for column in 0..<columns {
                            let t = (Float(column) + 0.5) / Float(columns)
                            let wx = ax + dx * t + nx
                            let wz = az + dz * t + nz
                            let sx = dx / length * 0.82
                            let sz = dz / length * 0.82
                            windows.quad(SCNVector3(wx - sx, y0, wz - sz),
                                         SCNVector3(wx + sx, y0, wz + sz),
                                         SCNVector3(wx + sx, y0 + 1.25, wz + sz),
                                         SCNVector3(wx - sx, y0 + 1.25, wz - sz))
                        }
                    }
                    if index == 0 && height < 18 {
                        let wx = (ax + bx) * 0.5 + nx
                        let wz = (az + bz) * 0.5 + nz
                        let sx = dx / length * 0.8
                        let sz = dz / length * 0.8
                        doors.quad(SCNVector3(wx - sx, floorY, wz - sz),
                                   SCNVector3(wx + sx, floorY, wz + sz),
                                   SCNVector3(wx + sx, floorY + 2.2, wz + sz),
                                   SCNVector3(wx - sx, floorY + 2.2, wz - sz))
                    }
                }
            }
        }

        let wallColors: [UIColor] = [
            UIColor(red: 0.69, green: 0.65, blue: 0.58, alpha: 1),
            UIColor(red: 0.61, green: 0.67, blue: 0.68, alpha: 1),
            UIColor(red: 0.68, green: 0.68, blue: 0.62, alpha: 1),
            UIColor(red: 0.76, green: 0.70, blue: 0.60, alpha: 1)
        ]
        let roofColors: [UIColor] = [
            UIColor(red: 0.41, green: 0.31, blue: 0.28, alpha: 1),
            UIColor(red: 0.33, green: 0.37, blue: 0.39, alpha: 1),
            UIColor(red: 0.37, green: 0.41, blue: 0.44, alpha: 1),
            UIColor(red: 0.39, green: 0.43, blue: 0.40, alpha: 1)
        ]
        for kind in 0..<4 {
            if let geometry = walls[kind].geometry(color: wallColors[kind]) {
                scene.rootNode.addChildNode(SCNNode(geometry: geometry))
            }
            if let geometry = roofs[kind].geometry(color: roofColors[kind], roughness: 0.95) {
                scene.rootNode.addChildNode(SCNNode(geometry: geometry))
            }
        }
        if let geometry = windows.geometry(color: UIColor(red: 0.14, green: 0.26, blue: 0.31, alpha: 1),
                                           roughness: 0.24, metalness: 0.26) {
            detailGroup.addChildNode(SCNNode(geometry: geometry))
        }
        if let geometry = doors.geometry(color: UIColor(red: 0.20, green: 0.22, blue: 0.20, alpha: 1)) {
            detailGroup.addChildNode(SCNNode(geometry: geometry))
        }
    }
}
