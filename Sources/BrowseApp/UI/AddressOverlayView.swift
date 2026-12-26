import AppKit
import SwiftUI
import BrowseCore

struct OpenSiteOverlayView: View {
    @Bindable var model: BrowserAppModel
    @State private var query: String = ""

    private var suggestions: [SiteSuggestion] {
        URLResolver.suggestions(
            for: query,
            openSites: model.activeWorkspace.sites,
            history: model.state.history,
            limit: 5
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            if !suggestions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(suggestions) { item in
                        Button {
                            model.openSuggestion(item)
                        } label: {
                            HStack(spacing: 10) {
                                SiteFaviconView(urlString: item.urlString, size: 14) {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Color(hex: item.badgeColorHex))
                                        .frame(width: 12, height: 12)
                                }
                                .frame(width: 14, height: 14)

                                Text(item.title)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Color.black.opacity(0.88))
                                    .lineLimit(1)

                                Text(item.displayHost)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(Color.black.opacity(0.48))
                                    .lineLimit(1)

                                Spacer()

                                if item.isAlreadyOpen {
                                    Text("Already open")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(Color.black.opacity(0.45))
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, 4)
            }

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.black.opacity(0.55))

                LightAddressTextField(
                    placeholder: "Search or enter address",
                    text: $query,
                    selectAllOnAppear: false,
                    onSubmit: submit
                )
                .frame(height: 20)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.035))
            )
            .padding(6)
        }
        .frame(width: 480)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.28), radius: 22, y: 10)
        )
        .environment(\.colorScheme, .light)
    }

    private func submit() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if let top = suggestions.first {
                model.openSuggestion(top)
            }
            return
        }
        // If input matches a suggestion title/host closely and isn't a raw URL with scheme/dot, open top suggestion;
        // otherwise resolve the typed address or search query.
        if !trimmed.contains("."), !trimmed.contains("://"), let top = suggestions.first {
            model.openSuggestion(top)
        } else {
            model.openSiteFromInput(trimmed)
        }
    }
}

struct EditAddressOverlayView: View {
    @Bindable var model: BrowserAppModel
    @State private var addressText: String = ""

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.black.opacity(0.55))

            LightAddressTextField(
                placeholder: "Enter address or search",
                text: $addressText,
                selectAllOnAppear: true,
                onSubmit: {
                    model.editActiveAddress(addressText)
                }
            )
            .frame(height: 20)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(0.035))
        )
        .padding(6)
        .frame(width: 480)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.28), radius: 22, y: 10)
        )
        .environment(\.colorScheme, .light)
        .onAppear {
            addressText = model.activeSite?.urlString ?? ""
        }
    }
}

/// AppKit-backed single-line text field forced into Aqua light appearance with a high-contrast
/// light selection highlight so selected URLs remain crisp and legible even inside dark windows.
private struct LightAddressTextField: NSViewRepresentable {
    let placeholder: String
    @Binding var text: String
    let selectAllOnAppear: Bool
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onSubmit: onSubmit)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.delegate = context.coordinator
        field.appearance = NSAppearance(named: .aqua)
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 14)
        field.textColor = NSColor(white: 0.08, alpha: 1.0)
        field.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: NSColor(white: 0.45, alpha: 1.0),
                .font: NSFont.systemFont(ofSize: 14)
            ]
        )
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.stringValue = text

        DispatchQueue.main.async {
            guard let window = field.window else { return }
            window.makeFirstResponder(field)
            if selectAllOnAppear {
                field.selectText(nil)
            }
            Coordinator.styleFieldEditor(for: field)
        }

        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.onSubmit = onSubmit
        if nsView.stringValue != text {
            nsView.stringValue = text
            if selectAllOnAppear && !context.coordinator.didSelectInitialText {
                context.coordinator.didSelectInitialText = true
                DispatchQueue.main.async {
                    nsView.window?.makeFirstResponder(nsView)
                    nsView.selectText(nil)
                    Coordinator.styleFieldEditor(for: nsView)
                }
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        @Binding var text: String
        var onSubmit: () -> Void
        var didSelectInitialText = false

        private static let selectionBackground = NSColor(srgbRed: 0.72, green: 0.86, blue: 1.0, alpha: 1.0)
        private static let selectionForeground = NSColor(white: 0.06, alpha: 1.0)

        init(text: Binding<String>, onSubmit: @escaping () -> Void) {
            _text = text
            self.onSubmit = onSubmit
        }

        static func styleFieldEditor(for field: NSTextField) {
            guard let editor = field.currentEditor() as? NSTextView else { return }
            editor.appearance = NSAppearance(named: .aqua)
            editor.insertionPointColor = NSColor(white: 0.1, alpha: 1.0)
            editor.selectedTextAttributes = [
                .backgroundColor: selectionBackground,
                .foregroundColor: selectionForeground
            ]
        }

        func controlTextDidBeginEditing(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            Self.styleFieldEditor(for: field)
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            text = field.stringValue
            Self.styleFieldEditor(for: field)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                onSubmit()
                return true
            }
            return false
        }
    }
}
