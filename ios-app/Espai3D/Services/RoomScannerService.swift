import SwiftUI
import RoomPlan
import simd

/// Servei d'escaneig LiDAR amb Apple RoomPlan que converteix un CapturedRoom en inventari editable
@MainActor
final class RoomScannerViewModel: NSObject, ObservableObject {
    @Published var isScanning: Bool = false
    @Published var scanError: String?
    @Published var latestCapturedRoom: CapturedRoom?
    @Published var scannedSpace: ScannedSpace = .sampleLivingRoom()

    var supportsLiDARRoomPlan: Bool {
        RoomCaptureSession.isSupported
    }

    func convertCapturedRoom(_ captured: CapturedRoom) -> ScannedSpace {
        var items: [EditableFurnitureItem] = []

        for (index, object) in captured.objects.enumerated() {
            let mapped = mapCategory(object.category)
            let col3 = object.transform.columns.3
            let pos = SIMD3<Float>(col3.x, max(object.dimensions.y / 2, col3.y), col3.z)
            let yaw = atan2(object.transform.columns.0.z, object.transform.columns.0.x)

            items.append(EditableFurnitureItem(
                name: "\(mapped.rawValue) #\(index + 1)",
                category: mapped,
                position: pos,
                dimensions: object.dimensions,
                yawRadians: yaw,
                colorHex: defaultColor(for: mapped),
                materialNote: "Detectat via LiDAR"
            ))
        }

        // Estima dimensions de l'habitació a partir de les parets detectades
        let roomDims = estimateRoomBounds(from: captured.walls)
        return ScannedSpace(
            name: "Espai escanejat",
            roomDimensions: roomDims,
            items: items.isEmpty ? ScannedSpace.sampleLivingRoom().items : items
        )
    }

    private func estimateRoomBounds(from walls: [CapturedRoom.Surface]) -> SIMD3<Float> {
        guard !walls.isEmpty else { return SIMD3<Float>(5.0, 2.7, 4.2) }
        var minX: Float = .greatestFiniteMagnitude
        var maxX: Float = -.greatestFiniteMagnitude
        var minZ: Float = .greatestFiniteMagnitude
        var maxZ: Float = -.greatestFiniteMagnitude
        var maxH: Float = 2.6

        for wall in walls {
            let p = wall.transform.columns.3
            minX = min(minX, p.x)
            maxX = max(maxX, p.x)
            minZ = min(minZ, p.z)
            maxZ = max(maxZ, p.z)
            maxH = max(maxH, wall.dimensions.y)
        }
        let width = max(3.0, maxX - minX)
        let depth = max(3.0, maxZ - minZ)
        return SIMD3<Float>(width, maxH, depth)
    }

    private func mapCategory(_ category: CapturedRoom.Object.Category) -> FurnitureCategory {
        switch category {
        case .sofa: return .sofa
        case .table: return .table
        case .chair: return .chair
        case .storage: return .storage
        case .bed: return .bed
        case .television: return .television
        case .refrigerator, .stove, .dishwasher, .washerDryer, .oven: return .appliance
        default: return .decor
        }
    }

    private func defaultColor(for category: FurnitureCategory) -> String {
        switch category {
        case .sofa: return "#5B6B7A"
        case .table: return "#9A7047"
        case .chair: return "#B48356"
        case .storage: return "#6E523A"
        case .bed: return "#D8CFC2"
        case .television: return "#1B1E24"
        case .lamp: return "#E9DEC9"
        case .rug: return "#CFC4B0"
        case .decor: return "#446D4E"
        case .appliance: return "#C9CDD2"
        }
    }
}

/// Wrapper SwiftUI per al RoomCaptureView oficial d'Apple
struct RoomPlanScannerRepresentable: UIViewRepresentable {
    @Binding var isScanning: Bool
    var onFinished: (CapturedRoom) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinished: onFinished)
    }

    func makeUIView(context: Context) -> RoomCaptureView {
        let view = RoomCaptureView(frame: .zero)
        view.captureSession.delegate = context.coordinator
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ uiView: RoomCaptureView, context: Context) {
        if isScanning && !context.coordinator.running {
            let config = RoomCaptureSession.Configuration()
            uiView.captureSession.run(configuration: config)
            context.coordinator.running = true
        } else if !isScanning && context.coordinator.running {
            uiView.captureSession.stop()
            context.coordinator.running = false
        }
    }

    final class Coordinator: NSObject, RoomCaptureViewDelegate, RoomCaptureSessionDelegate {
        var running = false
        let onFinished: (CapturedRoom) -> Void
        private var finalRoom: CapturedRoom?

        init(onFinished: @escaping (CapturedRoom) -> Void) {
            self.onFinished = onFinished
        }

        func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
            error == nil
        }

        func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
            guard error == nil else { return }
            finalRoom = processedResult
            DispatchQueue.main.async {
                self.onFinished(processedResult)
            }
        }
    }
}
