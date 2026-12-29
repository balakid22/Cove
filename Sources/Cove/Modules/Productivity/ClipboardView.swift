import SwiftUI

struct ClipboardView: View {
    let history: ClipboardHistory
    let accent: Color
    let done: () -> Void
    @ViewState private var search = ""
    @ViewState private var filter = ClipFilter.all

    var body: some View {
        if !history.started {
            ModuleIntro(icon: "doc.on.clipboard", title: "Clipboard history",
                        message: "Keep up to 40 new text and image copies in memory until you quit. Image text is recognized on this Mac. Pause before copying secrets.",
                        button: "Start for this session", accent: accent) { history.start() }
        } else {
            VStack(spacing: 9) {
                HStack(spacing: 8) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Search text and images", text: $search)
                            .textFieldStyle(.plain).font(.system(size: 13))
                        if !search.isEmpty {
                            Button { search = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }.help("Clear search")
                        }
                    }
                    .frame(height: 33).padding(.horizontal, 10)
                    .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
                    Button {
                        if history.recording { history.pause() } else { history.start() }
                    } label: {
                        Label(history.recording ? "Pause" : "Resume",
                              systemImage: history.recording ? "pause.fill" : "play.fill")
                            .foregroundStyle(accent).frame(minWidth: 72)
                    }
                }
                HStack(spacing: 5) {
                    ForEach(ClipFilter.allCases, id: \.self) { type in
                        Button { filter = type } label: {
                            Text(type.rawValue).padding(.horizontal, 10).frame(height: 24)
                                .foregroundStyle(filter == type ? accent : .white.opacity(0.7))
                                .background(filter == type ? accent.opacity(0.14) : .white.opacity(0.07),
                                            in: Capsule())
                        }
                    }
                    Spacer()
                    Text("\(history.clips.count)/\(ClipboardHistory.maximumItems)").foregroundStyle(.secondary)
                    Button("Clear All") { history.clear(); search = "" }
                        .disabled(history.clips.isEmpty)
                        .padding(.leading, 5)
                }
                if let text = history.feedback {
                    Text(text).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
                }
                results
            }
            .padding(.horizontal, 18).padding(.top, 7).padding(.bottom, 13)
            .font(.system(size: 12)).foregroundStyle(.white).buttonStyle(.plain).tint(accent)
        }
    }

    private var results: some View {
        let matches = history.clips.filter { $0.matches(search, filter: filter) }
        return Group {
            if matches.isEmpty {
                Spacer()
                Text(history.clips.isEmpty
                    ? (history.recording ? "Copy text or an image to see it here." : "History is paused.")
                    : "No matching items")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(matches) { clip in row(clip) }
                    }
                }
            }
        }
    }

    private func row(_ clip: Clip) -> some View {
        let copied = history.copiedID == clip.id
        return HStack(spacing: 4) {
            Button { history.copy(clip); done() } label: {
                HStack(spacing: 9) {
                    switch clip.content {
                    case .text(let value):
                        Image(systemName: "text.alignleft").foregroundStyle(accent)
                            .frame(width: 42, height: 30)
                        Text(String(value.prefix(256))).lineLimit(2).multilineTextAlignment(.leading)
                    case .image:
                        if let image = clip.preview {
                            Image(decorative: image, scale: 2).resizable().scaledToFit()
                                .frame(width: 42, height: 32)
                        } else {
                            Image(systemName: "photo").frame(width: 42, height: 32)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Image  \(clip.dimensions)")
                            if !clip.recognizedText.isEmpty {
                                Text(String(clip.recognizedText.prefix(120))).font(.caption).lineLimit(1).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    if copied {
                        Text("Copied").foregroundStyle(accent)
                    } else {
                        Text(clip.copiedAt, style: .time).foregroundStyle(.secondary)
                            .font(.system(size: 10)).fixedSize()
                    }
                }
                .frame(height: 46).contentShape(Rectangle())
            }.help("Copy to clipboard")
            Button { history.remove(clip) } label: {
                Image(systemName: "xmark").font(.system(size: 10)).frame(width: 23, height: 25)
                    .foregroundStyle(.secondary)
            }.help("Remove from history")
        }
        .padding(.horizontal, 6)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }
}
