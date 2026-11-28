import SwiftUI
import SceneKit

struct NativeSceneView: UIViewRepresentable {
    @ObservedObject var engine: GameEngine
    let quality: GraphicsQuality

    func makeCoordinator() -> Coordinator { Coordinator(engine: engine) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.scene = engine.scene
        view.delegate = engine
        view.pointOfView = engine.camera
        view.backgroundColor = UIColor(red: 0.55, green: 0.75, blue: 0.89, alpha: 1)
        view.rendersContinuously = true
        view.isPlaying = true
        view.preferredFramesPerSecond = 60
        view.antialiasingMode = .multisampling4X
        view.autoenablesDefaultLighting = false
        view.isUserInteractionEnabled = true
        let pan = UIPanGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = false
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        view.preferredFramesPerSecond = quality == .low ? 30 : 60
        view.antialiasingMode = quality == .low ? .none : .multisampling4X
        context.coordinator.engine = engine
    }

    final class Coordinator: NSObject {
        var engine: GameEngine
        private var previous = CGPoint.zero

        init(engine: GameEngine) { self.engine = engine }

        @objc func handlePan(_ recognizer: UIPanGestureRecognizer) {
            let point = recognizer.translation(in: recognizer.view)
            if recognizer.state == .began { previous = point }
            if recognizer.state == .began || recognizer.state == .changed {
                engine.dragCamera(dx: point.x - previous.x, dy: point.y - previous.y)
                previous = point
            }
            if recognizer.state == .cancelled || recognizer.state == .ended {
                previous = .zero
            }
        }
    }
}

enum GraphicsQuality: String, CaseIterable, Identifiable {
    case low = "Low"
    case medium = "Medium"
    case high = "High"
    var id: String { rawValue }
}

struct GameView: View {
    @StateObject private var engine = GameEngine()
    @State private var showingMenu = true
    @State private var showingGraphics = false
    @State private var quality: GraphicsQuality = .high
    @State private var chosenAircraft: AircraftChoice = .boeing737
    @State private var chosenCar: CarChoice = .supercar

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                NativeSceneView(engine: engine, quality: quality)
                    .ignoresSafeArea()

