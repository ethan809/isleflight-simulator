import Foundation
import SceneKit
import UIKit

struct RoadDocument: Decodable {
    let origin: [Double]
    let roads: [Road]
}

struct Road: Decodable {
    let kind: Int
    let points: [[Float]]

    var width: Float {
        switch kind {
        case 0: return 12
        case 1: return 10
        case 2: return 8.5
        case 3: return 7.5
        case 4: return 6.8
        default: return 4.5
        }
    }
}

struct RoadSpawn {
    let x: Float
    let z: Float
    let yaw: Float
}

struct NativeWorld {
    let scene: SCNScene
    let roads: [Road]
    let carSpawn: RoadSpawn
    let details: SCNNode
    let buildings: BuildingCollisions
}

enum WorldBuilder {
    static func make() -> NativeWorld {
        let scene = SCNScene()
        scene.background.contents = HighlandTerrain.skyGradient()
        scene.fogColor = UIColor(red: 0.69, green: 0.79, blue: 0.81, alpha: 1)
        scene.fogStartDistance = 7000
        scene.fogEndDistance = 18000

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 385
        ambient.color = UIColor(red: 0.77, green: 0.85, blue: 1, alpha: 1)
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = 890
        sun.castsShadow = true
        sun.shadowMapSize = CGSize(width: 1024, height: 1024)
        sun.shadowRadius = 5
        let sunNode = SCNNode()
        sunNode.light = sun
        sunNode.eulerAngles = SCNVector3(-0.95, -0.55, -0.22)
        scene.rootNode.addChildNode(sunNode)

        scene.rootNode.addChildNode(HighlandTerrain.shared.makeGround())
        scene.rootNode.addChildNode(HighlandTerrain.shared.makeWater())

        let detailGroup = SCNNode()
        detailGroup.name = "World detail"
        scene.rootNode.addChildNode(detailGroup)

        let document = loadRoads()
        let roads = document?.roads ?? fallbackRoads()

        // Draw asphalt as joined continuous strips, grouped by class. The
        // shoulder is slightly wider, and the centreline is above the surface.
        for kind in 0...5 {
            let selection = roads.filter { $0.kind == kind }
            if let shoulders = ribbonGeometry(selection, extraWidth: 2.5, y: 0.035) {
                shoulders.firstMaterial = material(UIColor(red: 0.31, green: 0.31, blue: 0.29, alpha: 1))
                scene.rootNode.addChildNode(SCNNode(geometry: shoulders))
            }
            if let asphalt = ribbonGeometry(selection, extraWidth: 0, y: 0.065) {
                asphalt.firstMaterial = material(kind == 5
                    ? UIColor(red: 0.43, green: 0.41, blue: 0.35, alpha: 1)
                    : UIColor(red: 0.17, green: 0.19, blue: 0.21, alpha: 1))
                scene.rootNode.addChildNode(SCNNode(geometry: asphalt))
            }
        }

        if let markings = laneMarkings(roads) {
            markings.firstMaterial = material(UIColor(red: 0.92, green: 0.87, blue: 0.68, alpha: 1), emission: 0.08)
            detailGroup.addChildNode(SCNNode(geometry: markings))
        }

        addAirport(to: scene)
        MappedBuildings.populate(scene: scene, detailGroup: detailGroup)
        addTrees(roads: roads, to: detailGroup)

        return NativeWorld(scene: scene, roads: roads,
                           carSpawn: findRoadSpawn(roads: roads), details: detailGroup,
                           buildings: BuildingCollisions())
    }

