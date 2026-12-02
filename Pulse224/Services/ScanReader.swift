//
//  ScanReader.swift
//  Lia
//
//  Scansione di un foglio con la fotocamera (VisionKit) e lettura del testo SUL DISPOSITIVO (Vision).
//  Nessuna immagine o testo esce dall'iPhone. Il testo letto passa poi allo stesso
//  analizzatore dei PDF (date, cose da fare, frase originale).
//

import SwiftUI
import Vision
#if os(iOS)
import UIKit
#endif

enum ScanReader {
    /// Riconosce il testo italiano nelle immagini, in ordine di pagina e di riga.
    nonisolated static func recognizeText(in images: [CGImage]) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            var pages: [String] = []
            for image in images {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["it-IT"]
                request.usesLanguageCorrection = true
                let handler = VNImageRequestHandler(cgImage: image, options: [:])
                try handler.perform([request])
                let lines = (request.results ?? [])
                    .compactMap { $0.topCandidates(1).first?.string }
                pages.append(lines.joined(separator: "\n"))
            }
            return pages.joined(separator: "\n\n")
        }.value
    }

}

#if os(iOS)
/// Fotocamera semplice: si scatta una foto del foglio, come una foto normale.
/// Il testo lo legge poi Vision, e l'AI sul dispositivo estrae appuntamento e cose da fare.
struct DocumentCameraView: UIViewControllerRepresentable {
    static var isSupported: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    let onFinish: ([CGImage]) -> Void
    let onCancel: () -> Void
    let onError: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: DocumentCameraView
        init(_ parent: DocumentCameraView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            guard let photo = info[.originalImage] as? UIImage, let image = Self.upright(photo) else {
                parent.onError(); return
            }
            parent.onFinish([image])
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.onCancel() }

        /// Raddrizza la foto (orientamento del telefono) prima di leggerne il testo.
        static func upright(_ photo: UIImage) -> CGImage? {
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1
            let maxSide: CGFloat = 2400
            let scale = min(1, maxSide / max(photo.size.width, photo.size.height))
            let size = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
            return UIGraphicsImageRenderer(size: size, format: format).image { _ in
                photo.draw(in: CGRect(origin: .zero, size: size))
            }.cgImage
        }
    }
}
#endif