                if !showingMenu {
                    VStack(spacing: 0) {
                        hud
                        if engine.mode == .flight && !engine.damageText.isEmpty {
                            Text(engine.damageText)
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 15)
                                .padding(.vertical, 7)
                                .background(.orange.opacity(0.83),
                                            in: RoundedRectangle(cornerRadius: 9))
                                .padding(.top, 8)
                        }
                        Spacer(minLength: 10)
                        controls
                    }
                    .padding(.horizontal, max(20, proxy.safeAreaInsets.leading + 8))
                    .padding(.vertical, 12)
                }

                if showingMenu {
                    menu
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            // Allows an automated native iPhone Simulator screenshot to test
            // the actual 3D scene with the HUD rather than the startup menu.
            if ProcessInfo.processInfo.arguments.contains("--smoke-cockpit") {
                engine.start(.flight)
                engine.cycleCamera()
                showingMenu = false
            } else if ProcessInfo.processInfo.arguments.contains("--smoke-flight") {
                engine.start(.flight)
                showingMenu = false
            } else if ProcessInfo.processInfo.arguments.contains("--smoke-drive") {
                engine.start(.driving)
                showingMenu = false
            }
        }
    }

    private var hud: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                engine.pause()
                showingMenu = true
            } label: {
                Label("Menu", systemImage: "line.3.horizontal")
            }
            .buttonStyle(HUDButtonStyle())

            VStack(alignment: .leading, spacing: 4) {
                Text(engine.mode == .flight ? "FLIGHT" : "DRIVING")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .foregroundColor(.cyan)
                Text(engine.speedText)
                    .font(.system(size: 23, weight: .bold, design: .monospaced))
                if engine.mode == .flight {
                    Text(engine.altitudeText)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                    Text(engine.flightSystemsText)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(.mint)
                }
            }
            .padding(10)
            .background(.black.opacity(0.54), in: RoundedRectangle(cornerRadius: 12))

            Spacer()

            VStack(alignment: .trailing, spacing: 5) {
                Text(engine.mode == .flight ? "YOKE · THROTTLE" : "STEER · ACCELERATE · BRAKE")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                Text("DRAG SKY TO LOOK")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
                Text(engine.mode == .flight ? engine.throttleText : engine.surfaceText)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
            }
            .padding(10)
            .background(.black.opacity(0.54), in: RoundedRectangle(cornerRadius: 12))

            Button {
                engine.cycleCamera()
            } label: {
                Image(systemName: "camera.rotate")
            }
            .buttonStyle(HUDButtonStyle())
            .accessibilityLabel("Change camera")

            NearbyStatus(session: engine.nearby)
        }
        .foregroundColor(.white)
    }

    @ViewBuilder private var controls: some View {
        HStack(alignment: .bottom, spacing: 18) {
            JoystickPad(label: engine.mode == .flight ? "YOKE" : "STEERING",
                        twoAxis: engine.mode == .flight) { x, y in
                engine.setJoystick(x: x, y: y)
            }

            Spacer()

            if engine.mode == .flight {
                VStack(alignment: .center, spacing: 8) {
                    HStack(spacing: 7) {
                        Button("FLAPS") { engine.cycleFlaps() }
                        Button("GEAR") { engine.toggleGear() }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(.cyan)
                    HStack(spacing: 7) {
                        HoldButton(symbol: "arrow.uturn.left", title: "RUDDER L", compact: true) { down in
                            engine.setButton(.rudderLeft, pressed: down)
                        }
                        HoldButton(symbol: "arrow.uturn.right", title: "RUDDER R", compact: true) { down in
                            engine.setButton(.rudderRight, pressed: down)
                        }
                        HoldButton(symbol: "pause.circle.fill", title: "BRAKES", tint: .orange,
                                   compact: true) { down in
                            engine.setButton(.wheelBrake, pressed: down)
                        }
                    }
                }
                VStack(spacing: 9) {
                    HoldButton(symbol: "plus", title: "THROTTLE") { down in
                        engine.setButton(.throttleUp, pressed: down)
                    }
                    HoldButton(symbol: "minus", title: "REDUCE") { down in
                        engine.setButton(.throttleDown, pressed: down)
                    }
                }
            } else {
                HStack(alignment: .bottom, spacing: 12) {
                    HoldButton(symbol: "minus.circle.fill", title: "BRAKE", tint: .orange) { down in
                        engine.setButton(.brake, pressed: down)
                    }
                    HoldButton(symbol: "bolt.fill", title: "ACCELERATE", tint: .mint) { down in
                        engine.setButton(.accelerate, pressed: down)
                    }
                }
            }
        }
    }

    private var menu: some View {
        ZStack {
            Color(red: 0.025, green: 0.06, blue: 0.105).opacity(0.94)
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 14) {
                    Text("ISLEFLIGHT")
                        .font(.system(size: 40, weight: .black, design: .rounded))
                        .tracking(5)
                        .foregroundStyle(.white)
                    Text("NATIVE iOS SIMULATOR  •  WICK, SCOTLAND")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .tracking(2)
                        .foregroundStyle(.cyan)

                    HStack(spacing: 12) {
                        modeCard(icon: "airplane", title: "FLY", description: "Pilot over the Highlands") {
                            engine.start(.flight, aircraft: chosenAircraft, car: chosenCar)
                            showingMenu = false
                        }
                        modeCard(icon: "car.side.fill", title: "DRIVE", description: "Explore real local roads") {
                            engine.start(.driving, aircraft: chosenAircraft, car: chosenCar)
                            showingMenu = false
                        }
                    }
                    .frame(maxWidth: 580)

                    HStack(spacing: 15) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("AIRCRAFT")
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(.cyan)
                            Picker("Aircraft", selection: $chosenAircraft) {
                                ForEach(AircraftChoice.allCases) { aircraft in
                                    Text(aircraft.rawValue).tag(aircraft)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(.white)
                        }
                        Spacer()
                        VStack(alignment: .leading, spacing: 3) {
                            Text("CAR")
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(.cyan)
                            Picker("Car", selection: $chosenCar) {
                                ForEach(CarChoice.allCases) { car in
                                    Text(car.rawValue).tag(car)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(.white)
                        }
                    }
                    .frame(maxWidth: 530)

                    HStack(spacing: 12) {
                        Image(systemName: "slider.horizontal.3")
                        Text("GRAPHICS")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                        Picker("Graphics", selection: $quality) {
                            ForEach(GraphicsQuality.allCases) { q in
                                Text(q.rawValue).tag(q)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 220)
                        .onChange(of: quality) { _, value in
                            engine.setQuality(value)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.top, 5)

                    NearbyPanel(session: engine.nearby)

                    Text("Built with SwiftUI + SceneKit. No browser or WebView.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.60))
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func modeCard(icon: String, title: String, description: String,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(.cyan)
                Text(title)
                    .font(.system(size: 20, weight: .black, design: .rounded))
                Text(description)
                    .font(.system(size: 11))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.72))
            }
            .frame(maxWidth: .infinity, minHeight: 128)
            .padding(12)
            .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(.cyan.opacity(0.45)))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }
}

private struct NearbyStatus: View {
    @ObservedObject var session: NearbySession

    var body: some View {
        if session.peerCount > 0 {
            Label("\(session.peerCount) ONLINE", systemImage: "person.2.fill")
                .font(.system(size: 10, weight: .black, design: .rounded))
                .foregroundStyle(.mint)
                .padding(10)
                .background(.black.opacity(0.54), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

private struct NearbyPanel: View {
    @ObservedObject var session: NearbySession

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 9) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                Text("NEARBY MULTIPLAYER")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                Text(session.status)
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.mint)
                    .lineLimit(1)
            }
            HStack(spacing: 8) {
                Button("HOST") { session.host() }
                Button("JOIN") { session.join() }
                Button("OFF") { session.stop() }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(.cyan)
        }
        .foregroundStyle(.white)
        .padding(10)
        .frame(maxWidth: 580)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct HUDButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .bold))
            .padding(13)
            .background(.black.opacity(configuration.isPressed ? 0.78 : 0.54),
                        in: RoundedRectangle(cornerRadius: 12))
    }
}

struct HoldButton: View {
    let symbol: String
    let title: String
    var tint: Color = .cyan
    var compact = false
    let onHold: (Bool) -> Void
    @State private var isDown = false

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: compact ? 17 : 23, weight: .black))
            Text(title).font(.system(size: compact ? 8 : 9, weight: .black, design: .rounded))
        }
        .foregroundStyle(isDown ? .black : .white)
        .frame(width: compact ? 75 : 103, height: compact ? 63 : 76)
        .background(isDown ? tint : .black.opacity(0.63),
                    in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(tint.opacity(0.8), lineWidth: 2))
        .contentShape(RoundedRectangle(cornerRadius: 15))
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in
                if !isDown { isDown = true; onHold(true) }
            }
            .onEnded { _ in
                isDown = false
                onHold(false)
            })
    }
}

