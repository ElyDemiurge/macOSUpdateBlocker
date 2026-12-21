import SwiftUI

struct OverviewView: View {
    @Bindable var viewModel: AppViewModel

    @State private var showRecommendedConfirm = false
    @State private var showRestoreConfirm = false
    @State private var showDisableSecurityConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                heroStatusCard

                corePolicyCard

                quickActionGrid
            }
            .padding(20)
        }
        .navigationTitle(LocalizedStringKey("nav.overview"))
        .confirmationDialog(
            String(localized: "confirm.recommended.title"),
            isPresented: $showRecommendedConfirm,
            titleVisibility: .visible
        ) {
            Button(String(localized: "action.recommended_block")) {
                Task { await viewModel.applyRecommendedPreset() }
            }
            Button(String(localized: "action.cancel"), role: .cancel) {}
        } message: {
            Text(LocalizedStringKey("confirm.recommended.message"))
        }
        .confirmationDialog(
            String(localized: "confirm.restore.title"),
            isPresented: $showRestoreConfirm,
            titleVisibility: .visible
        ) {
            Button(String(localized: "action.restore_defaults"), role: .destructive) {
                Task { await viewModel.restoreSystemDefaults() }
            }
            Button(String(localized: "action.cancel"), role: .cancel) {}
        } message: {
            Text(LocalizedStringKey("confirm.restore.message"))
        }
        .confirmationDialog(
            String(localized: "confirm.disable_security.title"),
            isPresented: $showDisableSecurityConfirm,
            titleVisibility: .visible
        ) {
            Button(String(localized: "action.confirm"), role: .destructive) {
                viewModel.draftPolicy.configDataInstall = false
                viewModel.draftPolicy.criticalUpdateInstall = false
            }
            Button(String(localized: "action.cancel"), role: .cancel) {}
        } message: {
            Text(LocalizedStringKey("confirm.disable_security.message"))
        }
    }

    private var heroStatusCard: some View {
        let status = viewModel.overallProtectionStatus

        return LiquidGlassCard(tint: status.tintColor, cornerRadius: 22) {
            HStack(alignment: .center, spacing: 16) {
                Image(systemName: status.systemImage)
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(status.tintColor)
                    .symbolRenderingMode(.hierarchical)
                    .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 5) {
                    Text(LocalizedStringKey(status.titleKey))
                        .font(.title2.weight(.semibold))

                    Text(viewModel.statusSummaryLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        StatusBadgePill(
                            text: String(
                                localized: viewModel.livePolicy.isSecurityKeptEnabled
                                    ? "status.security.kept"
                                    : "status.security.disabled"
                            ),
                            color: viewModel.livePolicy.isSecurityKeptEnabled ? .green : .orange
                        )

                        if let synced = viewModel.lastSyncedAt {
                            Text(
                                String(
                                    format: String(localized: "status.last_sync.format"),
                                    synced.formatted(date: .omitted, time: .shortened)
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.top, 2)
                }

                Spacer(minLength: 12)

                VStack(alignment: .trailing, spacing: 8) {
                    Button {
                        showRecommendedConfirm = true
                    } label: {
                        Label(String(localized: "action.recommended_block"), systemImage: "shield.checkered")
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(viewModel.isBusy)

                    Button {
                        showRestoreConfirm = true
                    } label: {
                        Text(LocalizedStringKey("action.restore_defaults"))
                    }
                    .buttonStyle(.glass)
                    .disabled(viewModel.isBusy)
                }
            }
        }
    }

    private var corePolicyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LocalizedStringKey("section.core_policy"))
                .font(.headline)
                .padding(.horizontal, 4)

            LiquidGlassCard(cornerRadius: 18) {
                VStack(spacing: 14) {
                    toggleRow(
                        titleKey: "policy.block_auto_check.title",
                        subtitleKey: "policy.block_auto_check.desc",
                        isOn: $viewModel.draftPolicy.blockAutomaticCheck
                    )

                    Divider()

                    toggleRow(
                        titleKey: "policy.block_auto_download.title",
                        subtitleKey: "policy.block_auto_download.desc",
                        isOn: $viewModel.draftPolicy.blockAutomaticDownload
                    )

                    Divider()

                    toggleRow(
                        titleKey: "policy.block_auto_install.title",
                        subtitleKey: "policy.block_auto_install.desc",
                        isOn: $viewModel.draftPolicy.blockAutomaticMacOSInstall
                    )

                    Divider()

                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(LocalizedStringKey("policy.keep_security_combined.title"))
                                    .font(.body.weight(.medium))
                                StatusBadgePill(text: String(localized: "badge.recommended"), color: .green)
                            }
                            Text(LocalizedStringKey("policy.keep_security_combined.desc"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle(
                            "",
                            isOn: Binding(
                                get: { viewModel.draftPolicy.isSecurityKeptEnabled },
                                set: { newValue in
                                    if newValue {
                                        viewModel.draftPolicy.configDataInstall = true
                                        viewModel.draftPolicy.criticalUpdateInstall = true
                                    } else {
                                        showDisableSecurityConfirm = true
                                    }
                                }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .tint(.green)
                    }
                }
                .disabled(viewModel.isBusy)
            }

            Text(LocalizedStringKey("section.core_policy.footer"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }

    private var quickActionGrid: some View {
        HStack(spacing: 16) {
            LiquidGlassCard(cornerRadius: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(String(localized: "badge.card.title"), systemImage: "bell.badge.slash")
                            .font(.headline)
                        Spacer()
                    }

                    Text(
                        viewModel.dockBadge.hasBadge
                            ? String(format: String(localized: "badge.status.active.format"), Int64(viewModel.dockBadge.badgeCount))
                            : String(localized: "badge.status.clean")
                    )
                    .font(.subheadline)
                    .foregroundStyle(viewModel.dockBadge.hasBadge ? Color.orange : Color.secondary)

                    Spacer(minLength: 4)

                    Button {
                        Task { await viewModel.clearDockBadge() }
                    } label: {
                        Text(LocalizedStringKey("badge.clear_button"))
                    }
                    .buttonStyle(.glass)
                    .disabled(viewModel.isBusy)
                }
            }

            LiquidGlassCard(cornerRadius: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(String(localized: "cache.card.title"), systemImage: "internaldrive")
                            .font(.headline)
                        Spacer()
                        if viewModel.isScanningInstallers {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }

                    Text(
                        viewModel.cachedInstallers.isEmpty
                            ? String(localized: "cache.status.empty")
                            : String(
                                format: String(localized: "cache.status.found.format"),
                                Int64(viewModel.cachedInstallers.count),
                                viewModel.formattedTotalInstallersSize
                            )
                    )
                    .font(.subheadline)
                    .foregroundStyle(viewModel.cachedInstallers.isEmpty ? Color.secondary : Color.blue)

                    Spacer(minLength: 4)

                    HStack(spacing: 8) {
                        Button {
                            Task { await viewModel.rescanInstallers(showToast: true) }
                        } label: {
                            Text(LocalizedStringKey("action.rescan"))
                        }
                        .buttonStyle(.glass)
                        .disabled(viewModel.isScanningInstallers || viewModel.isBusy)

                        if !viewModel.cachedInstallers.isEmpty {
                            Button {
                                viewModel.selectedSection = .badgeCache
                            } label: {
                                Text(LocalizedStringKey("nav.badge_cache"))
                            }
                            .buttonStyle(.glass)
                        }
                    }
                }
            }
        }
    }

    private func toggleRow(titleKey: String, subtitleKey: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(LocalizedStringKey(titleKey))
                    .font(.body.weight(.medium))
                Text(LocalizedStringKey(subtitleKey))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}
