import SwiftUI
import BrowseCore

struct WorkspaceEditorPopover: View {
    @Bindable var model: BrowserAppModel
    let mode: WorkspaceEditorMode

    @State private var name: String = ""
    @State private var selectedIcon: WorkspaceIcon = .book
    @FocusState private var isNameFocused: Bool

    private let columns = Array(repeating: GridItem(.fixed(36), spacing: 6), count: 6)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(isEditing ? "Edit workspace" : "New workspace")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.black.opacity(0.9))

            VStack(alignment: .leading, spacing: 6) {
                Text("Name")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.black.opacity(0.55))

                TextField("Workspace name", text: $name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .foregroundStyle(Color.black.opacity(0.9))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.black.opacity(0.06))
                    )
                    .focused($isNameFocused)
                    .onSubmit { save() }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Icon")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.black.opacity(0.55))

                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(WorkspaceIcon.allCases, id: \.self) { icon in
                        let isSelected = selectedIcon == icon
                        Button {
                            selectedIcon = icon
                        } label: {
                            Image(systemName: icon.symbolName)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(isSelected ? Color.white : Color.black.opacity(0.75))
                                .frame(width: 36, height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isSelected ? Color(hex: "#0D1E22") : Color.black.opacity(0.055))
                                )
                        }
                        .buttonStyle(.plain)
                        .help(icon.rawValue.capitalized)
                    }
                }
            }

            HStack(spacing: 10) {
                if case .edit(let ws) = mode, model.state.workspaces.count > 1 {
                    Button {
                        model.workspaceEditorMode = nil
                        model.workspacePendingDelete = ws
                    } label: {
                        Text("Delete")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Color(hex: "#B52A1D"))
                    }
                    .buttonStyle(.plain)
                    .help("Delete this workspace")
                }

                Spacer()

                Button {
                    model.workspaceEditorMode = nil
                } label: {
                    Text("Cancel")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.black.opacity(0.72))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .help("Cancel changes")

                Button {
                    save()
                } label: {
                    Text(isEditing ? "Save" : "Create")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(hex: "#0D1E22"))
                        )
                }
                .buttonStyle(.plain)
                .help(isEditing ? "Save workspace changes" : "Create workspace")
            }
            .padding(.top, 2)
        }
        .padding(18)
        .frame(width: 284)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.24), radius: 20, y: 8)
        )
        .onAppear {
            switch mode {
            case .create:
                name = ""
                selectedIcon = .book
            case .edit(let ws):
                name = ws.name
                selectedIcon = ws.icon
            }
            isNameFocused = true
        }
    }

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    private func save() {
        switch mode {
        case .create:
            model.createWorkspace(name: name, icon: selectedIcon)
        case .edit(let ws):
            model.updateWorkspace(id: ws.id, name: name, icon: selectedIcon)
        }
    }
}

struct DeleteWorkspaceConfirmationPopover: View {
    @Bindable var model: BrowserAppModel
    let workspace: Workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Delete \(workspace.name)?")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.black.opacity(0.9))

            VStack(alignment: .leading, spacing: 2) {
                if workspace.sites.isEmpty {
                    Text("This workspace has no open sites.")
                } else {
                    Text("Its \(workspace.sites.count) open \(workspace.sites.count == 1 ? "site" : "sites") will close.")
                }
                Text("You can't undo this.")
            }
            .font(.system(size: 13))
            .foregroundStyle(Color.black.opacity(0.68))

            HStack(spacing: 10) {
                Spacer()

                Button {
                    model.workspacePendingDelete = nil
                } label: {
                    Text("Keep")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.black.opacity(0.85))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.black.opacity(0.07))
                        )
                }
                .buttonStyle(.plain)

                Button {
                    model.confirmDeleteWorkspace(workspace)
                } label: {
                    Text("Delete")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(hex: "#B52A1D"))
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)
        }
        .padding(18)
        .frame(width: 280)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.24), radius: 20, y: 8)
        )
    }
}
