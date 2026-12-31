import Foundation
import UIKit

/// Protocol modular per connectar qualsevol proveïdor d'IA (Gemini per defecte o mode demo local)
protocol InteriorAIServiceProtocol {
    func generateInteriorProposal(for space: ScannedSpace, userPrompt: String, referenceImages: [Data]) async throws -> InteriorDesignProposal
    func renderPhotorealisticPhoto(from snapshotData: Data, space: ScannedSpace, stylePrompt: String, referenceImages: [Data]) async throws -> Data
}

/// Implementació oficial amb Gemini API (REST) + mode demo automàtic si no hi ha API key
final class GeminiInteriorService: InteriorAIServiceProtocol {
    var apiKey: String

    init(apiKey: String = ProcessInfo.processInfo.environment["GEMINI_API_KEY"] ?? "") {
        self.apiKey = apiKey
    }

    func generateInteriorProposal(for space: ScannedSpace, userPrompt: String, referenceImages: [Data] = []) async throws -> InteriorDesignProposal {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            // Mode demo intel·ligent quan no hi ha clau configurada
            try? await Task.sleep(nanoseconds: 700_000_000)
            var proposal = Self.localDemoProposal(for: userPrompt)
            if !referenceImages.isEmpty {
                proposal.summary += " (Inspirat en \(referenceImages.count) foto\(referenceImages.count == 1 ? "" : "s") de referència adjunta\(referenceImages.count == 1 ? "" : "des").)"
            }
            return proposal
        }

        let endpoint = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=\(apiKey)")!
        let activeList = space.activeItems.map { "\($0.name) (\($0.category.rawValue), \($0.dimensionsFormattedCm))" }.joined(separator: ", ")

        let refNote = referenceImages.isEmpty
            ? ""
            : "\nTingues molt en compte les \(referenceImages.count) fotos de referència adjuntes: extreu-ne la paleta cromàtica, materials, textura del terra i estil de llum."

        let systemInstruction = """
        Ets un arquitecte d'interiors expert. A partir d'un espai 3D de \(String(format: "%.1f", space.roomDimensions.x))m x \(String(format: "%.1f", space.roomDimensions.z))m amb aquest mobiliari actiu: [\(activeList)],\(refNote) respon NOMÉS un JSON vàlid amb aquesta estructura exacta:
        {
          "styleTitle": "Nom breu de l'estil",
          "summary": "Explicació breu en català del canvi proposat",
          "wallColorHex": "#RRGGBB",
          "floorColorHex": "#RRGGBB",
          "lightingPreset": "Tipus de llum",
          "itemColorOverrides": { "Sofà": "#RRGGBB", "Taula": "#RRGGBB", "Catifa": "#RRGGBB" },
          "suggestedNewItems": [
            { "name": "Nom", "category": "Decoració", "positionX": 1.2, "positionZ": 0.8, "width": 0.5, "height": 1.1, "depth": 0.5, "colorHex": "#RRGGBB", "materialNote": "Material" }
          ]
        }
        """

        var parts: [[String: Any]] = [
            ["text": "\(systemInstruction)\n\nPetició de l'usuari: \(userPrompt)"]
        ]
        for imgData in referenceImages.prefix(4) {
            parts.append([
                "inlineData": [
                    "mimeType": "image/jpeg",
                    "data": imgData.base64EncodedString()
                ]
            ])
        }

        let body: [String: Any] = [
            "contents": [["parts": parts]],
            "generationConfig": [
                "responseMimeType": "application/json",
                "temperature": 0.7
            ]
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            return Self.localDemoProposal(for: userPrompt)
        }

        // Parseja el JSON dins candidates[0].content.parts[0].text
        if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let candidates = root["candidates"] as? [[String: Any]],
           let content = candidates.first?["content"] as? [String: Any],
           let respParts = content["parts"] as? [[String: Any]],
           let jsonText = respParts.first?["text"] as? String,
           let jsonData = jsonText.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(InteriorDesignProposal.self, from: jsonData) {
            return decoded
        }

