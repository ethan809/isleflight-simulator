import Foundation
import SwiftUI
import SceneKit

enum GameMode: Equatable {
    case flight
    case driving
}

enum GameButton {
    case accelerate
    case brake
    case throttleUp
    case throttleDown
}

enum AircraftChoice: String, CaseIterable, Identifiable {
    case boeing737 = "Boeing 737-800"
    case airbusA320 = "Airbus A320"
    case concorde = "Concorde"
    case f16 = "F-16 Fighting Falcon"

    var id: String { rawValue }
    var asset: String {
        switch self {
        case .boeing737: return "plane"
        case .airbusA320: return "a320"
        case .concorde: return "concorde"
        case .f16: return "f16"
        }
    }
    var modelYaw: Float {
        switch self {
        // The model sources are oriented differently. Keep each nose pointed
        // along the physics direction (-Z) so the chase view sees the tail.
        case .boeing737: return -.pi / 2
        case .airbusA320: return .pi / 2
        case .concorde: return -.pi / 2
        case .f16: return .pi
        }
    }
    var startSpeed: Float {
        switch self {
        case .boeing737, .airbusA320: return 67
        case .concorde: return 120
        case .f16: return 105
        }
    }
    var chaseDistance: Float {
        switch self {
        case .boeing737, .airbusA320: return 59
        case .concorde: return 95
        case .f16: return 37
        }
    }
}

enum CarChoice: String, CaseIterable, Identifiable {
    case supercar = "Supercar"
    case sedan = "Family Sedan"
    case hatchback = "Hatchback"
    case suv = "SUV"

    var id: String { rawValue }
    var asset: String {
        switch self {
        case .supercar: return "car"
        case .sedan: return "sedan"
        case .hatchback: return "hatchback"
        case .suv: return "suv"
        }
    }
    var acceleration: Float {
        switch self {
        case .supercar: return 10.5
        case .sedan: return 6.2
        case .hatchback: return 6.7
        case .suv: return 5.9
        }
    }
}

private struct PlayerInput {
    var x: Float = 0
    var y: Float = 0
    var accelerate = false
    var brake = false
    var throttleUp = false
    var throttleDown = false
}

/// SceneKit renders with Apple's native 3D engine. There is no WebKit component.
final class GameEngine: NSObject, ObservableObject, SCNSceneRendererDelegate {
    @Published private(set) var mode: GameMode = .flight
    @Published private(set) var speedText = "0 KT"
    @Published private(set) var altitudeText = "ALT 120 M"
    @Published private(set) var throttleText = "THR 62%"
    @Published private(set) var surfaceText = "ON ROAD"

    let scene: SCNScene
    let camera = SCNNode()
    let nearby = NearbySession()

    private let world: NativeWorld
    private var aircraft: SCNNode
    private var car: SCNNode
    private let inputLock = NSLock()
    private var input = PlayerInput()
    private var requestedMode: GameMode?
    private var requestedAircraft: AircraftChoice?
    private var requestedCar: CarChoice?
    private var requestedQuality: GraphicsQuality?
    private var paused = true
    private var latestPeers: [String: PeerTransform] = [:]
    private var disconnectedPeerNames = Set<String>()
    private var peerNodes: [String: (plane: SCNNode, car: SCNNode)] = [:]
    private var lastPeerSyncTime: TimeInterval = 0

    // All simulation state is owned by SceneKit's update callback.
    private var activeMode: GameMode = .flight
    private var activeAircraft: AircraftChoice = .boeing737
    private var activeCar: CarChoice = .supercar
    private var lastFrameTime: TimeInterval = 0
    private var lastHUDTime: TimeInterval = 0
    private var cameraStyle = 0
    private var requestedCameraChange = false
    private var heading: Float = 0
    private var flightPitch: Float = 0
    private var flightBank: Float = 0
    private var throttle: Float = 0.62
    private var airspeed: Float = 67
    private var verticalSpeed: Float = 0
    private var carSpeed: Float = 0
    private var carSteering: Float = 0
    private var carSuspensionVelocity: Float = 0
    private var carPitch: Float = 0
    private var carLateralSlip: Float = 0
    private var carPosition = SCNVector3Zero
    private var planePosition = SCNVector3(0, 163, 0)
    private var roadCheckTime: Float = 0
    private var onRoad = true

