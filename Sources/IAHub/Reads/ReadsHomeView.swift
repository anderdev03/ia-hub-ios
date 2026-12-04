#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

struct ReadsHomeView: View {
    @ObservedObject var library: ReadsLibrary
    @ObservedObject var sync: ReadsSync
    @ObservedObject var sessions: ReadsSessions
    let refresh: () async -> Void
    let onOpen: (Book) -> Void
    let onSettings: () -> Void
    let onClose: (() -> Void)?

    @AppStorage("reads.nextBook") private var nextBookID = ""
    @State private var serverStreak = 0

    var body: some View {
        ZStack {
            HubBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ReadsPageHeader(title: "Reads", onClose: onClose) {
                        streakChip
                        ReadsHeaderButton(symbol: "gearshape", label: "Ajustes", action: onSettings)
                    }
                    ReadsWeekGoalCard(sessions: sessions, library: library)
                    nowReading
                    journey
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
            }
            .refreshable {
                await refresh()
                await loadStreak()
            }
        }
        .task { await loadStreak() }
    }

    private var streakChip: some View {
        HStack(spacing: 4) {
            Image(systemName: "flame")
                .hubFont(\.subhead, weight: .light)
            Text("\(streak)")
                .hubFont(\.subhead, weight: .semibold, digits: true)
        }
        .foregroundStyle(streak > 0 ? Palette.orange : Palette.textTertiary)
        .padding(.horizontal, 12)
        .frame(height: 40)
        .glassCapsule()
        .accessibilityLabel("Racha de \(streak) \(streak == 1 ? "día" : "días")")
    }

    @ViewBuilder
    private var nowReading: some View {
        let books = library.state.readingBooks.filter { library.available.contains($0.id) }
        if books.count == 1, let book = books.first {
            ReadsNowReadingWidget(book: book, library: library) { onOpen(book) }
        } else if books.count > 1 {
            ReadsNowReadingPager(books: books, library: library, onOpen: onOpen)
        }
    }

    private var softDivider: some View {
        Rectangle()
            .fill(Palette.divider.opacity(0.6))
            .frame(height: 1)
            .padding(.horizontal, 24)
            .padding(.vertical, 2)
    }

    @ViewBuilder
    private var journey: some View {
        if !library.state.books.isEmpty, library.state.currentlyReading != nil || library.state.lastFinished != nil || !library.state.unreadBooks.isEmpty {
            ReadsJourneyView(library: library, nextBookID: $nextBookID, onOpen: onOpen)
        }
    }

    private var streak: Int {
        let calendar = Calendar.current
        let local = ReadingStats.summary(sessions: sessions.all, now: Date(), calendar: calendar).currentStreak
        return max(local, serverStreak)
    }

    private func loadStreak() async {
        guard sync.isConfigured, let client = sync.client(), let overview = try? await client.fetchStatsOverview() else { return }
        serverStreak = overview.currentStreak
    }

}
#endif
