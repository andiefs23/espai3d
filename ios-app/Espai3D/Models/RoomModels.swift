import Foundation
import simd
import SwiftUI

/// Categories compatibles amb Apple RoomPlan (CapturedRoom.Object.Category)
enum FurnitureCategory: String, Codable, CaseIterable, Identifiable {
    case sofa = "Sofà"
    case table = "Taula"
    case chair = "Cadira"
    case storage = "Moble / Prestatgeria"
    case bed = "Llit"
    case television = "Televisor"
    case lamp = "Il·luminació"
    case rug = "Catifa"
    case decor = "Decoració"
    case appliance = "Electrodomèstic"

    var id: String { rawValue }

    var sfSymbol: String {
        switch self {
        case .sofa: return "sofa.fill"
        case .table: return "table.furniture.fill"
        case .chair: return "chair.lounge.fill"
        case .storage: return "cabinet.fill"
        case .bed: return "bed.double.fill"
        case .television: return "tv.fill"
        case .lamp: return "lamp.floor.fill"
        case .rug: return "rectangle.inset.filled"
        case .decor: return "leaf.fill"
        case .appliance: return "refrigerator.fill"
        }
    }
}

/// Element de mobiliari o decoració detectat i editable dins el mapa 3D
struct EditableFurnitureItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var category: FurnitureCategory
    /// Posició (x, y, z) en metres respecte al centre de l'habitació
    var position: SIMD3<Float>
    /// Dimensions (amplada, alçada, profunditat) en metres
    var dimensions: SIMD3<Float>
    /// Rotació en radians al voltant de l'eix Y
    var yawRadians: Float = 0
    /// Color hexadecimal actual del material
    var colorHex: String
    var materialNote: String
    /// Permet eliminar virtualment l'objecte sense perdre'l de l'inventari
    var isVirtuallyRemoved: Bool = false
    /// Indica si ha estat afegit per la proposta de disseny IA
    var addedByAI: Bool = false

    var dimensionsFormattedCm: String {
        let w = Int(round(dimensions.x * 100))
        let h = Int(round(dimensions.y * 100))
        let d = Int(round(dimensions.z * 100))
        return "\(w) × \(d) × \(h) cm"
    }
}

/// Estat global d'un espai escanejat en 3D
struct ScannedSpace: Identifiable, Codable {
    var id: UUID = UUID()
    var name: String
    var scannedAt: Date = Date()
    /// Dimensions de l'habitació (amplada, alçada, llargada) en metres
    var roomDimensions: SIMD3<Float>
    var wallColorHex: String = "#F4EFE6"
    var floorColorHex: String = "#C9A882"
    var lightingPreset: String = "Lluminositat natural"
    var items: [EditableFurnitureItem]
    var appliedStyleName: String?

    var activeItems: [EditableFurnitureItem] {
        items.filter { !$0.isVirtuallyRemoved }
    }

    var removedItems: [EditableFurnitureItem] {
        items.filter { $0.isVirtuallyRemoved }
    }

    var areaSquareMeters: Double {
        Double(roomDimensions.x * roomDimensions.z)
    }
}

/// Proposta estructurada retornada per Gemini per redissenyar l'espai 3D
struct InteriorDesignProposal: Identifiable, Codable {
    var id: UUID = UUID()
    var styleTitle: String
    var summary: String
    var wallColorHex: String
    var floorColorHex: String
    var lightingPreset: String
    var itemColorOverrides: [String: String] // category.rawValue -> hex
    var suggestedNewItems: [SuggestedNewItem]

    struct SuggestedNewItem: Codable, Hashable {
        var name: String
        var category: FurnitureCategory
        var positionX: Float
        var positionZ: Float
        var width: Float
        var height: Float
        var depth: Float
        var colorHex: String
        var materialNote: String
    }
}

/// Fotografia renderitzada de l'espai renovat
struct PhotorealRenderCapture: Identifiable {
    let id = UUID()
    let createdAt = Date()
    let promptUsed: String
    let raw3DSnapshotData: Data?
    let photorealImageData: Data?
}

extension ScannedSpace {
    /// Espai de demostració per a Xcode Previews o iPhones sense LiDAR
    static func sampleLivingRoom() -> ScannedSpace {
        ScannedSpace(
            name: "Saló Menjador",
            roomDimensions: SIMD3<Float>(5.4, 2.75, 4.4),
            wallColorHex: "#F2ECE1",
            floorColorHex: "#BFA07A",
            items: [
                EditableFurnitureItem(
                    name: "Sofà 3 places",
                    category: .sofa,
                    position: SIMD3<Float>(0.0, 0.42, -1.25),
                    dimensions: SIMD3<Float>(2.25, 0.84, 0.95),
                    colorHex: "#4A5A6A",
                    materialNote: "Teixit gris blau"
                ),
                EditableFurnitureItem(
                    name: "Taula de centre",
                    category: .table,
                    position: SIMD3<Float>(0.0, 0.22, -0.15),
                    dimensions: SIMD3<Float>(1.15, 0.44, 0.65),
                    colorHex: "#8C6239",
                    materialNote: "Fusta de noguera"
                ),
                EditableFurnitureItem(
                    name: "Butaca lectura",
                    category: .chair,
                    position: SIMD3<Float>(-1.75, 0.42, 0.15),
                    dimensions: SIMD3<Float>(0.82, 0.84, 0.82),
                    yawRadians: 0.65,
                    colorHex: "#B87D4B",
                    materialNote: "Pell camel"
                ),
                EditableFurnitureItem(
                    name: "Moble TV baix",
                    category: .storage,
                    position: SIMD3<Float>(0.0, 0.26, 1.85),
                    dimensions: SIMD3<Float>(1.85, 0.52, 0.45),
                    colorHex: "#5C4330",
                    materialNote: "Fusta fosca"
                ),
                EditableFurnitureItem(
                    name: "Televisor 55\"",
                    category: .television,
                    position: SIMD3<Float>(0.0, 0.92, 1.92),
                    dimensions: SIMD3<Float>(1.24, 0.72, 0.08),
                    colorHex: "#181B20",
                    materialNote: "Pantalla OLED"
                ),
                EditableFurnitureItem(
                    name: "Làmpada de peu",
                    category: .lamp,
                    position: SIMD3<Float>(1.65, 0.85, -1.45),
                    dimensions: SIMD3<Float>(0.36, 1.70, 0.36),
                    colorHex: "#E8DEC8",
                    materialNote: "Metall i lli"
                ),
                EditableFurnitureItem(
                    name: "Catifa saló",
                    category: .rug,
                    position: SIMD3<Float>(0.0, 0.01, -0.35),
                    dimensions: SIMD3<Float>(2.80, 0.02, 2.00),
                    colorHex: "#D6CBB8",
                    materialNote: "Llana teixida"
                ),
                EditableFurnitureItem(
                    name: "Planta Ficus",
                    category: .decor,
                    position: SIMD3<Float>(2.05, 0.60, 1.45),
                    dimensions: SIMD3<Float>(0.48, 1.20, 0.48),
                    colorHex: "#3E6B4C",
                    materialNote: "Test ceràmic"
                )
            ]
        )
    }
}
