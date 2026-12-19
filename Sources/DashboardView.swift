import SwiftUI

struct Surface: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        content.background(shape.fill(scheme == .dark ? Color.white.opacity(0.065) : .white)
            .shadow(color: .black.opacity(0.045), radius: 6, y: 3))
            .overlay(shape.strokeBorder(.primary.opacity(0.075)))
    }
}

struct DashboardView: View {
    let state: WindowState
    @State private var diagnostics = false
    var body: some View {
        let data = state.snapshot
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("page.overview")).font(.system(size: 25, weight: .bold))
                    Text(L("updated", Language.shared.time(data.updated)))
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer()
                Button { state.menu?.refresh() } label: {
                    HStack(spacing: 7) {
                        if data.refreshing {
                            ProgressView().controlSize(.small)
                        } else { Image(systemName: "arrow.clockwise") }
                        Text(data.refreshing ? L("refreshing") : L("refresh"))
                    }.fixedSize()
                }.controlSize(.large).disabled(data.refreshing || data.sleeping)
                    .keyboardShortcut("r")
            }.padding(.bottom, 23)
            HStack(spacing: 17) {
                ForEach(DeviceRole.allCases, id: \.self) { role in
                    DeviceCard(role: role, reading: data.reading(role), pending: data.updated == nil,
                               sleeping: data.sleeping)
                }
            }
            HStack(spacing: 16) {
                Label(L("every", Language.shared.minutes(state.options.interval)), systemImage: "clock")
                Label(L(data.readings.count == 1 ? "count.one" : "count.other", data.readings.count), systemImage: "checkmark.circle")
                Label(state.options.direct ? L("direct.on") : L("direct.off"), systemImage: "antenna.radiowaves.left.and.right")
                Spacer()
                Button { diagnostics.toggle() } label: {
                    Label(L("diagnose"), systemImage: "info.circle")
                }.buttonStyle(.plain).foregroundStyle(Color.jade)
                    .popover(isPresented: $diagnostics, arrowEdge: .top) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(L("diag.title")).font(.headline)
                            Text(data.diagnostic).fixedSize(horizontal: false, vertical: true)
                            Text(L("diag.hint")).foregroundStyle(.secondary)
                        }.frame(width: 265, alignment: .leading).padding()
                    }
            }.font(.callout).foregroundStyle(.secondary).labelStyle(.titleAndIcon)
                .padding(.top, 22).padding(.horizontal, 4)
        }
    }
}

struct DeviceCard: View {
    let role: DeviceRole
    let reading: Reading?
    let pending: Bool
    let sleeping: Bool
    private var percent: Int? { BatterySource.percentage(reading?.percent) }
    private var status: String {
        if sleeping { return L("paused") }
        if pending { return L("detecting") }
        if reading == nil { return L("missing") }
        return percent == nil ? L("detected") : L("connected")
    }
    var body: some View {
        let row = BarRow.make(role, reading: reading)
        let color = percent == nil ? Color.secondary : row.tone == .normal ? .jade : Color(nsColor: row.tone.color)
        VStack(spacing: 0) {
            HStack {
                Label(role.label, systemImage: role.symbol).font(.system(size: 13, weight: .medium))
                Spacer()
                HStack(spacing: 5) {
                    Circle().fill(reading == nil ? Color.secondary : .jade).frame(width: 7, height: 7)
                    Text(status).font(.callout)
                }
            }.foregroundStyle(.secondary)
            Spacer(minLength: 6)
            Image(nsImage: DeviceArt.image(role)).resizable().scaledToFit()
                .opacity(reading == nil ? 0.38 : 1).frame(height: 126).accessibilityHidden(true)
            Spacer(minLength: 5)
            Text(reading?.name ?? role.label).font(.system(size: 19, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.7).help(reading?.name ?? role.label)
            HStack(spacing: 5) {
                if row.tone == .charging { Image(systemName: "bolt.fill").font(.title2).foregroundStyle(.green) }
                Text(row.value).accessibilityLabel(Text(percent == nil ? L("unavailable") : row.value)).font(.system(size: 45, weight: .semibold, design: .rounded))
                    .monospacedDigit().foregroundStyle(row.tone == .normal ? Color.primary : color)
            }.frame(height: 65)
            GeometryReader { proxy in
                Capsule().fill(.primary.opacity(0.09))
                    .overlay(alignment: .leading) {
                        Capsule().fill(color).frame(width: proxy.size.width * CGFloat(percent ?? 0) / 100)
                    }
            }.frame(height: 7).padding(.horizontal, 13).padding(.top, 3)
            Text(reading != nil && percent == nil ? L("unavailable") : " ")
                .font(.caption).foregroundStyle(.secondary).padding(.top, 5)
            Spacer(minLength: 3)
            Divider()
            HStack {
                detail(L("charge.status"), reading?.charge.label ?? "--")
                Divider().frame(height: 29)
                detail(L("connection"), reading?.connection ?? "--")
            }.padding(.top, 15)
        }.padding(.horizontal, 19).padding(.vertical, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity).modifier(Surface())
    }
    private func detail(_ label: String, _ value: String) -> some View {
        VStack(spacing: 5) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.body.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
        }.frame(maxWidth: .infinity)
    }
}
