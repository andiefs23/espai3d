import SwiftUI
import PhotosUI
import UIKit

struct ContentView: View {
    @StateObject private var scannerVM = RoomScannerViewModel()
    @State private var selectedTab: Int = 0
    @State private var selectedItemID: UUID?
    @State private var showScannerSheet = false
    @State private var showVRMode = false

    // Gemini AI + Fotos de referència
    @State private var aiPrompt: String = "Estil mediterrani càlid amb fusta natural, lli cru i llum de tarda"
    @State private var apiKeyInput: String = ""
    @State private var isGeneratingAI: Bool = false
    @State private var latestProposal: InteriorDesignProposal?
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var referencePhotoData: [Data] = []

    // Fotos fotorealistes
    @State private var captureTrigger: Int = 0
    @State private var isRenderingPhoto: Bool = false
    @State private var captures: [PhotorealRenderCapture] = []

    private var aiService: GeminiInteriorService {
        GeminiInteriorService(apiKey: apiKeyInput)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            // 1. Mapa 3D Editable + Escaneig + Càmera + VR
            editor3DTab
                .tabItem { Label("Espai 3D", systemImage: "cube.transparent") }
                .tag(0)

            // 2. Inventari editable (eliminar virtualment / restaurar)
            inventoryTab
                .tabItem { Label("Inventari", systemImage: "list.bullet.clipboard") }
                .tag(1)

            // 3. Disseny d'Interiors amb IA (Gemini)
            aiDesignerTab
                .tabItem { Label("Disseny IA", systemImage: "wand.and.stars") }
                .tag(2)

            // 4. Galeria de fotos fotorealistes
            photosTab
                .tabItem { Label("Fotos", systemImage: "camera.aperture") }
                .tag(3)
        }
        .tint(.orange)
        .sheet(isPresented: $showScannerSheet) {
            scannerSheet
        }
        .fullScreenCover(isPresented: $showVRMode) {
            FirstPersonVRView(space: scannerVM.scannedSpace) {
                showVRMode = false
            }
        }
    }

    // MARK: - Tab 1: Mapa 3D Editable
    private var editor3DTab: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Room3DEditorView(
                    space: $scannerVM.scannedSpace,
                    selectedItemID: $selectedItemID,
                    captureTrigger: captureTrigger
                ) { snapshotData in
                    Task { await processPhotorealSnapshot(snapshotData) }
                }
                .ignoresSafeArea(edges: .bottom)

                VStack(spacing: 10) {
                    if let id = selectedItemID,
                       let idx = scannerVM.scannedSpace.items.firstIndex(where: { $0.id == id }) {
                        let item = scannerVM.scannedSpace.items[idx]
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.headline)
                                Text("\(item.category.rawValue) · \(item.dimensionsFormattedCm)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(role: .destructive) {
                                scannerVM.scannedSpace.items[idx].isVirtuallyRemoved = true
                                selectedItemID = nil
                            } label: {
                                Label("Eliminar", systemImage: "trash")
                                    .font(.subheadline.bold())
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(14)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }

                    HStack(spacing: 12) {
                        Button {
                            showScannerSheet = true
                        } label: {
                            Label("Escanejar", systemImage: "lidar.scanner")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))

                        Button {
                            captureTrigger += 1
                        } label: {
                            Label(isRenderingPhoto ? "Render..." : "Foto IA", systemImage: "camera.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isRenderingPhoto)

                        Button {
                            showVRMode = true
                        } label: {
                            Label("VR 360°", systemImage: "visionpro")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.indigo)
                    }
                }
                .padding()
            }
            .navigationTitle(scannerVM.scannedSpace.name)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - Tab 2: Inventari Editable
    private var inventoryTab: some View {
        NavigationStack {
            List {
                Section("Resum de l'espai") {
                    LabeledContent("Superfície", value: String(format: "%.1f m²", scannerVM.scannedSpace.areaSquareMeters))
                    LabeledContent("Elements actius", value: "\(scannerVM.scannedSpace.activeItems.count)")
                    LabeledContent("Eliminats virtualment", value: "\(scannerVM.scannedSpace.removedItems.count)")
                }

                Section("Mobiliari i decoració actius") {
                    ForEach($scannerVM.scannedSpace.items) { $item in
                        if !item.isVirtuallyRemoved {
                            HStack {
                                Image(systemName: item.category.sfSymbol)
                                    .foregroundStyle(.orange)
                                    .frame(width: 28)
                                VStack(alignment: .leading) {
                                    Text(item.name).font(.headline)
                                    Text("\(item.dimensionsFormattedCm) · \(item.materialNote)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    item.isVirtuallyRemoved = true
                                } label: {
                                    Image(systemName: "eye.slash")
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }

                if !scannerVM.scannedSpace.removedItems.isEmpty {
                    Section("Eliminats virtualment (restaurables)") {
                        ForEach($scannerVM.scannedSpace.items) { $item in
                            if item.isVirtuallyRemoved {
                                HStack {
                                    Text(item.name).strikethrough().foregroundStyle(.secondary)
                                    Spacer()
                                    Button("Restaurar") {
                                        item.isVirtuallyRemoved = false
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Inventari 3D")
        }
    }

    // MARK: - Tab 3: Disseny d'Interiors amb IA
    private var aiDesignerTab: some View {
        NavigationStack {
            Form {
                Section("Fotos de referència (inspiració)") {
                    PhotosPicker(
                        selection: $pickerItems,
                        maxSelectionCount: 4,
                        matching: .images
                    ) {
                        Label("Adjuntar fotos de referència (màx. 4)", systemImage: "photo.badge.plus")
                    }
                    .onChange(of: pickerItems) { _, newItems in
                        Task {
                            var loaded: [Data] = []
                            for item in newItems {
                                if let data = try? await item.loadTransferable(type: Data.self) {
                                    loaded.append(data)
                                }
                            }
                            referencePhotoData = loaded
                        }
                    }

                    if !referencePhotoData.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(Array(referencePhotoData.enumerated()), id: \.offset) { idx, data in
                                    if let uiImg = UIImage(data: data) {
                                        ZStack(alignment: .topTrailing) {
                                            Image(uiImage: uiImg)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 78, height: 78)
                                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                            Button {
                                                referencePhotoData.remove(at: idx)
                                            } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .foregroundStyle(.white, .black.opacity(0.75))
                                            }
                                            .offset(x: 4, y: -4)
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section("Quin estil vols per a l'espai?") {
                    TextEditor(text: $aiPrompt)
                        .frame(minHeight: 90)
                    Button {
                        Task { await requestAIDesign() }
                    } label: {
                        HStack {
                            Spacer()
                            if isGeneratingAI {
                                ProgressView().padding(.trailing, 6)
                            }
                            Text(isGeneratingAI ? "Generant proposta..." : "Generar disseny amb IA")
                                .bold()
                            Spacer()
                        }
                    }
                    .disabled(isGeneratingAI)
                }

                if let proposal = latestProposal {
                    Section("Proposta generada: \(proposal.styleTitle)") {
                        Text(proposal.summary)
                        LabeledContent("Il·luminació", value: proposal.lightingPreset)
                        Button("Aplicar al mapa 3D ara") {
                            applyProposal(proposal)
                            selectedTab = 0
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                Section("Configuració Gemini API (opcional)") {
                    SecureField("Clau API de Gemini (buit = mode demo)", text: $apiKeyInput)
                }
            }
            .navigationTitle("Disseny IA")
        }
    }

    // MARK: - Tab 4: Galeria de Fotos Realistes
    private var photosTab: some View {
        NavigationStack {
            Group {
                if captures.isEmpty {
                    ContentUnavailableView(
                        "Cap foto encara",
                        systemImage: "camera.aperture",
                        description: Text("Obre la pestanya Espai 3D i prem «Foto IA» per capturar una foto realista de l'espai renovat.")
                    )
                } else {
                    List(captures) { cap in
                        VStack(alignment: .leading, spacing: 8) {
                            if let data = cap.photorealImageData ?? cap.raw3DSnapshotData,
                               let uiImage = UIImage(data: data) {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFit()
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            Text(cap.promptUsed).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Fotos de l'espai")
        }
    }

    // MARK: - Sheet d'Escaneig RoomPlan LiDAR
    private var scannerSheet: some View {
        NavigationStack {
            Group {
                if scannerVM.supportsLiDARRoomPlan {
                    ZStack(alignment: .bottom) {
                        RoomPlanScannerRepresentable(isScanning: $scannerVM.isScanning) { room in
                            scannerVM.scannedSpace = scannerVM.convertCapturedRoom(room)
                            showScannerSheet = false
                        }
                        .ignoresSafeArea()

                        Button(scannerVM.isScanning ? "Finalitzar escaneig" : "Iniciar escaneig LiDAR") {
                            scannerVM.isScanning.toggle()
                        }
                        .buttonStyle(.borderedProminent)
                        .padding(.bottom, 32)
                    }
                } else {
                    ContentUnavailableView(
                        "Escàner LiDAR no detectat",
                        systemImage: "iphone.radiowaves.left.and.right",
                        description: Text("RoomPlan requereix un iPhone Pro amb sensor LiDAR. Pots fer servir l'espai de demostració per provar tot el flux 3D, IA i VR.")
                    )
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Tancar") { showScannerSheet = false }
                }
            }
        }
    }

    // MARK: - Accions IA i Render
    private func requestAIDesign() async {
        isGeneratingAI = true
        defer { isGeneratingAI = false }
        if let proposal = try? await aiService.generateInteriorProposal(
            for: scannerVM.scannedSpace,
            userPrompt: aiPrompt,
            referenceImages: referencePhotoData
        ) {
            latestProposal = proposal
        }
    }

    private func applyProposal(_ proposal: InteriorDesignProposal) {
        scannerVM.scannedSpace.wallColorHex = proposal.wallColorHex
        scannerVM.scannedSpace.floorColorHex = proposal.floorColorHex
        scannerVM.scannedSpace.lightingPreset = proposal.lightingPreset
        scannerVM.scannedSpace.appliedStyleName = proposal.styleTitle

        for idx in scannerVM.scannedSpace.items.indices {
            let catKey = scannerVM.scannedSpace.items[idx].category.rawValue
            if let newColor = proposal.itemColorOverrides[catKey] {
                scannerVM.scannedSpace.items[idx].colorHex = newColor
            }
        }

        for item in proposal.suggestedNewItems {
            scannerVM.scannedSpace.items.append(EditableFurnitureItem(
                name: item.name,
                category: item.category,
                position: SIMD3<Float>(item.positionX, item.height / 2, item.positionZ),
                dimensions: SIMD3<Float>(item.width, item.height, item.depth),
                colorHex: item.colorHex,
                materialNote: item.materialNote,
                addedByAI: true
            ))
        }
    }

    private func processPhotorealSnapshot(_ rawData: Data) async {
        isRenderingPhoto = true
        defer { isRenderingPhoto = false }
        let rendered = (try? await aiService.renderPhotorealisticPhoto(
            from: rawData,
            space: scannerVM.scannedSpace,
            stylePrompt: aiPrompt,
            referenceImages: referencePhotoData
        )) ?? rawData

        captures.insert(PhotorealRenderCapture(
            promptUsed: scannerVM.scannedSpace.appliedStyleName ?? aiPrompt,
            raw3DSnapshotData: rawData,
            photorealImageData: rendered
        ), at: 0)
        selectedTab = 3
    }
}
