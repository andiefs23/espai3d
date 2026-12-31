# Espai3D — App nativa per a iPhone (SwiftUI + RoomPlan + RealityKit + Gemini)

Aplicació nativa per a iOS 17+ que permet escanejar qualsevol habitació amb el sensor LiDAR de l'iPhone Pro, convertir el mobiliari i decoració en un inventari 3D editable, eliminar objectes virtualment, aplicar dissenys d'interiors generats amb Gemini IA, capturar fotos fotorealistes i recórrer l'espai renovat en **VR 360° en primera persona amb giroscopi**.

## Requisits
- Mac amb **Xcode 15.4+**
- **iPhone 12 Pro / 13 Pro / 14 Pro / 15 Pro / 16 Pro** amb sensor LiDAR (iOS 17+) per a l'escaneig real amb Apple `RoomPlan` *(al simulador o iPhones sense LiDAR funciona igualment amb l'espai de demostració)*.
- *(Opcional)* Clau API de **Google Gemini** (`GEMINI_API_KEY`) per activar el disseny i el render fotorealista en viu; sense clau funciona el mode demo integrat.

## Com generar el projecte Xcode en 1 comanda
```bash
brew install xcodegen
cd ios-app
xcodegen generate
open Espai3D.xcodeproj
```

1. A Xcode, selecciona el teu **Signing Team** a *Signing & Capabilities*.
2. Connecta el teu iPhone per USB i prem **Run (⌘R)**.
3. A la pestanya **Disseny IA**, pots enganxar opcionalment la teva clau API de Gemini.