    override init() {
        let built = WorldBuilder.make()
        world = built
        scene = built.scene
        aircraft = Self.loadVehicle("plane", fallback: Self.fallbackPlane(), modelYaw: -.pi / 2)
        car = Self.loadVehicle("car", fallback: Self.fallbackCar(), modelYaw: .pi)
        super.init()

        scene.rootNode.addChildNode(aircraft)
        scene.rootNode.addChildNode(car)
        aircraft.castsShadow = true
        car.castsShadow = true
        car.isHidden = true

        let cameraComponent = SCNCamera()
        cameraComponent.fieldOfView = 64
        cameraComponent.zNear = 0.15
        cameraComponent.zFar = 14000
        camera.camera = cameraComponent
        scene.rootNode.addChildNode(camera)
        reset(to: .flight)

        nearby.onTransform = { [weak self] name, transform in
            guard let self else { return }
            self.inputLock.lock()
            self.latestPeers[name] = transform
            self.disconnectedPeerNames.remove(name)
            self.inputLock.unlock()
        }
        nearby.onDisconnect = { [weak self] name in
            guard let self else { return }
            self.inputLock.lock()
            self.latestPeers.removeValue(forKey: name)
            self.disconnectedPeerNames.insert(name)
            self.inputLock.unlock()
        }
    }

    func start(_ selected: GameMode, aircraft chosenAircraft: AircraftChoice = .boeing737,
               car chosenCar: CarChoice = .supercar) {
        mode = selected
        inputLock.lock()
        input = PlayerInput()
        requestedMode = selected
        requestedAircraft = chosenAircraft
        requestedCar = chosenCar
        paused = false
        inputLock.unlock()
    }

    func pause() {
        inputLock.lock()
        paused = true
        input = PlayerInput()
        inputLock.unlock()
    }

    func setJoystick(x: Float, y: Float) {
        inputLock.lock()
        input.x = max(-1, min(1, x))
        input.y = max(-1, min(1, y))
        inputLock.unlock()
    }

    func setButton(_ key: GameButton, pressed: Bool) {
        inputLock.lock()
        switch key {
        case .accelerate: input.accelerate = pressed
        case .brake: input.brake = pressed
        case .throttleUp: input.throttleUp = pressed
        case .throttleDown: input.throttleDown = pressed
        }
        inputLock.unlock()
    }

    func cycleCamera() {
        inputLock.lock()
        requestedCameraChange = true
        inputLock.unlock()
    }

