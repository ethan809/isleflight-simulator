import Foundation

private func flightClamp(_ value: Float, _ lower: Float, _ upper: Float) -> Float {
    min(upper, max(lower, value))
}

private func flightMix(_ a: Float, _ b: Float, _ factor: Float) -> Float {
    a + (b - a) * factor
}

private func flightWrap(_ angle: Float) -> Float { atan2(sin(angle), cos(angle)) }

struct BrowserFlightInput {
    var roll: Float = 0
    var pitch: Float = 0
    var rudder: Float = 0
    var throttle: Float = 0
    var wheelBrake = false
}

/// Flight state and units intentionally match `plane` from browser index.html.
/// Its X/Z axis is converted only when drawing in SceneKit (native Z = -Z).
struct BrowserFlightState {
    var x: Float = 0
    var z: Float = 0
    var y: Float = 150
    var speed: Float = 67
    var heading: Float = 0
    var bank: Float = 0
    var pitch: Float = 0
    var pitchRate: Float = 0
    var rollRate: Float = 0
    var loadFactor: Float = 1
    var flap: Float = 0.5
    var flapTarget: Float = 1
    var air = true
    var stalled = false
    var stallMargin: Float = 10
    var throttle: Float = 0.62
    var power: Float = 0.62
    var vs: Float = 0
    var gear: Float = 1
    var gearTarget: Float = 1
    var gearHP: Float = 100
    var wingL: Float = 100
    var wingR: Float = 100
    var health: Float = 100
    var engineHP: Float = 100
    var rudder: Float = 0
    var wheelLoad: Float = 0
    var noseLoad: Float = 0
    var hitGrace: Float = 0
    var groundSpeed: Float = 0
    var groundVX: Float = 0
    var groundVZ: Float = 0
    var grip: Float = 1
    var arrived = false
    var skid = false
    var ditching = false
    var crashed = false
    var sinkTime: Float = 0
    var stopped = false
    var damageNote = ""
    var landing = ""
    var noseCrush: Float = 0
    var bellyCrush: Float = 0
    var wingLCrush: Float = 0
    var wingRCrush: Float = 0
    var tailCrush: Float = 0
    var engineCrush: Float = 0
}

private struct BrowserAero {
    var gamma: Float
    var liftLimit: Float
    var liftG: Float
    var drag: Float
}

/// A line-for-line numeric port of the original flight core: the aerodynamic
/// coefficients, engine lag, stall thresholds, roll/pitch authority, landing
/// forces and impact severity come from the same browser formulas.
struct BrowserFlightPhysics {
    var plane = BrowserFlightState()

    mutating func reset(aircraft: AircraftChoice, altitude: Float) {
        plane = BrowserFlightState()
        plane.speed = aircraft.startSpeed
        plane.y = altitude
        let profile = BrowserFlightProfiles.profile(for: aircraft)
        let density = max(0.45, exp(-max(0, altitude) / 9500))
        let neededLift = profile.maxLift * pow(profile.stall / plane.speed, 2) / density
        plane.pitch = flightClamp((neededLift - 0.30 - 0.37 * plane.flap) /
                                  profile.liftSlope, -0.12, profile.maxPitch)
        plane.hitGrace = 0.5
    }

    mutating func changeFlaps() {
        guard !plane.skid, !plane.stopped else { return }
        plane.flapTarget = Float((Int(plane.flapTarget) + 1) % 3)
    }

    mutating func toggleGear() {
        guard plane.air, !plane.skid, !plane.stopped else { return }
        plane.gearTarget = 1 - plane.gearTarget
    }

    private func referenceSpeed(_ profile: BrowserFlightProfile) -> Float {
        profile.stall * sqrt(profile.maxLift / (profile.maxLift + 0.36 * plane.flap))
    }

