import SwiftUI

struct ModuleSettings: View {
    @Bindable var store: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 2) {
                ForEach(store.values.visibleSections, id: \.self) { section in
                    VStack(spacing: 4) {
                        Image(systemName: section.icon).frame(height: 17)
                        Text(section.rawValue).font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(section == store.values.visibleSections.first ? store.values.accentColor :
                                        .white.opacity(0.72))
                    .frame(width: 62, height: 42)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(.black, in: RoundedRectangle(cornerRadius: 13))
            .accessibilityElement(children: .combine)
            Text("Drag rows or use the arrows to arrange tabs. Keep at least one enabled.")
                .foregroundStyle(.secondary)
            List {
                ForEach(store.values.order, id: \.self) { section in
                    row(section)
                }
                .onMove { source, destination in
                    store.values.order.move(fromOffsets: source, toOffset: destination)
                }
            }
            .listStyle(.plain)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator.opacity(0.45)))
            Text("Turning off Player pauses connections. Shelf keeps its files until you quit. Clipboard pauses recording until you resume it.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
    }

    private func row(_ section: IslandSection) -> some View {
        let enabled = store.values.isEnabled(section)
        return HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.tertiary).accessibilityHidden(true)
            Image(systemName: section.icon)
                .frame(width: 24)
                .foregroundStyle(enabled ? Color.accentColor : .secondary)
            Text(section.rawValue)
                .foregroundStyle(enabled ? .primary : .secondary)
            Spacer()
            directionButton(section, up: true)
            directionButton(section, up: false)
            Divider().frame(height: 18).padding(.horizontal, 4)
            Toggle(section.rawValue, isOn: Binding(
                get: { store.values.isEnabled(section) },
                set: { store.values.setEnabled($0, for: section) }
            ))
            .labelsHidden().toggleStyle(.switch)
            .disabled(enabled && store.values.visibleSections.count == 1)
        }
        .frame(height: 51)
        .contentShape(Rectangle())
        .padding(.horizontal, 6)
    }

    private func directionButton(_ section: IslandSection, up: Bool) -> some View {
        let label = "Move \(section.rawValue) \(up ? "up" : "down")"
        return Button {
            guard let index = store.values.order.firstIndex(of: section) else { return }
            let next = index + (up ? -1 : 1)
            guard store.values.order.indices.contains(next) else { return }
            store.values.order.swapAt(index, next)
        } label: {
            Image(systemName: up ? "chevron.up" : "chevron.down")
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 22, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(section == (up ? store.values.order.first : store.values.order.last))
        .accessibilityLabel(label)
        .help(label)
    }
}
