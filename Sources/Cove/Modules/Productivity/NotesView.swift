import SwiftUI

struct NotesView: View {
    @Bindable var book: Notebook
    let accent: Color
    let done: () -> Void
    @ViewState private var copied = false

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Quick notes").font(.system(size: 16, weight: .semibold))
                Spacer()
                Button {
                    let board = NSPasteboard.general
                    board.clearContents()
                    copied = board.setString(book.text, forType: .string)
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(accent)
                }
                .disabled(book.text.isEmpty)
                .opacity(book.text.isEmpty ? 0.45 : 1)
            }

            TextEditor(text: $book.text)
                .font(.system(size: 14))
                .scrollContentBackground(.hidden)
                .padding(.vertical, 10).padding(.horizontal, 8)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .topLeading) {
                    if book.text.isEmpty {
                        Text("Jot something down…").font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.45))
                            .padding(.top, 10).padding(.leading, 13)
                            .allowsHitTesting(false)
                    }
                }
                .disabled(!book.editable)
                .accessibilityLabel("Quick notes")
                .onChange(of: book.text) { copied = false }
            HStack {
                if let error = book.problem {
                    Button(error) { if book.editable { book.save() } else { book.load() } }
                        .foregroundStyle(.orange).lineLimit(2)
                } else {
                    Label(book.unsaved ? "Saving…" : "Saved on this Mac", systemImage: "internaldrive")
                        .foregroundStyle(.white.opacity(0.65))
                }
                Spacer()
                PanelAction(title: "Done", icon: "checkmark", accent: accent) {
                    book.save()
                    done()
                }
            }
            .font(.system(size: 12))
        }
        .buttonStyle(.plain).tint(accent).foregroundStyle(.white)
        .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 15)
        .onAppear { book.load() }
        .onDisappear { book.save() }
    }
}