    private func aero(_ profile: BrowserFlightProfile, density: Float) -> BrowserAero {
        let p = plane
        let gamma = asin(flightClamp(p.vs / max(1, p.speed), -0.94, 0.94))
        let alpha = flightClamp(p.pitch - gamma, -1.35, 1.35)
        let clZero: Float = 0.30 + 0.37 * p.flap
        let clMax = profile.maxLift + 0.36 * p.flap
        let stallAngle = (clMax - clZero) / profile.liftSlope
        let liftLimit = flightClamp((abs(alpha) - stallAngle) / 0.24, 0, 1)
        let wingFactor = 0.76 + 0.24 * (p.wingL + p.wingR) / 200
        let pressureRatio = density * pow(p.speed / profile.stall, 2) / profile.maxLift
        let cl = flightClamp(clZero + profile.liftSlope * alpha, -1.05, clMax) *
                 (1 - 0.78 * liftLimit * liftLimit)
        let liftG = cl * pressureRatio * wingFactor
        let groundEffect = pow(flightClamp(1 - max(0, p.y) / (profile.span * 0.32), 0, 1), 2)
        let cd = profile.drag + 0.021 * p.gear + 0.043 * pow(p.flap, 2) +
                 0.32 * pow(liftLimit, 2) + profile.induced * cl * cl * (1 - 0.35 * groundEffect)
        return BrowserAero(gamma: gamma, liftLimit: liftLimit, liftG: liftG,
                           drag: 9.81 * pressureRatio * cd)
    }

    private func thrust(_ profile: BrowserFlightProfile, density: Float) -> Float {
        let lapse: Float = profile.kind == "prop"
            ? 1 / (1 + pow(plane.speed / 66, 1.7))
            : 1 - 0.28 * flightClamp(plane.speed / profile.maxSpeed, 0, 1)
        return profile.acceleration * lapse * pow(density, 0.66)
    }

    private mutating func compress(_ part: String, _ amount: Float) {
        switch part {
        case "nose": plane.noseCrush = flightClamp(plane.noseCrush + amount, 0, 1)
        case "belly": plane.bellyCrush = flightClamp(plane.bellyCrush + amount, 0, 1)
        case "wingL": plane.wingLCrush = flightClamp(plane.wingLCrush + amount, 0, 1)
        case "wingR": plane.wingRCrush = flightClamp(plane.wingRCrush + amount, 0, 1)
        case "tail": plane.tailCrush = flightClamp(plane.tailCrush + amount, 0, 1)
        case "engine": plane.engineCrush = flightClamp(plane.engineCrush + amount, 0, 1)
        default: break
        }
    }

    private mutating func damage(_ part: String, amount: Float, note: String) {
        if plane.hitGrace > 0 { return }
        plane.hitGrace = 1.3
        switch part {
        case "wingL": plane.wingL = max(0, plane.wingL - amount); compress(part, amount / 125)
        case "wingR": plane.wingR = max(0, plane.wingR - amount); compress(part, amount / 125)
        case "gearHP": plane.gearHP = max(0, plane.gearHP - amount); compress("belly", amount / 240)
        case "engineHP": plane.engineHP = max(0, plane.engineHP - amount); compress("engine", amount / 145)
        default: plane.health = max(0, plane.health - amount)
        }
        if part != "health" { plane.health = max(0, plane.health - amount * 0.24) }
        plane.damageNote = note
        if plane.health <= 0 {
            plane.health = 1
            plane.crashed = true
            plane.engineHP = min(plane.engineHP, 18)
            compress("belly", 0.5)
            compress("nose", 0.45)
            plane.damageNote = "Major structural damage · try to land"
        }
    }

    private mutating func skid(_ note: String, ground: Float) {
        plane.skid = true
        plane.damageNote = note
        plane.air = false
        plane.vs = 0
        plane.gearTarget = 0
        plane.y = ground
        plane.throttle = 0
        plane.power = 0
    }

