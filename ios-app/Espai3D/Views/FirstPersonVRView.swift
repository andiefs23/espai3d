import SwiftUI
import RealityKit
import CoreMotion

/// Mode VR 360° en primera persona a pantalla completa amb giroscopi (CoreMotion) i moviment lliure
struct FirstPersonVRView: View {
    let space: ScannedSpace
    var onDismiss: () -> Void

    @State private var moveVector: SIMD2<Float> = .zero
    @State private var gyroEnabled: Bool = true

    var body: some View {
        ZStack {
            VRSceneRepresentable(space: space, moveVector: $moveVector, gyroEnabled: gyroEnabled)
                .ignoresSafeArea()

            VStack {
                HStack {
                    Button(action: onDismiss) {
                        Label("Sortir de VR", systemImage: "xmark.circle.fill")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    Spacer()
                    Toggle(isOn: $gyroEnabled) {
                        Label("Giroscopi", systemImage: "gyroscope")
                            .font(.caption.bold())
                    }
                    .toggleStyle(.button)
                    .tint(.orange)
                    .background(.ultraThinMaterial, in: Capsule())
                }
                .padding()

                Spacer()

                // Controls tàctils de desplaçament en primera persona
                HStack(spacing: 16) {
                    VStack(spacing: 10) {
                        vrStepButton(icon: "arrow.up", vec: [0, -1])
                        HStack(spacing: 10) {
                            vrStepButton(icon: "arrow.left", vec: [-1, 0])
                            vrStepButton(icon: "arrow.down", vec: [0, 1])
                            vrStepButton(icon: "arrow.right", vec: [1, 0])
                        }
                    }
                    Spacer()
                    Text("Mou l'iPhone per mirar en 360°")
                        .font(.caption)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .padding(20)
            }
        }
    }

    private func vrStepButton(icon: String, vec: SIMD2<Float>) -> some View {
        Button {
            moveVector = vec
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                moveVector = .zero
            }
        } label: {
            Image(systemName: icon)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
    }
}

private struct VRSceneRepresentable: UIViewRepresentable {
    let space: ScannedSpace
    @Binding var moveVector: SIMD2<Float>
    var gyroEnabled: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        arView.environment.background = .color(UIColor(hex: space.wallColorHex))
        context.coordinator.setupScene(in: arView, space: space)
        context.coordinator.startMotionUpdates(enabled: gyroEnabled)
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        context.coordinator.gyroEnabled = gyroEnabled
        if moveVector != .zero {
            context.coordinator.step(by: moveVector, bounds: space.roomDimensions)
        }
    }

    static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
        coordinator.stopMotionUpdates()
    }

    final class Coordinator {
        let motionManager = CMMotionManager()
        let camera = PerspectiveCamera()
        var playerPos = SIMD3<Float>(0, 1.62, 1.2)
        var gyroEnabled = true

        func setupScene(in arView: ARView, space: ScannedSpace) {
            let anchor = AnchorEntity(world: .zero)
            let w = space.roomDimensions.x
            let h = space.roomDimensions.y
            let d = space.roomDimensions.z

            let floor = ModelEntity(
                mesh: .generateBox(size: [w, 0.04, d]),
                materials: [SimpleMaterial(color: UIColor(hex: space.floorColorHex), roughness: 0.7, isMetallic: false)]
            )
            anchor.addChild(floor)

            let wallMat = SimpleMaterial(color: UIColor(hex: space.wallColorHex), roughness: 0.9, isMetallic: false)
            let walls: [(SIMD3<Float>, SIMD3<Float>)] = [
                ([w, h, 0.08], [0, h / 2, -d / 2]),
                ([w, h, 0.08], [0, h / 2, d / 2]),
                ([0.08, h, d], [-w / 2, h / 2, 0]),
                ([0.08, h, d], [w / 2, h / 2, 0])
            ]
            for (size, pos) in walls {
                let wall = ModelEntity(mesh: .generateBox(size: size), materials: [wallMat])
                wall.position = pos
                anchor.addChild(wall)
            }

            for item in space.activeItems {
                let entity = ModelEntity(
                    mesh: .generateBox(size: item.dimensions, cornerRadius: 0.04),
                    materials: [SimpleMaterial(color: UIColor(hex: item.colorHex), roughness: 0.55, isMetallic: false)]
                )
                entity.position = item.position
                entity.orientation = simd_quatf(angle: item.yawRadians, axis: [0, 1, 0])
                anchor.addChild(entity)
            }

            let light = DirectionalLight()
            light.light.intensity = 2000
            light.look(at: [0, 0, 0], from: [2, 3.5, 2], relativeTo: nil)
            anchor.addChild(light)

            camera.position = playerPos
            anchor.addChild(camera)
            arView.scene.addAnchor(anchor)
        }

        func startMotionUpdates(enabled: Bool) {
            gyroEnabled = enabled
            guard motionManager.isDeviceMotionAvailable else { return }
            motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
            motionManager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] motion, _ in
                guard let self, self.gyroEnabled, let q = motion?.attitude.quaternion else { return }
                let deviceQuat = simd_quatf(ix: Float(q.x), iy: Float(q.y), iz: Float(q.z), r: Float(q.w))
                let correction = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
                self.camera.orientation = correction * deviceQuat
            }
        }

        func step(by vec: SIMD2<Float>, bounds: SIMD3<Float>) {
            let speed: Float = 0.35
            let nextX = max(-bounds.x / 2 + 0.4, min(bounds.x / 2 - 0.4, playerPos.x + vec.x * speed))
            let nextZ = max(-bounds.z / 2 + 0.4, min(bounds.z / 2 - 0.4, playerPos.z + vec.y * speed))
            playerPos = SIMD3<Float>(nextX, 1.62, nextZ)
            camera.position = playerPos
        }

        func stopMotionUpdates() {
            motionManager.stopDeviceMotionUpdates()
        }
    }
}
