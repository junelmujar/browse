import SwiftUI
import BrowseCore

struct BrowserRootView: View {
    @Bindable var model: BrowserAppModel
    let onCloseWindow: () -> Void
    let onMinimizeWindow: () -> Void
    let onToggleFullscreen: () -> Void
    let onFillScreen: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(
                model: model,
                onCloseWindow: onCloseWindow,
                onMinimizeWindow: onMinimizeWindow,
                onToggleFullscreen: onToggleFullscreen,
                onFillScreen: onFillScreen
            )

            VStack(spacing: 0) {
                ZStack {
                    if model.isSettingsPresented {
                        SettingsView(model: model)
                    } else {
                        ViewportView(model: model)
                    }

                    // Dimmed backdrop for floating overlays
                    if model.isOpenSitePresented
                        || model.isEditAddressPresented
                        || model.workspaceEditorMode != nil
                        || model.workspacePendingDelete != nil {
                        Color.black.opacity(0.24)
                            .ignoresSafeArea()
                            .onTapGesture {
                                model.dismissOverlays()
                            }
                    }

                    // Bottom-centered floating address / open-site cards
                    if model.isOpenSitePresented {
                        VStack {
                            Spacer()
                            OpenSiteOverlayView(model: model)
                                .padding(.bottom, 12)
                        }
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    if model.isEditAddressPresented {
                        VStack {
                            Spacer()
                            EditAddressOverlayView(model: model)
                                .padding(.bottom, 12)
                        }
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    // Top-left anchored workspace create/edit/delete popovers
                    if let editorMode = model.workspaceEditorMode {
                        VStack {
                            HStack {
                                WorkspaceEditorPopover(model: model, mode: editorMode)
                                    .padding(.top, 14)
                                    .padding(.leading, 14)
                                Spacer()
                            }
                            Spacer()
                        }
                    }

                    if let pendingDelete = model.workspacePendingDelete {
                        VStack {
                            HStack {
                                DeleteWorkspaceConfirmationPopover(model: model, workspace: pendingDelete)
                                    .padding(.top, 14)
                                    .padding(.leading, 14)
                                Spacer()
                            }
                            Spacer()
                        }
                    }
                }

                if !model.isSettingsPresented {
                    StatusBarView(model: model)
                }
            }
        }
        .frame(minWidth: 780, minHeight: 520)
        .ignoresSafeArea(.container, edges: .top)
        .preferredColorScheme(model.activePalette.isLight ? .light : .dark)
        .onKeyPress(.escape) {
            if model.hasAnyOverlayOpen || model.draggingSiteID != nil || model.draggingWorkspaceID != nil {
                model.dismissOverlays()
                return .handled
            }
            return .ignored
        }
        .onKeyPress(keys: [.upArrow]) { press in
            if press.modifiers.contains(.option) {
                model.nudgeActiveSite(delta: -1)
                return .handled
            }
            return .ignored
        }
        .onKeyPress(keys: [.downArrow]) { press in
            if press.modifiers.contains(.option) {
                model.nudgeActiveSite(delta: 1)
                return .handled
            }
            return .ignored
        }
    }
}
