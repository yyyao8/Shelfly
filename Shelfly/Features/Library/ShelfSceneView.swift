import RealityKit
import SwiftUI
import UIKit

struct ShelfSceneView: UIViewRepresentable {
    let books: [Book]
    let onSelect: (UUID) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onSelect: onSelect) }

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        view.environment.background = .color(UIColor(red: 0.91, green: 0.87, blue: 0.80, alpha: 1))
        let anchor = AnchorEntity(world: .zero)
        context.coordinator.anchor = anchor
        addWoodShelf(to: anchor)
        view.scene.addAnchor(anchor)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.didTap(_:)))
        view.addGestureRecognizer(tap)
        context.coordinator.view = view
        context.coordinator.updateBooks(books)
        return view
    }

    func updateUIView(_ view: ARView, context: Context) {
        context.coordinator.onSelect = onSelect
        context.coordinator.updateBooks(books)
    }

    private func addWoodShelf(to anchor: AnchorEntity) {
        let wood = SimpleMaterial(color: UIColor(red: 0.36, green: 0.23, blue: 0.15, alpha: 1), isMetallic: false)
        let back = ModelEntity(mesh: .generateBox(size: [1.8, 1.8, 0.07]), materials: [wood])
        back.position = [0, 0.28, -0.24]
        anchor.addChild(back)
        for y: Float in [-0.48, 0.08, 0.64] {
            let shelf = ModelEntity(mesh: .generateBox(size: [1.9, 0.075, 0.46]), materials: [wood])
            shelf.position = [0, y, 0]
            anchor.addChild(shelf)
        }
    }

    @MainActor final class Coordinator: NSObject {
        weak var view: ARView?
        var anchor: AnchorEntity?
        var onSelect: (UUID) -> Void
        private var entities: [UUID: Entity] = [:]
        private var frontCovers: [UUID: ModelEntity] = [:]
        private var coverPaths: [UUID: String] = [:]

        init(onSelect: @escaping (UUID) -> Void) { self.onSelect = onSelect }

        func updateBooks(_ books: [Book]) {
            guard let anchor else { return }
            let incomingIDs = Set(books.map(\.id))
            let removedIDs = entities.keys.filter { !incomingIDs.contains($0) }
            for id in removedIDs {
                entities.removeValue(forKey: id)?.removeFromParent()
                frontCovers[id] = nil
                coverPaths[id] = nil
            }
            for (index, book) in books.enumerated() {
                if entities[book.id] == nil {
                    let entity = makeBookEntity(id: book.id, index: index)
                    anchor.addChild(entity)
                    entities[book.id] = entity
                }
                entities[book.id]?.position = [Float(index % 12) * 0.145 - 0.8, Float(index / 12) * 0.56 - 0.2, 0.12]
                let path = book.coverPath ?? ""
                if coverPaths[book.id] != path {
                    coverPaths[book.id] = path
                    loadCover(for: book.id, path: book.coverPath)
                }
            }
        }

        private func loadCover(for id: UUID, path: String?) {
            guard let path, let front = frontCovers[id] else { return }
            let url = CoverImageService().absoluteURL(for: path)
            guard FileManager.default.fileExists(atPath: url.path) else { return }
            Task { @MainActor [weak self, weak front] in
                guard let texture = try? await TextureResource(contentsOf: url, withName: "shelf-cover-\(id.uuidString)"),
                      let self, let front, self.frontCovers[id] === front else { return }
                var material = SimpleMaterial(color: .white, isMetallic: false)
                material.color = .init(tint: .white, texture: MaterialParameters.Texture(texture))
                front.model?.materials = [material]
            }
        }

        @objc func didTap(_ gesture: UITapGestureRecognizer) {
            guard let view, let anchor else { return }
            let hits = view.hitTest(gesture.location(in: view), query: .nearest, mask: .all)
            var entity = hits.first?.entity
            while let current = entity {
                if current.name.hasPrefix("book-") {
                    if let id = UUID(uuidString: String(current.name.dropFirst(5))) { onSelect(id) }
                    return
                }
                entity = current.parent
            }
            _ = anchor
        }

        private func makeBookEntity(id: UUID, index: Int) -> Entity {
            let root = Entity()
            root.name = "book-\(id.uuidString)"
            let row = index / 12
            let column = index % 12
            root.position = [Float(column) * 0.145 - 0.8, Float(row) * 0.56 - 0.2, 0.12]
            let hue = CGFloat((index * 37) % 255) / 255
            let cover = UIColor(hue: hue, saturation: 0.52, brightness: 0.62, alpha: 1)
            let coverMaterial = SimpleMaterial(color: cover, isMetallic: false)
            let pageMaterial = SimpleMaterial(color: UIColor(red: 0.91, green: 0.87, blue: 0.75, alpha: 1), isMetallic: false)
            let pages = ModelEntity(mesh: .generateBox(size: [0.11, 0.38, 0.045]), materials: [pageMaterial])
            pages.position = [0.012, 0, 0]
            let front = ModelEntity(mesh: .generateBox(size: [0.125, 0.40, 0.012]), materials: [coverMaterial])
            front.position = [0.012, 0, 0.029]
            let spine = ModelEntity(mesh: .generateBox(size: [0.014, 0.40, 0.058]), materials: [coverMaterial])
            spine.position = [-0.05, 0, 0]
            front.name = "front-cover"
            frontCovers[id] = front
            root.addChild(pages)
            root.addChild(front)
            root.addChild(spine)
            root.generateCollisionShapes(recursive: true)
            return root
        }
    }
}