    func setQuality(_ quality: GraphicsQuality) {
        inputLock.lock()
        requestedQuality = quality
        inputLock.unlock()
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        guard lastFrameTime > 0 else {
            lastFrameTime = time
            return
        }
        let dt = Float(max(0.001, min(0.05, time - lastFrameTime)))
        lastFrameTime = time

        inputLock.lock()
        let state = input
        let modeChange = requestedMode
        let aircraftChange = requestedAircraft
        let carChange = requestedCar
        let qualityChange = requestedQuality
        let changeCamera = requestedCameraChange
        let isPaused = paused
        let peerUpdates = latestPeers
        let lostPeers = disconnectedPeerNames
        requestedMode = nil
        requestedAircraft = nil
        requestedCar = nil
        requestedQuality = nil
        requestedCameraChange = false
        disconnectedPeerNames.removeAll()
        inputLock.unlock()

        if let aircraftChange, aircraftChange != activeAircraft {
            activeAircraft = aircraftChange
            aircraft.removeFromParentNode()
            aircraft = Self.loadVehicle(aircraftChange.asset, fallback: Self.fallbackPlane(),
                                        modelYaw: aircraftChange.modelYaw)
            scene.rootNode.addChildNode(aircraft)
        }
        if let carChange, carChange != activeCar {
            activeCar = carChange
            car.removeFromParentNode()
            car = Self.loadVehicle(carChange.asset, fallback: Self.fallbackCar(), modelYaw: .pi)
            scene.rootNode.addChildNode(car)
        }
        if let modeChange { reset(to: modeChange) }
        if let qualityChange { world.details.isHidden = qualityChange == .low }
        if changeCamera { cameraStyle = (cameraStyle + 1) % 3 }
        for peer in lostPeers {
            peerNodes[peer]?.plane.removeFromParentNode()
            peerNodes[peer]?.car.removeFromParentNode()
            peerNodes.removeValue(forKey: peer)
        }
        updateRemotePeers(peerUpdates, dt: dt)
        guard !isPaused else { return }

        switch activeMode {
        case .flight: updateFlight(state, dt: dt)
        case .driving: updateCar(state, dt: dt)
        }

        updateCamera(dt: dt)
        if time - lastPeerSyncTime > 0.12 {
            lastPeerSyncTime = time
            let flight = activeMode == .flight
            let position = flight ? planePosition : carPosition
            nearby.send(PeerTransform(flying: flight,
                                      x: position.x, y: position.y, z: position.z,
                                      yaw: heading,
                                      pitch: flight ? flightPitch : 0,
                                      bank: flight ? flightBank : 0))
        }
        if time - lastHUDTime > 0.16 {
            lastHUDTime = time
            let speed = activeMode == .flight ? Int(max(0, airspeed) * 1.94384) : Int(abs(carSpeed) * 3.6)
            let speedLabel = "\(speed) \(activeMode == .flight ? "KT" : "KM/H")"
            let altLabel = "ALT \(Int(max(0, planePosition.y))) M"
            let powerLabel = "THR \(Int(throttle * 100))%"
            let roadLabel = onRoad ? "ON ROAD" : "OFF ROAD"
            DispatchQueue.main.async { [weak self] in
                self?.speedText = speedLabel
                self?.altitudeText = altLabel
                self?.throttleText = powerLabel
                self?.surfaceText = roadLabel
            }
        }
    }

    private func updateRemotePeers(_ updates: [String: PeerTransform], dt: Float) {
        for (name, data) in updates {
            let nodes: (plane: SCNNode, car: SCNNode)
            if let existing = peerNodes[name] {
                nodes = existing
            } else {
                let remotePlane = aircraft.clone()
                let remoteCar = car.clone()
                remotePlane.opacity = 0.79
                remoteCar.opacity = 0.79
                scene.rootNode.addChildNode(remotePlane)
                scene.rootNode.addChildNode(remoteCar)
                peerNodes[name] = (remotePlane, remoteCar)
                nodes = (remotePlane, remoteCar)
                remotePlane.position = SCNVector3(data.x, data.y, data.z)
                remoteCar.position = SCNVector3(data.x, data.y, data.z)
            }

            nodes.plane.isHidden = !data.flying
            nodes.car.isHidden = data.flying
            let visible = data.flying ? nodes.plane : nodes.car
            let alpha = min(1, dt * 10)
            let wanted = SCNVector3(data.x, data.y, data.z)
            visible.position = SCNVector3(visible.position.x + (wanted.x - visible.position.x) * alpha,
                                          visible.position.y + (wanted.y - visible.position.y) * alpha,
                                          visible.position.z + (wanted.z - visible.position.z) * alpha)
            visible.eulerAngles = SCNVector3(data.pitch, data.yaw, data.bank)
        }
    }

    private func reset(to newMode: GameMode) {
        activeMode = newMode
        cameraStyle = 0
        if newMode == .flight {
            heading = 0
            flightPitch = 0
            flightBank = 0
            throttle = 0.62
            airspeed = activeAircraft.startSpeed
            verticalSpeed = 0
            planePosition = SCNVector3(0, HighlandTerrain.shared.height(x: 0, z: 0) + 125, 0)
            aircraft.position = planePosition
            aircraft.eulerAngles = SCNVector3(0, heading, 0)
            aircraft.isHidden = false
            car.isHidden = true
        } else {
            let spawn = world.carSpawn
            heading = spawn.yaw
            carSpeed = 0
            carSteering = 0
            carSuspensionVelocity = 0
            carPitch = 0
            carLateralSlip = 0
            roadCheckTime = 0
            onRoad = true
            carPosition = SCNVector3(spawn.x,
                                     HighlandTerrain.shared.height(x: spawn.x, z: spawn.z) + 0.16,
                                     spawn.z)
            car.position = carPosition
            car.eulerAngles = SCNVector3(0, heading, 0)
            car.isHidden = false
            aircraft.isHidden = true
        }
        // Snap camera on mode transitions to avoid flying across the entire map.
        let target = newMode == .flight ? planePosition : carPosition
        let distance: Float = newMode == .flight ? activeAircraft.chaseDistance : 11
        camera.position = SCNVector3(target.x + sin(heading) * distance,
                                    target.y + (newMode == .flight ? 25 : 5),
                                    target.z + cos(heading) * distance)
        camera.look(at: target)
    }

