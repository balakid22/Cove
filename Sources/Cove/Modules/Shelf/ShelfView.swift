import SwiftUI

struct ShelfView: View {
    let shelf: FileShelf
    let accent: Color
    let target: ShelfTarget?
    let directAirDrop: Bool

    var body: some View {
        if let target {
            HStack(spacing: 10) {
                zone("Add to Shelf", icon: "tray.and.arrow.down", active: target == .shelf)
                if directAirDrop {
                    zone("AirDrop", icon: "airplayaudio", active: target == .airDrop)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 16)
        } else {
            VStack(spacing: 10) {
                if shelf.files.isEmpty {
                    emptyShelf
                } else {
                    fileList
                }
                if let notice = shelf.notice {
                    Text(notice).foregroundStyle(.orange).lineLimit(1).truncationMode(.middle)
                } else if shelf.receiving {
                    Text("Receiving files…")
                } else if shelf.files.isEmpty {
                    Text("The shelf clears when you quit Cove.")
                } else {
                    actions
                }
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white.opacity(0.68))
            .padding(.top, 6)
            .padding(.bottom, 16)
            .buttonStyle(.plain)
        }
    }

    private func zone(_ name: String, icon: String, active: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(spacing: 10) {
            Image(systemName: icon).symbolRenderingMode(.monochrome).font(.system(size: 30, weight: .medium))
            Text(name).font(.system(size: 15, weight: .semibold))
        }
        .foregroundStyle(active ? accent : .white.opacity(0.72))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(active ? accent.opacity(0.13) : .white.opacity(0.06), in: shape)
        .overlay(shape.strokeBorder(active ? accent : .white.opacity(0.23),
                                    style: StrokeStyle(lineWidth: 1.3, dash: active ? [] : [5, 4])))
    }

    private var emptyShelf: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button { shelf.chooseFiles() } label: {
            VStack(spacing: 7) {
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 26)).foregroundStyle(accent)
                Text("Drop files here").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                Text("or click to choose files and folders")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(accent.opacity(0.065), in: shape)
            .overlay(shape.strokeBorder(accent.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            .contentShape(shape)
        }
        .padding(.horizontal, 16)
    }

    private var fileList: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 9) {
                    ForEach(shelf.files, id: \.self) { file in
                        FileTile(file: file, shelf: shelf, accent: accent)
                            .id(file)
                    }
                }
                .padding(.horizontal, 16)
            }
            .onChange(of: shelf.files.first) { _, first in
                if let first { reader.scrollTo(first, anchor: .leading) }
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 9) {
            action("plus", label: "Add files") { shelf.chooseFiles() }
            action("eye", label: "Quick Look") {
                if let item = shelf.previewItem { shelf.showPreview(item) }
            }
            .disabled(shelf.previewItem == nil)
            .opacity(shelf.previewItem == nil ? 0.4 : 1)

            if !shelf.selection.isEmpty {
                Button("\(shelf.selection.count) selected") { shelf.deselectAll() }
                .foregroundStyle(accent)
                .help("Deselect all")
            } else {
                Text(shelf.files.count == 1 ? "1 item" : "\(shelf.files.count) items")
            }
            Spacer(minLength: 0)
            Button("Clear") { shelf.clear() }
                .help("Remove all items from the shelf")
                .padding(.trailing, 4)
            Button { _ = shelf.share(shelf.shareItems) } label: {
                HStack(spacing: 6) {
                    Image(systemName: "airplayaudio").symbolRenderingMode(.monochrome)
                    Text(shelf.sharing ? "Sharing…" : (shelf.selection.isEmpty && shelf.files.count > 1
                        ? "AirDrop All" : "AirDrop"))
                }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(accent, in: Capsule())
                    .contentShape(Capsule())
            }
            .help("Choose an AirDrop recipient for \(shelf.shareItems.count) item(s)")
        }
        .padding(.horizontal, 18)
        .disabled(shelf.busy)
    }

    private func action(_ icon: String, label: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Image(systemName: icon).font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(.white.opacity(0.12), in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel(label)
        .help(label)
    }
}

private struct FileTile: View {
    let file: URL
    let shelf: FileShelf
    let accent: Color
    @ViewState private var thumbnail: CGImage?

    var body: some View {
        let selected = shelf.selection.contains(file)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(spacing: 9) {
            ZStack {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 2).resizable().scaledToFit()
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: file.path)).resizable().scaledToFit()
                }
            }
            .frame(width: 70, height: 60)
            Text(file.lastPathComponent)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(selected ? accent : .white)
                .padding(.horizontal, 7)
        }
        .frame(width: 100, height: 109)
        .background(selected ? accent.opacity(0.13) : .white.opacity(0.075), in: shape)
        .overlay(shape.strokeBorder(selected ? accent : .white.opacity(0.09), lineWidth: 1))
        .overlay {
            FileDragSurface(file: file, shelf: shelf, thumbnail: thumbnail)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(file.lastPathComponent)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { shelf.select(file, extending: true) }
        .accessibilityAction(named: "Quick Look") { shelf.showPreview(file) }
        .overlay(alignment: .topTrailing) {
            Button { shelf.remove(file) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(.black.opacity(0.65), in: Circle())
                    .contentShape(Circle())
            }
            .padding(4)
            .accessibilityLabel("Remove \(file.lastPathComponent) from shelf")
            .help("Remove from shelf")
            .disabled(shelf.busy)
        }
        .task(id: file) {
            let image = await ShelfThumbnail.make(for: file)
            if !Task.isCancelled { thumbnail = image }
        }
    }
}
