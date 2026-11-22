#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import Charts
import GymKit

struct GymStrengthSection: View {
    @ObservedObject var store: GymStore
    @State private var picking = false

    var body: some View {
        if let data = store.strength {
            if data.exercise == nil {
                EmptyNote(text: StrengthData.noWeightedSets)
            } else {
                VStack(alignment: .leading, spacing: 28) {
                    curveSection(data)
                    recordsSection(data)
                }
                .opacity(store.strengthLoading ? 0.55 : 1)
                .animation(.easeInOut(duration: 0.2), value: store.strengthLoading)
            }
        } else if store.strengthFailed {
            EmptyNote(text: "No se pudo cargar la fuerza. Desliza hacia abajo para reintentar.")
        } else {
            SkeletonCard(height: 360)
        }
    }

    private func curveSection(_ data: StrengthData) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CaptionLabel(text: "Curva de fuerza · 1RM estimado").padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 16) {
                if let exercise = data.exercise {
                    Button {
                        Haptics.tap()
                        picking = true
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(exercise.name).font(.system(size: 16, weight: .medium)).lineLimit(1)
                                Text(exercise.subtitle).font(.caption).foregroundStyle(Palette.textSecondary).lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.down").font(.system(size: 13, weight: .light)).foregroundStyle(Palette.textTertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Elegir ejercicio, ahora \(exercise.name)")
                    Hairline()
                }
                if let message = data.curveMessage {
                    Text(message).font(.subheadline).foregroundStyle(Palette.textSecondary)
                } else {
                    StrengthChart(curve: data.curve)
                }
                if let note = data.bestNote {
                    Text(note).font(.caption).foregroundStyle(Palette.textSecondary)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard()
        }
        .sheet(isPresented: $picking) {
            ExercisePickerSheet(options: data.exercises, selectedId: data.exerciseId) { id in
                store.strengthExerciseId = id
            }
        }
    }

    private func recordsSection(_ data: StrengthData) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            CaptionLabel(text: "Récords por repeticiones").padding(.horizontal, 4)
            if data.records.isEmpty {
                EmptyNote(text: StrengthData.noRecords)
            } else {
                FlatList(data.records) { record in
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(record.label).font(.system(size: 15))
                            Text(StrengthAxis.recordDate(record.date)).font(.caption).foregroundStyle(Palette.textSecondary)
                        }
                        Spacer(minLength: 8)
                        Text(GymText.setLabel(weight: record.weight, reps: record.reps))
                            .font(.system(size: 15, weight: .medium))
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 11)
                }
            }
        }
    }
}

private struct StrengthPlot: Identifiable {
    let point: StrengthPoint
    let time: Int

    var id: String { point.id }
}

struct StrengthChart: View {
    let curve: [StrengthPoint]
    @State private var selected: String?

    var body: some View {
        if let axis = StrengthAxis.make(dates: curve.map(\.date)), axis.max > axis.min {
            let plots = curve.compactMap { point in axis.time(point.date).map { StrengthPlot(point: point, time: $0) } }
            VStack(alignment: .leading, spacing: 10) {
                readout(plots)
                chart(axis, plots)
            }
        }
    }

    private func readout(_ plots: [StrengthPlot]) -> some View {
        Group {
            if let plot = plots.first(where: { $0.id == selected }) {
                Text("\(StrengthAxis.longLabel(plot.point.date)) · 1RM est. \(GymText.kgES(plot.point.e1rm)) kg · \(GymText.setLabel(weight: plot.point.weight, reps: plot.point.reps))")
                    .foregroundStyle(Palette.textSecondary)
            } else {
                Text("Toca un punto para ver el detalle").foregroundStyle(Palette.textTertiary)
            }
        }
        .font(.caption)
        .monospacedDigit()
        .lineLimit(2)
        .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
    }

    private func chart(_ axis: StrengthAxis, _ plots: [StrengthPlot]) -> some View {
        Chart {
            ForEach(plots) { plot in
                LineMark(x: .value("Día", plot.time), y: .value("1RM", plot.point.e1rm))
                    .interpolationMethod(.linear)
                    .foregroundStyle(GymStyle.chart)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                PointMark(x: .value("Día", plot.time), y: .value("1RM", plot.point.e1rm))
                    .foregroundStyle(GymStyle.chart)
                    .symbolSize(plot.id == selected ? 90 : 26)
            }
            if let plot = plots.first(where: { $0.id == selected }) {
                RuleMark(x: .value("Día", plot.time))
                    .foregroundStyle(Palette.textTertiary.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .chartXScale(domain: axis.min...axis.max)
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: axis.ticks) { value in
                AxisValueLabel {
                    if let time = value.as(Int.self) {
                        Text(axis.label(time)).font(.system(size: 11)).foregroundStyle(Palette.textTertiary)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Palette.divider.opacity(0.5))
                AxisValueLabel {
                    if let kg = value.as(Double.self) {
                        Text("\(GymText.kgES(kg)) kg").font(.system(size: 11)).foregroundStyle(Palette.textTertiary)
                    }
                }
            }
        }
        .chartPlotStyle { plot in plot.padding(.horizontal, 14) }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture().onEnded { value in
                            let origin = geo[proxy.plotAreaFrame].origin
                            guard let time: Int = proxy.value(atX: value.location.x - origin.x) else { return }
                            let nearest = plots.min { abs($0.time - time) < abs($1.time - time) }
                            Haptics.selection()
                            selected = nearest?.id == selected ? nil : nearest?.id
                        }
                    )
            }
        }
        .frame(height: 208)
    }
}