    private func updateFlight(_ state: PlayerInput, dt: Float) {
        if state.throttleUp { throttle = min(1, throttle + dt * 0.40) }
        if state.throttleDown { throttle = max(0, throttle - dt * 0.40) }

        // Smoothed flight controls give a sense of mass. Pulling down on the
        // visual joystick increases pitch; moving right rolls right.
        let targetPitch = -state.y * 0.33
        let targetBank = -state.x * 0.80
        let smoothing = min(1, dt * 1.65)
        flightPitch += (targetPitch - flightPitch) * smoothing
        flightBank += (targetBank - flightBank) * smoothing

        // A compact lift/drag model with stall onset, bank-induced turns,
        // gravity and climb drag. It is separate from the webpage physics.
        let angleOfAttack = flightPitch - atan2(verticalSpeed, max(airspeed, 1))
        let liftCoefficient = max(0.12, min(1.65, 0.93 + angleOfAttack * 2.8))
        let relativeSpeed = airspeed / activeAircraft.startSpeed
        let lift = 9.81 * liftCoefficient * relativeSpeed * relativeSpeed * cos(flightBank)
        let dragRatio = airspeed / activeAircraft.startSpeed
        let drag = 4.25 * dragRatio * dragRatio + 0.95
        let thrust = throttle * 12.0
        airspeed = max(14, min(190, airspeed + (thrust - drag - 9.81 * sin(flightPitch)) * dt))
        verticalSpeed += (lift - 9.81 - verticalSpeed * 1.8) * dt
        verticalSpeed = max(-55, min(55, verticalSpeed))
        heading += (-sin(flightBank)) * (9.81 / max(airspeed, 25)) * dt

        let horizontal = airspeed * cos(flightPitch)
        planePosition.x -= sin(heading) * horizontal * dt
        planePosition.z -= cos(heading) * horizontal * dt
        planePosition.y += verticalSpeed * dt

        // Landing and low-speed ground movement without tunnelling below land.
        let ground = HighlandTerrain.shared.height(x: planePosition.x, z: planePosition.z)
        if planePosition.y < ground + 3.5 {
            planePosition.y = ground + 3.5
            verticalSpeed = max(0, verticalSpeed) * 0.20
            airspeed *= max(0.4, 1 - dt * 0.11)
        }

        aircraft.position = planePosition
        aircraft.eulerAngles = SCNVector3(flightPitch, heading, flightBank)
    }

