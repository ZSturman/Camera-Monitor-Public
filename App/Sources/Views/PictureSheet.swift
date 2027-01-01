import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import Photos
import UIKit
#endif

/// A picture just taken from a camera: look at it, keep it or send it.
struct Picture: Identifiable, Transferable {
    let id = UUID()
    let data: Data
    let name: String

    init(data: Data, camera: String, date: Date = .now) {
        self.data = data
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        name = camera.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-") + " " + format.string(from: date)
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { $0.data }.suggestedFileName { $0.name + ".jpg" }
    }
}

struct PictureSheet: View {
    @Environment(\.dismiss) private var dismiss
    let picture: Picture
    @State private var message: String?
    @State private var denied = false
    @State private var isExporting = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let image = CameraTile.decodeFull(picture.data) {
                    Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .accessibilityLabel(picture.name)
                }
                if let message { Text(message).foregroundStyle(.secondary).accessibilityIdentifier("picture.message") }
                #if os(iOS)
                if denied, let settings = URL(string: UIApplication.openSettingsURLString) { Link("Open Settings", destination: settings) }
                #endif
                HStack {
                    #if os(iOS)
                    Button("Save to Photos", systemImage: "square.and.arrow.down") { Task { await saveToPhotos() } }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("picture.save")
                    #else
                    Button("Save…", systemImage: "square.and.arrow.down") { isExporting = true }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("picture.save")
                    #endif
                    ShareLink(item: picture, preview: SharePreview(picture.name)) { Label("Share", systemImage: "square.and.arrow.up") }
                        .buttonStyle(.bordered)
                }
                .controlSize(.large)
                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle("Picture")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .fileExporter(isPresented: $isExporting, document: PictureDocument(data: picture.data), contentType: .jpeg, defaultFilename: picture.name) { result in
                switch result {
                case .success: message = "Saved."
                case let .failure(error): message = describe(error)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 440)
        #endif
    }

    #if os(iOS)
    private func saveToPhotos() async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            denied = true
            message = "Camera Monitor isn’t allowed to add to Photos. You can allow it in Settings, or share the picture instead."
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges { [picture] in
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = picture.name + ".jpg"
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: picture.data, options: options)
            }
            message = "Saved to Photos."
        } catch { message = "The picture couldn’t be saved. \(describe(error))" }
    }
    #endif
}

private struct PictureDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.jpeg]
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