        return Self.localDemoProposal(for: userPrompt)
    }

    /// Envia la captura 3D de RealityKit + fotos de referència a Gemini per generar una foto fotorealista
    func renderPhotorealisticPhoto(from snapshotData: Data, space: ScannedSpace, stylePrompt: String, referenceImages: [Data] = []) async throws -> Data {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            try? await Task.sleep(nanoseconds: 900_000_000)
            return snapshotData
        }

        let endpoint = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-image-preview:generateContent?key=\(apiKey)")!
        let base64Image = snapshotData.base64EncodedString()
        let prompt = """
        Transform the first image (a 3D architectural room preview) into a photorealistic interior design photograph.
        Preserve exact geometry, camera angle, and furniture placement.
        Use any subsequent attached images as style, palette, material, and mood references.
        Style: \(space.appliedStyleName ?? stylePrompt). Natural daylight, global illumination, realistic wood/linen textures, architectural photography shot on 24mm lens.
        """

        var parts: [[String: Any]] = [
            ["text": prompt],
            ["inlineData": ["mimeType": "image/jpeg", "data": base64Image]]
        ]
        for refData in referenceImages.prefix(3) {
            parts.append(["inlineData": ["mimeType": "image/jpeg", "data": refData.base64EncodedString()]])
        }

        let body: [String: Any] = [
            "contents": [["parts": parts]],
            "generationConfig": [
                "responseModalities": ["IMAGE"]
            ]
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = root["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            return snapshotData
        }

        for part in parts {
            if let inline = part["inlineData"] as? [String: Any],
               let b64 = inline["data"] as? String,
               let outData = Data(base64Encoded: b64) {
                return outData
            }
        }
        return snapshotData
    }

    static func localDemoProposal(for prompt: String) -> InteriorDesignProposal {
        let lower = prompt.lowercased()
        if lower.contains("japandi") || lower.contains("japon") || lower.contains("minimal") {
            return InteriorDesignProposal(
                styleTitle: "Japandi Serè",
                summary: "Parets blanc trencat càlid, parquet de roure clar, sofà de lli pedra i llum difusa minimalista.",
                wallColorHex: "#F5F1EA",
                floorColorHex: "#D2B48C",
                lightingPreset: "Llum matinal difusa",
                itemColorOverrides: [
                    FurnitureCategory.sofa.rawValue: "#DCD5C9",
                    FurnitureCategory.table.rawValue: "#C49E72",
                    FurnitureCategory.chair.rawValue: "#7E8275",
                    FurnitureCategory.rug.rawValue: "#EAE3D5"
                ],
                suggestedNewItems: [
                    .init(name: "Làmpada paper washi", category: .lamp, positionX: -1.8, positionZ: -1.4, width: 0.42, height: 1.55, depth: 0.42, colorHex: "#FBF6EC", materialNote: "Paper d'arròs")
                ]
            )
        } else if lower.contains("industrial") || lower.contains("loft") || lower.contains("fosc") {
            return InteriorDesignProposal(
                styleTitle: "Loft Industrial Urbà",
                summary: "Tons ciment càlid, cuir envellit, ferro negre mat i fusta de noguera fumada.",
                wallColorHex: "#D8D4CE",
                floorColorHex: "#7A6A5C",
                lightingPreset: "Focus càlids d'ambient",
                itemColorOverrides: [
                    FurnitureCategory.sofa.rawValue: "#7C4A2D",
                    FurnitureCategory.table.rawValue: "#2E2B29",
                    FurnitureCategory.storage.rawValue: "#333336",
                    FurnitureCategory.rug.rawValue: "#5B5E63"
                ],
                suggestedNewItems: [
                    .init(name: "Prestatgeria ferro i roure", category: .storage, positionX: 2.1, positionZ: -0.2, width: 0.90, height: 1.95, depth: 0.38, colorHex: "#2A2B2E", materialNote: "Acer negre")
                ]
            )
        } else {
            return InteriorDesignProposal(
                styleTitle: "Mediterrani Càlid",
                summary: "Parets de calç sorra, fusta clara natural, tocs de terracota, lli cru i vegetació mediterrània.",
                wallColorHex: "#F7F0E4",
                floorColorHex: "#CCA983",
                lightingPreset: "Sol de tarda mediterrani",
                itemColorOverrides: [
                    FurnitureCategory.sofa.rawValue: "#E5DDD0",
                    FurnitureCategory.table.rawValue: "#C69C6D",
                    FurnitureCategory.chair.rawValue: "#C46A4A",
                    FurnitureCategory.rug.rawValue: "#E8DEC8"
                ],
                suggestedNewItems: [
                    .init(name: "Olivera en test terracota", category: .decor, positionX: -2.0, positionZ: 1.4, width: 0.55, height: 1.45, depth: 0.55, colorHex: "#557A56", materialNote: "Fang cuit")
                ]
            )
        }
    }
}
