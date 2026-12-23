import SwiftUI
import BrowseCore

struct OpenSiteOverlayView: View {
    @Bindable var model: BrowserAppModel
    @State private var query: String = ""
    @FocusState private var isInputFocused: Bool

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
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color(hex: item.badgeColorHex))
                                    .frame(width: 12, height: 12)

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

                TextField("Search or enter address", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(Color.black.opacity(0.9))
                    .focused($isInputFocused)
                    .onSubmit {
                        submit()
                    }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.055))
            )
            .padding(6)
        }
        .frame(width: 480)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.28), radius: 22, y: 10)
        )
        .onAppear {
            isInputFocused = true
        }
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
    @FocusState private var isInputFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.black.opacity(0.55))

            TextField("Enter address or search", text: $addressText)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .foregroundStyle(Color.black.opacity(0.9))
                .focused($isInputFocused)
                .onSubmit {
                    model.editActiveAddress(addressText)
                }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(0.05))
        )
        .padding(6)
        .frame(width: 480)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.28), radius: 22, y: 10)
        )
        .onAppear {
            addressText = model.activeSite?.urlString ?? ""
            isInputFocused = true
        }
    }
}