    mutating func crash(_ note: String, kind: String, ground: Float) {
        let downward = max(0, -plane.vs)
        let forward = flightClamp(plane.speed / 180, 0, 1)
        let vertical = flightClamp(downward / 24, 0, 1)
        let side = abs(sin(plane.bank))
        let headOn = kind == "building" || kind == "hill"
        let nose = headOn ? 0.36 + 0.64 * forward :
                   0.12 + 0.40 * forward + (plane.pitch < 0 ? 0.24 : 0)
        compress("nose", nose)
        compress("belly", 0.21 + 0.65 * vertical + (kind == "ground" ? 0.12 : 0))
        compress("wingL", 0.06 + 0.38 * vertical + side * (plane.bank > 0 ? 0.36 : 0.09))
        compress("wingR", 0.06 + 0.38 * vertical + side * (plane.bank < 0 ? 0.36 : 0.09))
        compress("engine", 0.12 + 0.40 * vertical)
        if plane.pitch > 0.13 { compress("tail", 0.24 + 0.35 * vertical) }
        plane.crashed = true
        plane.health = max(1, plane.health - (28 + 30 * forward + 33 * vertical))
        plane.gearHP = max(0, plane.gearHP - (35 + 55 * vertical))
        plane.engineHP = max(0, plane.engineHP - (20 + 47 * forward))
        plane.speed *= kind == "ground" ? 0.53 : 0.34
        plane.pitch = flightClamp(plane.pitch, -0.15, 0.13)
        plane.bank *= 0.65
        plane.hitGrace = 1.2
        plane.landing = ""
        plane.arrived = false
        plane.noseLoad = 0
        plane.wheelLoad = 0
        skid(note + " · airframe crumpled", ground: ground)
    }

