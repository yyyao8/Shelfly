import SwiftUI
import UIKit

struct BookCoverThumbnail: View {
    let book: Book
    var width: CGFloat = 48

    var body: some View {
        Group {
            if let path = book.coverPath {
                let url = CoverImageService().absoluteURL(for: path)
                if let image = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else { placeholder }
            } else { placeholder }
        }
        .frame(width: width, height: width * 1.45)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
    }

    private var placeholder: some View {
        ZStack {
            Color.brown.gradient
            Text(book.title.prefix(2)).font(.caption.bold()).foregroundStyle(.white).multilineTextAlignment(.center)
        }
    }
}
