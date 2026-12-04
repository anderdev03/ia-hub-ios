#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

struct ReadsNowReadingPager: View {
    let books: [Book]
    @ObservedObject var library: ReadsLibrary
    let onOpen: (Book) -> Void
    @State private var selection: String = ""

    var body: some View {
        VStack(spacing: 8) {
            TabView(selection: $selection) {
                ForEach(books) { book in
                    ReadsNowReadingWidget(book: book, library: library) { onOpen(book) }
                        .tag(book.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 152)
            HStack(spacing: 6) {
                ForEach(books) { book in
                    Circle()
                        .fill(book.id == current ? Palette.accent : Palette.soft)
                        .frame(width: 6, height: 6)
                }
            }
            .accessibilityHidden(true)
        }
        .onAppear { if selection.isEmpty { selection = books.first?.id ?? "" } }
    }

    private var current: String {
        books.contains { $0.id == selection } ? selection : (books.first?.id ?? "")
    }
}
#endif
