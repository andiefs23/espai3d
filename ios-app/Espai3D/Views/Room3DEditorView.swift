import SwiftUI
import RealityKit
import UIKit

/// Editor 3D interactiu amb RealityKit (.nonAR) que permet seleccionar i editar mobiliari i capturar fotos
struct Room3DEditorView: UIViewRepresentable {
    @Binding var space: ScannedSpace
    @Binding var selectedItemID: UUID?
    var captureTrigger: Int
    var onSnapshotCaptured: (Data) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        arView.environment.background = .color(UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0))

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        arView.addGestureRecognizer(tap)

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleOrbitPan(_:)))
        arView.addGestureRecognizer(pan)

        context.coordinator.arView = arView
        context.coordinator.rebuildScene(space: space, selectedID: selectedItemID)
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.rebuildScene(space: space, selectedID: selectedItemID)

        if context.coordinator.lastCaptureTrigger != captureTrigger {
            context.coordinator.lastCaptureTrigger = captureTrigger
            uiView.snapshot(saveToHDR: false) { image in
                if let jpeg = image?.jpegData(compressionQuality: 0.9) {
                    DispatchQueue.main.async {
                        self.onSnapshotCaptured(jpeg)
                    }
                }
            }
        }
    }

    final class Coordinator: NSObject {
        var parent: Room3DEditorView
        weak var arView: ARView?
        var rootAnchor = AnchorEntity(world: .zero)
        var cameraEntity = PerspectiveCamera()
        var orbitYaw: Float = 0.65
        var orbitPitch: Float = 0.48
        var orbitDistance: Float = 6.4
        var lastCaptureTrigger: Int = 0

        init(parent: Room3DEditorView) {
            self.parent = parent
        }

        func rebuildScene(space: ScannedSpace, selectedID: UUID?) {
            guard let arView else { return }
            arView.scene.anchors.removeAll()
            rootAnchor = AnchorEntity(world: .zero)

            let w = space.roomDimensions.x
            let h = space.roomDimensions.y
            let d = space.roomDimensions.z

            // Terra
            let floorMat = SimpleMaterial(color: UIColor(hex: space.floorColorHex), roughness: 0.72, isMetallic: false)
            let floor = ModelEntity(mesh: .generateBox(size: [w, 0.04, d]), materials: [floorMat])
            floor.position = [0, -0.02, 0]
            rootAnchor.addChild(floor)

            // Parets posteriors (estil maqueta arquitectònica oberta)
            let wallMat = SimpleMaterial(color: UIColor(hex: space.wallColorHex), roughness: 0.9, isMetallic: false)
            let backWall = ModelEntity(mesh: .generateBox(size: [w, h, 0.08]), materials: [wallMat])
            backWall.position = [0, h / 2, -d / 2]
            rootAnchor.addChild(backWall)

            let leftWall = ModelEntity(mesh: .generateBox(size: [0.08, h, d]), materials: [wallMat])
            leftWall.position = [-w / 2, h / 2, 0]
            rootAnchor.addChild(leftWall)

            // Mobiliari actiu (no eliminat virtualment)
            for item in space.activeItems {
                let isSelected = (item.id == selectedID)
                let color = isSelected ? UIColor.systemOrange : UIColor(hex: item.colorHex)
                let mat = SimpleMaterial(color: color, roughness: 0.55, isMetallic: item.category == .television)
                let box = ModelEntity(
                    mesh: .generateBox(size: item.dimensions, cornerRadius: 0.04),
                    materials: [mat]
                )
                box.name = item.id.uuidString
                box.position = item.position
                box.orientation = simd_quatf(angle: item.yawRadians, axis: [0, 1, 0])
                box.generateCollisionShapes(recursive: false)
                rootAnchor.addChild(box)
            }

            // Il·luminació direccional
            let light = DirectionalLight()
            light.light.intensity = 1800
            light.look(at: [0, 0, 0], from: [4, 7, 5], relativeTo: nil)
            rootAnchor.addChild(light)

            updateCameraTransform()
            rootAnchor.addChild(cameraEntity)
            arView.scene.addAnchor(rootAnchor)
        }

        private func updateCameraTransform() {
            let x = orbitDistance * cos(orbitPitch) * sin(orbitYaw)
            let y = max(0.8, orbitDistance * sin(orbitPitch))
            let z = orbitDistance * cos(orbitPitch) * cos(orbitYaw)
            cameraEntity.look(at: [0, 0.7, 0], from: [x, y, z], relativeTo: nil)
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let arView else { return }
            let location = gesture.location(in: arView)
            if let entity = arView.entity(at: location), let uuid = UUID(uuidString: entity.name) {
                parent.selectedItemID = (parent.selectedItemID == uuid) ? nil : uuid
            } else {
                parent.selectedItemID = nil
            }
        }

        @objc func handleOrbitPan(_ gesture: UIPanGestureRecognizer) {
            let delta = gesture.translation(in: gesture.view)
            orbitYaw -= Float(delta.x) * 0.008
            orbitPitch = min(1.35, max(0.15, orbitPitch + Float(delta.y) * 0.006))
            gesture.setTranslation(.zero, in: gesture.view)
            updateCameraTransform()
        }
    }
}

extension UIColor {
    convenience init(hex: String) {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: clean).scanHexInt64(&int)
        let r = CGFloat((int >> 16) & 0xFF) / 255.0
        let g = CGFloat((int >> 8) & 0xFF) / 255.0
        let b = CGFloat(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}