    private static func loadRoads() -> RoadDocument? {
        guard let url = Bundle.main.url(forResource: "wick-roads", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(RoadDocument.self, from: data)
    }

    private static func fallbackRoads() -> [Road] {
        [Road(kind: 1, points: [[0, -4000], [0, 4000]]),
         Road(kind: 2, points: [[-4000, -2000], [4000, -2000]])]
    }

    private static func material(_ color: UIColor, roughness: CGFloat = 0.85,
                                 emission: CGFloat = 0) -> SCNMaterial {
        let result = SCNMaterial()
        result.lightingModel = .physicallyBased
        result.diffuse.contents = color
        result.roughness.contents = roughness
        if emission > 0 {
            result.emission.contents = color.withAlphaComponent(emission)
        }
        result.isDoubleSided = true
        return result
    }

    private static func ribbonGeometry(_ lines: [Road], extraWidth: Float,
                                       y: Float) -> SCNGeometry? {
        var vertices: [SCNVector3] = []
        var indices: [Int32] = []
        for road in lines where road.points.count > 1 {
            let base = Int32(vertices.count)
            let count = road.points.count
            for i in 0..<count {
                let p = road.points[i]
                guard p.count >= 2 else { continue }
                let previous = road.points[max(0, i - 1)]
                let next = road.points[min(count - 1, i + 1)]
                let dx = next[0] - previous[0]
                let dz = next[1] - previous[1]
                let length = max(0.001, hypot(dx, dz))
                let half = (road.width + extraWidth) * 0.5
                let nx = -dz / length * half
                let nz = dx / length * half
                let leftX = p[0] + nx, leftZ = p[1] + nz
                let rightX = p[0] - nx, rightZ = p[1] - nz
                vertices.append(SCNVector3(leftX,
                                            HighlandTerrain.shared.height(x: leftX, z: leftZ) + y + 0.15,
                                            leftZ))
                vertices.append(SCNVector3(rightX,
                                            HighlandTerrain.shared.height(x: rightX, z: rightZ) + y + 0.15,
                                            rightZ))
                if i > 0 {
                    let n = base + Int32(i * 2)
                    indices += [n - 2, n - 1, n, n, n - 1, n + 1]
                }
            }
        }
        guard !indices.isEmpty else { return nil }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: vertices)],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }

    private static func laneMarkings(_ lines: [Road]) -> SCNGeometry? {
        var vertices: [SCNVector3] = []
        var indices: [Int32] = []
        for road in lines where road.kind < 5 && road.points.count > 1 {
            for pair in zip(road.points, road.points.dropFirst()) {
                let a = pair.0
                let b = pair.1
                let dx = b[0] - a[0]
                let dz = b[1] - a[1]
                let distance = hypot(dx, dz)
                guard distance > 0.3 else { continue }
                let ux = dx / distance
                let uz = dz / distance
                let nx = -uz * 0.095
                let nz = ux * 0.095
                let spacing: Float = 13
                var offset: Float = 2
                while offset < distance {
                    let end = min(distance, offset + 4)
                    let ax = a[0] + ux * offset
                    let az = a[1] + uz * offset
                    let bx = a[0] + ux * end
                    let bz = a[1] + uz * end
                    let index = Int32(vertices.count)
                    let points: [(Float, Float)] = [(ax + nx, az + nz), (ax - nx, az - nz),
                                                    (bx + nx, bz + nz), (bx - nx, bz - nz)]
                    vertices += points.map { point in
                        let px = point.0, pz = point.1
                        return SCNVector3(px, HighlandTerrain.shared.height(x: px, z: pz) + 0.25, pz)
                    }
                    indices += [index, index + 1, index + 2,
                                index + 2, index + 1, index + 3]
                    offset += spacing
                }
            }
        }
        guard !indices.isEmpty else { return nil }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: vertices)],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }

    private static func addAirport(to scene: SCNScene) {
        // Runway 13/31 near Wick Airport. This is a simple native airport
        // visual; the street network is the actual map-derived geometry.
        let runway = SCNBox(width: 48, height: 0.09, length: 1540, chamferRadius: 0)
        runway.firstMaterial = material(UIColor(red: 0.14, green: 0.15, blue: 0.16, alpha: 1))
        let runwayNode = SCNNode(geometry: runway)
        runwayNode.position = SCNVector3(0, HighlandTerrain.shared.height(x: 0, z: 0) + 0.12, 0)
        runwayNode.eulerAngles.y = 0
        scene.rootNode.addChildNode(runwayNode)

        for i in -11...11 {
            let stripe = SCNBox(width: 1.2, height: 0.10, length: 17, chamferRadius: 0)
            stripe.firstMaterial = material(.white)
            let marker = SCNNode(geometry: stripe)
            marker.position = SCNVector3(0, 0.11, Float(i) * 62)
            runwayNode.addChildNode(marker)
        }

        let apron = SCNBox(width: 210, height: 0.06, length: 115, chamferRadius: 0)
        apron.firstMaterial = material(UIColor(red: 0.35, green: 0.37, blue: 0.37, alpha: 1))
        let apronNode = SCNNode(geometry: apron)
        apronNode.position = SCNVector3(180, HighlandTerrain.shared.height(x: 180, z: 110) + 0.10, 110)
        scene.rootNode.addChildNode(apronNode)

        let terminal = SCNBox(width: 82, height: 11, length: 27, chamferRadius: 0.3)
        terminal.firstMaterial = material(UIColor(red: 0.63, green: 0.67, blue: 0.68, alpha: 1))
        let building = SCNNode(geometry: terminal)
        building.position = SCNVector3(215, HighlandTerrain.shared.height(x: 215, z: 182) + 5.6, 182)
        scene.rootNode.addChildNode(building)
    }

    private static func addTrees(roads: [Road], to parent: SCNNode) {
        let branches = material(UIColor(red: 0.13, green: 0.26, blue: 0.16, alpha: 1))
        let trunks = material(UIColor(red: 0.25, green: 0.18, blue: 0.13, alpha: 1))
        let crown = SCNCone(topRadius: 0, bottomRadius: 2.1, height: 8.5)
        crown.firstMaterial = branches
        let trunk = SCNCylinder(radius: 0.29, height: 3.2)
        trunk.firstMaterial = trunks
        var seed: UInt32 = 0x74a2b5de
        func random() -> Float {
            seed = 1664525 &* seed &+ 1013904223
            return Float(seed) / Float(UInt32.max)
        }
        var added = 0
        for _ in 0..<950 {
            if added >= 220 { break }
            let x = (random() - 0.5) * 17_000
            let z = (random() - 0.5) * 17_000
            let y = HighlandTerrain.shared.height(x: x, z: z)
            if y < 3 || y > 160 || hypot(x, z) < 1200 { continue }
            if distanceToRoad(x: x, z: z, roads: roads) < 13 { continue }
            let tree = SCNNode(geometry: crown)
            let height = 0.7 + random() * 0.8
            tree.scale = SCNVector3(height, height, height)
            tree.position = SCNVector3(x, y + 5.0 * height, z)
            parent.addChildNode(tree)
            let stem = SCNNode(geometry: trunk)
            stem.scale = SCNVector3(1, height, 1)
            stem.position = SCNVector3(x, y + 1.6 * height, z)
            parent.addChildNode(stem)
            added += 1
        }
    }

    private static func addScenery(roads: [Road], to parent: SCNNode) {
        let houseColors: [UIColor] = [
            UIColor(red: 0.66, green: 0.64, blue: 0.59, alpha: 1),
            UIColor(red: 0.73, green: 0.68, blue: 0.57, alpha: 1),
            UIColor(red: 0.49, green: 0.55, blue: 0.54, alpha: 1),
            UIColor(red: 0.76, green: 0.75, blue: 0.68, alpha: 1)
        ]
        var count = 0
        for road in roads where road.kind < 5 && road.points.count > 2 {
            for (i, point) in road.points.enumerated() where i % 4 == 0 {
                if count > 390 { return }
                guard point.count >= 2 else { continue }
                // Cluster buildings around Wick town, not over the runway.
                if hypot(point[0], point[1] + 1850) > 2350 { continue }
                if hypot(point[0], point[1]) < 750 { continue }
                let seed = abs(Int(point[0] * 13 + point[1] * 7))
                if seed % 4 == 0 { continue }
                let next = road.points[min(i + 1, road.points.count - 1)]
                let dx = next[0] - point[0]
                let dz = next[1] - point[1]
                let norm = max(hypot(dx, dz), 0.01)
                let side: Float = seed % 2 == 0 ? 1 : -1
                let offset = Float(16 + seed % 19)
                let x = point[0] - dz / norm * offset * side
                let z = point[1] + dx / norm * offset * side
                let height = CGFloat(6 + seed % 17)
                let geometry = SCNBox(width: CGFloat(10 + seed % 9), height: height,
                                      length: CGFloat(9 + seed % 8), chamferRadius: 0.45)
                geometry.firstMaterial = material(houseColors[seed % houseColors.count])
                let node = SCNNode(geometry: geometry)
                node.position = SCNVector3(x, Float(height) / 2, z)
                node.eulerAngles.y = atan2(dx, dz)
                parent.addChildNode(node)
                count += 1
            }
        }
    }

    private static func findRoadSpawn(roads: [Road]) -> RoadSpawn {
        var best: (distance: Float, spawn: RoadSpawn)?
        // Start on the actual main approach to Wick, where the camera, vehicle
        // and first stretch of road have open space. A town-centre start put
        // the camera inside nearby OSM buildings, obscuring the whole screen.
        let targetX: Float = -125
        let targetZ: Float = -1277
        for road in roads where road.kind <= 1 {
            for (a, b) in zip(road.points, road.points.dropFirst()) {
                let dx = b[0] - a[0]
                let dz = b[1] - a[1]
                let length2 = dx * dx + dz * dz
                guard length2 > 1 else { continue }
                let t = max(0, min(1, ((targetX - a[0]) * dx + (targetZ - a[1]) * dz) / length2))
                let x = a[0] + t * dx
                let z = a[1] + t * dz
                let distance = hypot(x - targetX, z - targetZ)
                if distance < (best?.distance ?? .greatestFiniteMagnitude) {
                    var yaw = atan2(-dx, -dz)
                    // Point toward Wick town (south) when the road allows it.
                    if cos(yaw) < 0 { yaw += .pi }
                    best = (distance, RoadSpawn(x: x, z: z, yaw: yaw))
                }
            }
        }
        return best?.spawn ?? RoadSpawn(x: -125, z: -1277, yaw: 0)
    }

    static func distanceToRoad(x: Float, z: Float, roads: [Road]) -> Float {
        var best: Float = .greatestFiniteMagnitude
        for road in roads {
            let roughMargin: Float = 80
            for (a, b) in zip(road.points, road.points.dropFirst()) {
                // A long road segment can pass directly under the car while
                // both endpoints are more than 80 m away. Test the segment's
                // bounds, not just its endpoints, or it reads OFF ROAD while
                // the car is visibly on the centreline.
                if x < min(a[0], b[0]) - roughMargin ||
                   x > max(a[0], b[0]) + roughMargin ||
                   z < min(a[1], b[1]) - roughMargin ||
                   z > max(a[1], b[1]) + roughMargin { continue }
                let dx = b[0] - a[0]
                let dz = b[1] - a[1]
                let length2 = dx * dx + dz * dz
                if length2 < 0.001 { continue }
                let t = max(0, min(1, ((x - a[0]) * dx + (z - a[1]) * dz) / length2))
                let d = hypot(x - (a[0] + t * dx), z - (a[1] + t * dz)) - road.width / 2
                best = min(best, d)
            }
        }
        return best
    }
}
