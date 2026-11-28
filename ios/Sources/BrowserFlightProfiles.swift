import Foundation

/// The exact flight-profile numbers from the browser game's `profiles` table.
/// Regenerate the bundled JSON with `node ios/tools/extract_flight_profiles.js`
/// whenever the source browser physics changes.
struct BrowserFlightProfile: Decodable {
    let kind: String
    let engines: Int
    let stall: Float
    let acceleration: Float
    let spool: Float
    let drag: Float
    let induced: Float
    let liftSlope: Float
    let maxLift: Float
    let rollRate: Float
    let rollLag: Float
    let pitchRate: Float
    let pitchLag: Float
    let maxBank: Float
    let maxPitch: Float
    let maxSpeed: Float
    let maxLoad: Float
    let brakes: Float
    let span: Float
    let length: Float
    let bodyHeight: Float
    let pilotZ: Float
    let gearTrack: Float
    let mainZ: Float
    let noseZ: Float
    let camera: Float
    let wheel: Float
}

enum BrowserFlightProfiles {
    static let all: [String: BrowserFlightProfile] = {
        guard let url = Bundle.main.url(forResource: "browser-flight-profiles", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let profiles = try? JSONDecoder().decode([String: BrowserFlightProfile].self, from: data) else {
            fatalError("Original browser flight profiles are missing from the native app bundle")
        }
        return profiles
    }()

    static func profile(for aircraft: AircraftChoice) -> BrowserFlightProfile {
        guard let profile = all[aircraft.rawValue] else {
            fatalError("No matching browser flight profile for \(aircraft.rawValue)")
        }
        return profile
    }
}