    private func updateCar(_ state: PlayerInput, dt: Float) {
        roadCheckTime -= dt
        if roadCheckTime <= 0 {
            roadCheckTime = 0.2
            onRoad = WorldBuilder.distanceToRoad(x: carPosition.x, z: carPosition.z,
                                                  roads: world.roads) < 3.3
        }

        let traction: Float = onRoad ? 1 : 0.45
        let acceleration: Float = onRoad ? activeCar.acceleration : activeCar.acceleration * 0.45
        let maxSpeed: Float = onRoad ? 60 : 24

        if state.accelerate {
            carSpeed += acceleration * dt
        } else if carSpeed > 0 {
            carSpeed = max(0, carSpeed - (1.2 + abs(carSpeed) * 0.037) * dt)
        } else if carSpeed < 0 {
            carSpeed = min(0, carSpeed + 2.0 * dt)
        }

        if state.brake {
            if carSpeed > 0.25 {
                carSpeed = max(0, carSpeed - 22 * traction * dt)
            } else {
                carSpeed = max(-8, carSpeed - 5 * dt)
            }
        }
        carSpeed = max(-8, min(maxSpeed, carSpeed))

        // Speed-sensitive bicycle steering, with smooth rack response.
        let steeringLimit = max(0.18, 0.54 - abs(carSpeed) * 0.005)
        let targetSteering = state.x * steeringLimit
        carSteering += (targetSteering - carSteering) * min(1, dt * 6)
        let wheelbase: Float = 2.8
        let yawRate = carSpeed / wheelbase * tan(carSteering) * traction
        heading -= yawRate * dt

        // Gentle lateral loss of grip at high speeds is represented by lower
        // off-road traction and an extra drag penalty instead of instant stops.
        if !onRoad {
            carSpeed *= max(0, 1 - dt * (0.75 + abs(carSteering) * 1.6))
        }

        // Lateral slip reacts to tyre grip rather than snapping the body to
        // each steering direction. Off-road tyres recover more slowly.
        let wantedSlip = -carSteering * carSpeed * (onRoad ? 0.018 : 0.060)
        carLateralSlip += (wantedSlip - carLateralSlip) * min(1, dt * (onRoad ? 3.8 : 1.0))
        let stepX = (-sin(heading) * carSpeed + cos(heading) * carLateralSlip) * dt
        let stepZ = (-cos(heading) * carSpeed - sin(heading) * carLateralSlip) * dt
        let proposedX = carPosition.x + stepX
        let proposedZ = carPosition.z + stepZ

        if !world.buildings.blocksCar(x: proposedX, z: proposedZ, yaw: heading) {
            carPosition.x = proposedX
            carPosition.z = proposedZ
        } else {
            // Let the tyres slide alongside a wall, but never drive through
            // houses. A direct impact quickly loses momentum.
            let canSlideX = !world.buildings.blocksCar(x: proposedX, z: carPosition.z,
                                                        yaw: heading)
            let canSlideZ = !world.buildings.blocksCar(x: carPosition.x, z: proposedZ,
                                                        yaw: heading)
            if canSlideX { carPosition.x = proposedX }
            if canSlideZ { carPosition.z = proposedZ }
            carSpeed *= (canSlideX || canSlideZ) ? 0.7 : 0.14
            carLateralSlip *= 0.25
        }

        // A damped suspension follows the real elevation surface without the
        // abrupt vertical jumps that appeared when driving over road slopes.
        let roadY = HighlandTerrain.shared.height(x: carPosition.x, z: carPosition.z) + 0.16
        carSuspensionVelocity += ((roadY - carPosition.y) * 45 - carSuspensionVelocity * 9) * dt
        carPosition.y += carSuspensionVelocity * dt
        let frontX = carPosition.x - sin(heading) * 2.1
        let frontZ = carPosition.z - cos(heading) * 2.1
        let rearX = carPosition.x + sin(heading) * 2.1
        let rearZ = carPosition.z + cos(heading) * 2.1
        let frontY = HighlandTerrain.shared.height(x: frontX, z: frontZ)
        let rearY = HighlandTerrain.shared.height(x: rearX, z: rearZ)
        let slope = atan2(frontY - rearY, 4.2)
        carPitch += (slope - carPitch) * min(1, dt * 7)
        car.position = carPosition
        let bodyRoll = -carSteering * min(0.10, abs(carSpeed) * 0.003)
        car.eulerAngles = SCNVector3(carPitch, heading, bodyRoll)
    }