struct JoystickPad: View {
    let label: String
    let twoAxis: Bool
    let onChange: (Float, Float) -> Void
    @State private var offset = CGSize.zero
    private let size: CGFloat = 150

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 25)
                .fill(.black.opacity(0.62))
                .overlay(RoundedRectangle(cornerRadius: 25).stroke(.cyan.opacity(0.65), lineWidth: 1.5))
            Rectangle().fill(.white.opacity(0.13)).frame(height: 1)
            if twoAxis {
                Rectangle().fill(.white.opacity(0.13)).frame(width: 1)
            }
            Circle()
                .fill(.cyan.gradient)
                .frame(width: 52, height: 52)
                .shadow(color: .cyan.opacity(0.5), radius: 12)
                .offset(offset)
            Text(label)
                .font(.system(size: 10, weight: .black, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
                .offset(y: 59)
        }
        .frame(width: size, height: size)
        .contentShape(RoundedRectangle(cornerRadius: 25))
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { drag in
                let dx = max(-1, min(1, (drag.location.x - size / 2) / 55))
                let dy = twoAxis ? max(-1, min(1, (drag.location.y - size / 2) / 55)) : 0
                offset = CGSize(width: dx * 50, height: dy * 50)
                onChange(Float(dx), Float(dy))
            }
            .onEnded { _ in
                offset = .zero
                onChange(0, 0)
            })
        .accessibilityLabel(twoAxis ? "Flight yoke" : "Steering")
    }
}