struct ExercisePickerSheet: View {
    let options: [StrengthOption]
    let selectedId: String?
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var category: String?
    @State private var sort: ExerciseSort = .sessions
    @State private var searchOpen = false
    @FocusState private var searchFocused: Bool

    private var filtered: [StrengthOption] {
        ExercisePicker.apply(options, query: query, category: category, sort: sort)
    }

    private var filtering: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty || category != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Hairline()
            list
        }
        .foregroundStyle(Palette.textPrimary)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheetSurface()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Elegir ejercicio").font(.system(size: 16, weight: .semibold))
                    Text(ExercisePicker.caption(total: options.count, shown: filtered.count, filtering: filtering))
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
                Spacer(minLength: 8)
                Button {
                    Haptics.selection()
                    sort = sort.toggled
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: sort == .sessions ? "flame" : "textformat.abc").font(.system(size: 12, weight: .regular))
                        Text(sort.label).font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(Palette.soft))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(sort == .sessions ? "Ordenar de la A a la Z" : "Ordenar por más entrenados")
            }
            chipsRow
        }
        .padding(.horizontal, 18)
        .padding(.top, 24)
        .padding(.bottom, 12)
    }

    private var chipsRow: some View {
        ZStack(alignment: .trailing) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ExercisePicker.chips(options)) { chip in chipView(chip) }
                }
                .padding(.trailing, 40)
            }
            .opacity(searchOpen ? 0 : 1)
            .allowsHitTesting(!searchOpen)
            .accessibilityHidden(searchOpen)
            searchControl
        }
        .frame(height: 32)
    }

    private func chipView(_ chip: ExerciseChip) -> some View {
        let active = chip.value == category
        return Button {
            Haptics.selection()
            category = chip.value
        } label: {
            HStack(spacing: 6) {
                Text(chip.label)
                Text("\(chip.count)").monospacedDigit().opacity(0.6)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(active ? Palette.accent : Palette.textSecondary)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(active ? Palette.accent.opacity(0.16) : Palette.soft))
            .overlay(Capsule().strokeBorder(active ? Palette.accent.opacity(0.55) : Color.clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    private var searchControl: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    if searchOpen {
                        TextField(
                            "Buscar ejercicio",
                            text: $query,
                            prompt: Text("Buscar ejercicio").foregroundColor(Palette.textTertiary.opacity(0.7))
                        )
                        .font(.system(size: 14))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($searchFocused)
                        .onAppear { searchFocused = true }
                        .padding(.leading, 14)
                    }
                    Button {
                        if searchOpen {
                            query = ""
                            searchFocused = false
                        }
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { searchOpen.toggle() }
                    } label: {
                        Image(systemName: searchOpen ? "xmark" : "magnifyingglass")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(searchOpen || !query.isEmpty ? Palette.accent : Palette.textSecondary)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(searchOpen ? "Cerrar búsqueda" : "Buscar ejercicio")
                }
                .frame(width: searchOpen ? geo.size.width : 32, height: 32)
                .background(Capsule().fill(searchOpen || !query.isEmpty ? Palette.accent.opacity(0.12) : Palette.soft))
            }
        }
        .frame(height: 32)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if filtered.isEmpty {
                    VStack(spacing: 12) {
                        Text(ExercisePicker.emptyMessage(query: query)).font(.subheadline).foregroundStyle(Palette.textSecondary)
                        Button {
                            query = ""
                            category = nil
                        } label: {
                            Text("Quitar filtros").font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.accent).padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 56)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 12, alignment: .top)], spacing: 2) {
                        ForEach(filtered) { item in row(item).id(item.id) }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                guard let selectedId else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    proxy.scrollTo(selectedId, anchor: .center)
                }
            }
        }
    }

    private func row(_ item: StrengthOption) -> some View {
        let active = item.id == selectedId
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button {
            Haptics.tap()
            onPick(item.id)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                ExerciseImageView(urls: item.imageUrls, muscles: item.primaryMuscles, category: item.category, thumb: true)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(active ? Palette.accent : Palette.textPrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    Text(item.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if active {
                    Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.accent)
                } else {
                    Text("\(item.sessions) ses.")
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Palette.soft))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(shape.fill(active ? Palette.accent.opacity(0.14) : Color.clear))
            .overlay(shape.strokeBorder(active ? Palette.accent.opacity(0.5) : Color.clear, lineWidth: 1.5))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}
#endif