    private func updateCamera(dt: Float) {
        let flight = activeMode == .flight
        let position = flight ? planePosition : carPosition
        let distance: Float
        let elevation: Float
        switch (flight, cameraStyle) {
        case (true, 0): distance = activeAircraft.chaseDistance; elevation = 24
        case (true, 1): distance = 2; elevation = 4.3
        case (true, _): distance = activeAircraft.chaseDistance * 1.75; elevation = 95
        case (false, 0): distance = 12; elevation = 5
        case (false, 1): distance = -1.7; elevation = 1.85
        case (false, _): distance = 24; elevation = 27
        }
        let x = position.x + sin(heading) * distance
        let z = position.z + cos(heading) * distance
        let wanted = SCNVector3(x, position.y + elevation, z)
        let factor = min(1, dt * (cameraStyle == 1 ? 8 : 4.5))
        camera.position = SCNVector3(camera.position.x + (wanted.x - camera.position.x) * factor,
                                     camera.position.y + (wanted.y - camera.position.y) * factor,
                                     camera.position.z + (wanted.z - camera.position.z) * factor)
        let lookAhead: Float = flight ? 30 : 7
        camera.look(at: SCNVector3(position.x - sin(heading) * lookAhead,
                                  position.y + (flight ? 1 : 1.3),
                                  position.z - cos(heading) * lookAhead))
    }

    private static func loadVehicle(_ name: String, fallback: SCNNode,
                                    modelYaw: Float = 0) -> SCNNode {
        let paths = ["Models/\(name).obj", "\(name).obj"]
        for path in paths {
            guard let scene = SCNScene(named: path) else { continue }
            let root = SCNNode()
            let model = SCNNode()
            model.eulerAngles.y = modelYaw
            for child in scene.rootNode.childNodes {
                child.removeFromParentNode()
                model.addChildNode(child)
            }
            if !model.childNodes.isEmpty {
                root.addChildNode(model)
                return root
            }
        }
        return fallback
    }

    private static func matte(_ color: UIColor, metalness: CGFloat = 0.1) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.metalness.contents = metalness
        material.roughness.contents = 0.5
        return material
    }

    private static func fallbackPlane() -> SCNNode {
        let result = SCNNode()
        let white = matte(UIColor(red: 0.88, green: 0.93, blue: 0.95, alpha: 1), metalness: 0.3)
        let blue = matte(UIColor(red: 0.15, green: 0.34, blue: 0.48, alpha: 1))
        let fuselage = SCNCylinder(radius: 2.1, height: 31)
        fuselage.firstMaterial = white
        let body = SCNNode(geometry: fuselage)
        body.eulerAngles.x = .pi / 2
        result.addChildNode(body)
        let wings = SCNBox(width: 33, height: 0.32, length: 5.6, chamferRadius: 0.3)
        wings.firstMaterial = white
        let wing = SCNNode(geometry: wings)
        result.addChildNode(wing)
        let tail = SCNBox(width: 12, height: 0.28, length: 3.3, chamferRadius: 0.2)
        tail.firstMaterial = white
        let tailNode = SCNNode(geometry: tail)
        tailNode.position.z = 11
        result.addChildNode(tailNode)
        let fin = SCNBox(width: 0.4, height: 5, length: 5, chamferRadius: 0.2)
        fin.firstMaterial = blue
        let finNode = SCNNode(geometry: fin)
        finNode.position = SCNVector3(0, 2.5, 11)
        result.addChildNode(finNode)
        return result
    }

    private static func fallbackCar() -> SCNNode {
        let result = SCNNode()
        let body = SCNBox(width: 2.1, height: 0.68, length: 4.4, chamferRadius: 0.25)
        body.firstMaterial = matte(UIColor(red: 0.1, green: 0.61, blue: 0.87, alpha: 1), metalness: 0.65)
        let bodyNode = SCNNode(geometry: body)
        bodyNode.position.y = 0.78
        result.addChildNode(bodyNode)
        let roof = SCNBox(width: 1.73, height: 0.78, length: 2.15, chamferRadius: 0.35)
        roof.firstMaterial = matte(UIColor(red: 0.08, green: 0.18, blue: 0.25, alpha: 1))
        let roofNode = SCNNode(geometry: roof)
        roofNode.position = SCNVector3(0, 1.42, 0.18)
        result.addChildNode(roofNode)
        for x: Float in [-1.05, 1.05] {
            for z: Float in [-1.4, 1.4] {
                let wheel = SCNCylinder(radius: 0.37, height: 0.23)
                wheel.firstMaterial = matte(.darkGray)
                let node = SCNNode(geometry: wheel)
                node.eulerAngles.z = .pi / 2
                node.position = SCNVector3(x, 0.36, z)
                result.addChildNode(node)
            }
        }
        return result
    }
}
