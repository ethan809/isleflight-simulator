import Foundation

private struct CollisionDocument: Decodable {
    let buildings: [CollisionPolygonData]
}

private struct CollisionPolygonData: Decodable {
    let points: [[Float]]
}

private struct CollisionCell: Hashable {
    let x: Int
    let z: Int
}

private struct CollisionFootprint {
    let points: [SIMD2<Float>]
    let minX: Float
    let maxX: Float
    let minZ: Float
    let maxZ: Float

    func intersects(x: Float, z: Float, radius: Float) -> Bool {
        if x < minX - radius || x > maxX + radius ||
           z < minZ - radius || z > maxZ + radius { return false }

        // Treat a car as a short capsule: polygon containment catches
        // buildings around the centre; edge clearance stops it clipping a wall.
        var inside = false
        for i in points.indices {
            let a = points[i]
            let b = points[(i + 1) % points.count]
            if (a.y > z) != (b.y > z) &&
               x < (b.x - a.x) * (z - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }

            let dx = b.x - a.x
            let dz = b.y - a.y
            let lengthSquared = max(0.0001, dx * dx + dz * dz)
            let t = max(0, min(1, ((x - a.x) * dx + (z - a.y) * dz) / lengthSquared))
            let offsetX = x - (a.x + t * dx)
            let offsetZ = z - (a.y + t * dz)
            if offsetX * offsetX + offsetZ * offsetZ <= radius * radius { return true }
        }
        return inside
    }
}

/// Collision bodies use the same actual OSM footprints that are rendered as
/// houses. A small spatial index means driving does not scan 2,400 polygons
/// every frame, even on a slower iPhone.
final class BuildingCollisions {
    private let footprints: [CollisionFootprint]
    private let cells: [CollisionCell: [Int]]
    private static let cellSize: Float = 85

    init() {
        guard let url = Bundle.main.url(forResource: "wick-buildings", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let document = try? JSONDecoder().decode(CollisionDocument.self, from: data) else {
            footprints = []
            cells = [:]
            return
        }

        var loaded: [CollisionFootprint] = []
        var indexed: [CollisionCell: [Int]] = [:]
        for building in document.buildings {
            // Match the visible polygons in MappedBuildings exactly.
            guard building.points.count >= 3, building.points.count < 26,
                  building.points.allSatisfy({ $0.count >= 2 }) else { continue }
            let vertices = building.points.map { SIMD2<Float>($0[0], $0[1]) }
            let minX = vertices.map(\.x).min() ?? 0
            let maxX = vertices.map(\.x).max() ?? 0
            let minZ = vertices.map(\.y).min() ?? 0
            let maxZ = vertices.map(\.y).max() ?? 0
            let footprint = CollisionFootprint(points: vertices, minX: minX, maxX: maxX,
                                               minZ: minZ, maxZ: maxZ)
            let index = loaded.count
            loaded.append(footprint)
            let minCellX = Int(floor((minX - 2.0) / Self.cellSize))
            let maxCellX = Int(floor((maxX + 2.0) / Self.cellSize))
            let minCellZ = Int(floor((minZ - 2.0) / Self.cellSize))
            let maxCellZ = Int(floor((maxZ + 2.0) / Self.cellSize))
            for cx in minCellX...maxCellX {
                for cz in minCellZ...maxCellZ {
                    indexed[CollisionCell(x: cx, z: cz), default: []].append(index)
                }
            }
        }
        footprints = loaded
        cells = indexed
    }

    func blocksCar(x: Float, z: Float, yaw: Float) -> Bool {
        // Check the bonnet, middle and boot as separate round contact shapes.
        let directionX = sin(yaw)
        let directionZ = cos(yaw)
        for offset in [Float(-1.45), 0, 1.45] {
            if blocksCircle(x: x + directionX * offset,
                            z: z + directionZ * offset, radius: 1.05) {
                return true
            }
        }
        return false
    }

    private func blocksCircle(x: Float, z: Float, radius: Float) -> Bool {
        let cell = CollisionCell(x: Int(floor(x / Self.cellSize)),
                                 z: Int(floor(z / Self.cellSize)))
        guard let candidates = cells[cell] else { return false }
        return candidates.contains { footprints[$0].intersects(x: x, z: z, radius: radius) }
    }
}