    mutating func step(_ dt: Float, profile: BrowserFlightProfile,
                       controls: BrowserFlightInput,
                       ground: (Float, Float) -> Float,
                       onRunway: (Float, Float) -> Bool) {
        if plane.stopped { return }
        plane.hitGrace = max(0, plane.hitGrace - dt)
        let land = ground(plane.x, -plane.z)
        if plane.ditching {
            plane.sinkTime += dt
            plane.y -= dt * (1.8 + min(12, plane.sinkTime * 1.15))
            plane.speed *= exp(-dt * 0.65)
            plane.z += cos(plane.heading) * plane.speed * dt
            plane.x += sin(plane.heading) * plane.speed * dt
            plane.pitch = flightClamp(plane.pitch - dt * 0.035, -0.27, 0.3)
            plane.bank *= exp(-dt * 0.42)
            plane.damageNote = "Water impact · sinking"
            return
        }
        if plane.skid {
            plane.y = land
            plane.speed = max(0, plane.speed -
                (4.1 + (plane.crashed ? 2.9 : 0) + (controls.wheelBrake ? 2.6 : 0)) * dt)
            plane.x += sin(plane.heading) * plane.speed * dt
            plane.z += cos(plane.heading) * plane.speed * dt
            plane.pitch = flightMix(plane.pitch, plane.crashed ? -0.085 : -0.026, dt * 2)
            plane.bank = flightMix(plane.bank, -0.08, dt)
            plane.gear = max(0, plane.gear - dt * 0.7)
            plane.groundSpeed = plane.speed
            if plane.speed < 0.1 { plane.stopped = true }
            return
        }

        plane.rudder = flightMix(plane.rudder, flightClamp(controls.rudder, -1, 1),
                                 1 - exp(-4 * dt))
        plane.gear += flightClamp(plane.gearTarget - plane.gear, -dt * 0.44, dt * 0.44)
        let turn = flightClamp(controls.roll, -1, 1)
        let elevator = flightClamp(controls.pitch, -1, 1)
        plane.throttle = flightClamp(plane.throttle + controls.throttle * 0.38 * dt, 0, 1)
        plane.flap += flightClamp(plane.flapTarget * 0.5 - plane.flap, -dt * 0.32, dt * 0.32)
        let density = max(0.45, exp(-max(0, plane.y) / 9500))
        let maxThrust = thrust(profile, density: density)
        plane.power = flightMix(plane.power,
                                plane.throttle * (0.45 + 0.55 * plane.engineHP / 100),
                                1 - exp(-dt / profile.spool))

        if !plane.air {
            let a = aero(profile, density: density)
            let brake = controls.wheelBrake ? profile.brakes : 0
            let groundDrag = profile.drag * 9.81 * density *
                             pow(plane.speed / profile.stall, 2) / profile.maxLift
            plane.speed = flightClamp(plane.speed +
                (maxThrust * plane.power - 0.43 - groundDrag - brake) * dt,
                0, profile.maxSpeed)
            plane.heading += flightClamp(turn + plane.rudder * 0.70, -1, 1) *
                flightClamp(plane.speed / 10, 0, 1) *
                flightClamp(14 / max(14, plane.speed), 0.23, 1) * 0.55 * dt
            let rotate = profile.stall *
                sqrt(profile.maxLift / (profile.maxLift + 0.36 * plane.flap)) * 1.19 / sqrt(density)
            let noseTarget = plane.speed > 0.82 * rotate ? max(0, elevator) * 0.17 : 0
            plane.pitch = flightMix(plane.pitch, noseTarget,
                                    1 - exp(-dt / (profile.pitchLag + 0.28)))
            if plane.speed >= rotate * 0.94 && plane.pitch > 0.067 && a.liftG > 1.01 {
                plane.air = true
                plane.grip = 1
                plane.arrived = false
                plane.landing = ""
                plane.y += abs(profile.mainZ) * sin(plane.pitch) + 0.035
                plane.vs = max(1, plane.speed * 0.018)
            }
        } else {
            let loaded = flightClamp(plane.wheelLoad / 8, 0, 1)
            let nose = flightClamp(plane.noseLoad / 3, 0, 1)
            let qRatio = flightClamp(pow(plane.speed * sqrt(density) / profile.stall, 2), 0.12, 3.6)
            let authority = flightClamp(qRatio * 0.7, 0.18, 1.12) * (plane.stalled ? 0.43 : 1)
            let damageYaw = (plane.wingR - plane.wingL) / 100 * 0.16
            let bankTarget = (-turn * profile.maxBank * authority + damageYaw - plane.rudder * 0.035) *
                             (1 - loaded)
            let bankError = flightWrap(bankTarget - plane.bank)
            let rateTarget = flightClamp(2.2 * bankError, -profile.rollRate, profile.rollRate)
            plane.rollRate = flightMix(plane.rollRate, rateTarget, 1 - exp(-dt / profile.rollLag))
            plane.bank = flightWrap(plane.bank + plane.rollRate * dt)
            let pitchAuthority = flightClamp(0.26 + 0.62 * qRatio, 0.25, 1.08) *
                                 (plane.stalled ? 0.48 : 1)
            plane.pitchRate = flightMix(plane.pitchRate,
                elevator * profile.pitchRate * pitchAuthority, 1 - exp(-dt / profile.pitchLag))
            plane.pitch = flightClamp(plane.pitch +
                (plane.pitchRate - loaded * 0.085 + nose * 0.09 - (plane.stalled ? 0.11 : 0)) * dt,
                -profile.maxPitch, profile.maxPitch)
            let a = aero(profile, density: density)
            let stallIAS = referenceSpeed(profile) / sqrt(max(0.35, cos(plane.bank)))
            plane.stallMargin = plane.speed * sqrt(density) - stallIAS
            if plane.y > 3 && !plane.arrived {
                if !plane.stalled && (a.liftLimit > 0.10 ||
                    plane.speed * sqrt(density) < referenceSpeed(profile) * 0.83) {
                    plane.stalled = true
                }
                if plane.stalled && a.liftLimit < 0.03 &&
                    plane.speed * sqrt(density) > 1.06 * referenceSpeed(profile) {
                    plane.stalled = false
                }
            } else { plane.stalled = false }
            let liftG = flightClamp(a.liftG, -1.35, profile.maxLoad)
            plane.loadFactor = liftG
            if liftG > profile.maxLoad * 0.93 {
                damage(liftG > profile.maxLoad * 0.98 ? "wingL" : "health",
                       amount: max(4, (liftG - profile.maxLoad * 0.8) * 9), note: "Excessive G load")
            }
            if plane.speed > profile.maxSpeed * 0.97 {
                damage("health", amount: 2, note: "Overspeed stress")
            }
            if plane.gear > 0.4 && plane.speed > profile.stall * 2.6 {
                damage("gearHP", amount: 6, note: "Landing gear overspeed")
            }
            let tangential = maxThrust * plane.power - a.drag - 9.81 * sin(a.gamma) -
                             (controls.wheelBrake ? profile.brakes * loaded : 0)
            let verticalLift = liftG * cos(plane.bank)
            plane.heading += (-9.81 * liftG * sin(plane.bank) /
                 max(15, plane.speed * cos(a.gamma)) + turn * nose * 0.16 *
                 flightClamp(plane.speed / 14, 0, 1) + damageYaw * 0.024 +
                 plane.rudder * 0.16 * authority) * dt
            plane.speed = flightClamp(plane.speed + tangential * dt, 0, profile.maxSpeed)
            let thrustVertical = maxThrust * plane.power * sin(plane.pitch)
            let airAccel = 9.81 * (verticalLift - 1) + thrustVertical - 0.014 * plane.vs
            if plane.speed * sqrt(density) < referenceSpeed(profile) * 0.72 && plane.y > 4 {
                plane.stalled = true
                plane.pitchRate -= dt * 0.055
            }

            let surface = land
            let mainCentre = plane.y - surface + profile.mainZ * sin(plane.pitch)
            let rollOffset = profile.gearTrack * sin(plane.bank)
            let leftGap = mainCentre - rollOffset
            let rightGap = mainCentre + rollOffset
            let mainGap = min(leftGap, rightGap)
            let noseGap = plane.y - surface + profile.noseZ * sin(plane.pitch)
            let touching = mainGap <= 0 || noseGap <= 0
            let paved = onRunway(plane.x, -plane.z)
            if touching && !paved && surface < 0.03 && plane.y < profile.bodyHeight + 2 {
                plane.ditching = true
                plane.sinkTime = 0
                plane.throttle = 0
                plane.power = 0
                plane.engineHP = max(0, plane.engineHP - 65)
                plane.gearHP = max(0, plane.gearHP - 55)
                compress("belly", flightClamp(0.20 + abs(plane.vs) / 35, 0.2, 0.85))
                compress("nose", flightClamp(0.1 + plane.speed / 330, 0.1, 0.6))
                plane.crashed = true
                plane.health = max(3, plane.health - min(90, 25 + abs(plane.vs) * 3 + plane.speed * 0.2))
                plane.damageNote = "Water impact · fuselage buckled · sinking"
                plane.landing = ""
                plane.air = false
                return
            }
            if touching && plane.vs < -12 {
                crash("Heavy touchdown · nose and belly buckled", kind: "ground", ground: surface)
                return
            }
            if touching && !paved {
                damage("gearHP", amount: 65, note: "Off-field landing")
                compress("belly", 0.32)
                compress("nose", flightClamp(plane.speed / 440, 0.08, 0.55))
                skid("Off-field slide", ground: surface)
                return
            }
            if touching && plane.gear < 0.999 {
                damage("engineHP", amount: 52, note: "Nacelle scrape")
                compress("belly", 0.56)
                compress("engine", 0.45)
                skid("Belly landing · fuselage scraped", ground: surface)
                return
            }
            if touching && abs(plane.bank) > 0.13 {
                damage(plane.bank > 0 ? "wingL" : "wingR", amount: 48, note: "Wingtip strike")
            }
            if touching && plane.pitch > 0.18 {
                damage("health", amount: 22, note: "Tail scrape")
                compress("tail", 0.22)
            }
            if touching && !plane.arrived && noseGap <= 0 && mainGap > 0.06 {
                damage("gearHP", amount: 45, note: "Nose gear strike")
            }
            if touching && plane.wheelLoad <= 0 && plane.noseLoad <= 0 {
                let touchdownIAS = plane.speed * sqrt(density)
                let landingSpeed = referenceSpeed(profile) * 1.34
                if touchdownIAS > landingSpeed * 1.16 || plane.flap < 0.38 {
                    damage("gearHP", amount: touchdownIAS > landingSpeed * 1.4 ? 28 : 11,
                           note: "Excessive touchdown speed")
                    plane.vs = max(2.5, abs(plane.vs) * 0.48 + 1.1)
                    plane.y += 0.28
                    plane.landing = "TOO FAST · Bounce!"
                    plane.arrived = false
                    return
                }
                if plane.vs < -4.1 {
                    damage("gearHP", amount: (-plane.vs - 2) * 12, note: "Hard touchdown")
                }
                if plane.gearHP < 25 {
                    skid("Landing gear collapsed", ground: surface)
                    return
                }
                plane.arrived = true
            }
            let leftLoad = leftGap <= 0 ? max(0, -leftGap * 54 - 1.4 * plane.vs) : 0
            let rightLoad = rightGap <= 0 ? max(0, -rightGap * 54 - 1.4 * plane.vs) : 0
            plane.wheelLoad = leftLoad + rightLoad
            plane.rollRate += (rightLoad - leftLoad) * 0.15 * dt
            plane.noseLoad = noseGap <= 0 ? max(0, -noseGap * 38 - 1.4 * plane.vs) : 0
            if plane.stalled && plane.y > 10 {
                plane.rollRate += sin(plane.y * 3.7) * dt * 0.13
                plane.bank = flightWrap(plane.bank + plane.rollRate * dt * 0.18)
            }
            plane.vs += (airAccel + plane.wheelLoad + plane.noseLoad) * dt
            plane.y += plane.vs * dt
            if plane.arrived {
                if plane.y - surface > 8 && plane.vs > 0 {
                    plane.arrived = false
                    plane.landing = ""
                } else if !touching {
                    plane.landing = "Airborne again · steady the pitch"
                } else if noseGap > 0.025 {
                    plane.landing = "Main wheels · ease the nose down"
                } else {
                    plane.landing = "Rollout · steer, idle thrust and brake"
                }
                if touching && plane.speed < 0.4 && abs(plane.vs) < 0.25 && noseGap < 0.04 {
                    plane.air = false
                    plane.y = surface
                    plane.pitch = 0
                    plane.vs = 0
                    plane.bank = 0
                    plane.speed = 0
                    plane.noseLoad = 0
                    plane.wheelLoad = 0
                    plane.rollRate = 0
                    plane.pitchRate = 0
                    plane.landing = "Landing complete"
                }
            }
        }

        let groundSpeed = plane.air ? sqrt(max(0, plane.speed * plane.speed - plane.vs * plane.vs)) : plane.speed
        let tyreGrip = plane.air ? flightClamp((plane.wheelLoad + plane.noseLoad) / 6, 0, 1) : 1
        plane.grip = flightMix(plane.grip, tyreGrip,
                              1 - exp(-dt * (tyreGrip > plane.grip ? 4 : 1.9)))
        plane.groundVX = sin(plane.heading) * groundSpeed
        plane.groundVZ = cos(plane.heading) * groundSpeed
        plane.groundSpeed = hypot(plane.groundVX, plane.groundVZ)
        plane.x += plane.groundVX * dt
        plane.z += plane.groundVZ * dt

        let nextGround = ground(plane.x, -plane.z)
        if plane.air && nextGround > 2 && plane.y < nextGround - 1 &&
           !onRunway(plane.x, -plane.z) {
            crash("Hillside collision · forward fuselage crushed", kind: "hill", ground: nextGround)
        }
    }
}
