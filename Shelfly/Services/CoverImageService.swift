import Foundation
import UIKit

struct CoverImageService {
    private let root: URL

    init(root: URL? = nil) {
        self.root = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Shelfly/Covers", isDirectory: true)
    }

    func makeCover(title: String, bookID: UUID) throws -> String {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let palette: [UIColor] = [
            UIColor(red: 0.35, green: 0.22, blue: 0.16, alpha: 1),
            UIColor(red: 0.20, green: 0.31, blue: 0.29, alpha: 1),
            UIColor(red: 0.43, green: 0.28, blue: 0.20, alpha: 1),
            UIColor(red: 0.27, green: 0.29, blue: 0.39, alpha: 1),
            UIColor(red: 0.42, green: 0.31, blue: 0.23, alpha: 1)
        ]
        let paletteIndex = Int(bookID.uuidString.prefix(2), radix: 16) ?? 0
        let color = palette[paletteIndex % palette.count]
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 900))
        let image = renderer.image { context in
            color.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 600, height: 900))
            UIColor.white.withAlphaComponent(0.25).setStroke()
            let border = UIBezierPath(roundedRect: CGRect(x: 34, y: 34, width: 532, height: 832), cornerRadius: 4)
            border.lineWidth = 2
            border.stroke()
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 48, weight: .semibold),
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph
            ]
            (title as NSString).draw(in: CGRect(x: 70, y: 330, width: 460, height: 240), withAttributes: attributes)
            ("S H E L F L Y" as NSString).draw(
                in: CGRect(x: 70, y: 760, width: 460, height: 44),
                withAttributes: [.font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor.white.withAlphaComponent(0.7), .paragraphStyle: paragraph]
            )
        }
        let name = "\(bookID.uuidString).jpg"
        guard let data = image.jpegData(compressionQuality: 0.88) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: root.appendingPathComponent(name), options: .atomic)
        return "Covers/\(name)"
    }

    func absoluteURL(for relativePath: String) -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Shelfly", isDirectory: true)
            .appendingPathComponent(relativePath)
    }

    func replaceCover(from source: URL, bookID: UUID) throws -> String {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        guard let image = UIImage(contentsOfFile: source.path),
              let data = image.jpegData(compressionQuality: 0.9) else { throw CocoaError(.fileReadCorruptFile) }
        let filename = "\(bookID.uuidString)-\(UUID().uuidString).jpg"
        try data.write(to: root.appendingPathComponent(filename), options: .atomic)
        return "Covers/\(filename)"
    }
}
