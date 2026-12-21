import SwiftUI

struct BadgeAndCacheView: View {
    @Bindable var viewModel: AppViewModel
    @State private var pendingTrashInstaller: CachedInstallerItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                dockBadgeSection

                cachedOffersSection

                sipProtectedCachesSection

                installersSection
            }
            .padding(24)
        }
        .navigationTitle(LocalizedStringKey("nav.badge_cache"))
        .confirmationDialog(
            String(localized: "confirm.trash_installer.title"),
            isPresented: Binding(
                get: { pendingTrashInstaller != nil },
                set: { if !$0 { pendingTrashInstaller = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(String(localized: "action.move_trash"), role: .destructive) {
                if let item = pendingTrashInstaller {
                    pendingTrashInstaller = nil
                    Task { await viewModel.trashInstaller(item) }
                }
            }
            Button(String(localized: "action.cancel"), role: .cancel) {
                pendingTrashInstaller = nil
            }
        } message: {
            if let item = pendingTrashInstaller {
                Text(String(format: String(localized: "confirm.trash_installer.message"), item.name, item.formattedSize))
            }
        }
    }

    private var dockBadgeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LocalizedStringKey("badge.card.title"))
                .font(.headline)
                .padding(.horizontal, 4)

            LiquidGlassCard(cornerRadius: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center, spacing: 14) {
                        Image(systemName: viewModel.dockBadge.hasBadge ? "app.badge.fill" : "app.badge.checkmark")
                            .font(.system(size: 32))
                            .foregroundStyle(viewModel.dockBadge.hasBadge ? .red : .green)
                            .symbolRenderingMode(.hierarchical)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(
                                viewModel.dockBadge.hasBadge
                                    ? String(
                                        format: String(localized: "badge.status.active.format"),
                                        Int64(viewModel.dockBadge.badgeCount)
                                    )
                                    : String(localized: "badge.status.clean")
                            )
                            .font(.title3.weight(.semibold))

                            Text("com.apple.systempreferences · AttentionPrefBundleIDs = \(viewModel.dockBadge.rawDescription)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            Task { await viewModel.clearDockBadge() }
                        } label: {
                            Label(String(localized: "badge.clear_button"), systemImage: "sparkles")
                        }
                        .buttonStyle(.glassProminent)
                        .disabled(viewModel.isBusy)
                    }

                    Divider()

                    Text(LocalizedStringKey("badge.note"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var cachedOffersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(LocalizedStringKey("cache.section.offers"))
                    .font(.headline)
                Spacer()
                Button {
                    Task { await viewModel.clearCachedUpdatesAndBadge() }
                } label: {
                    Label(String(localized: "cache.clear_offers_button"), systemImage: "trash.slash")
                }
                .buttonStyle(.glass)
                .disabled(viewModel.isBusy || (viewModel.cachedRecommendedUpdates.isEmpty && !viewModel.dockBadge.hasBadge))
            }
            .padding(.horizontal, 4)

            LiquidGlassCard(cornerRadius: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    if viewModel.cachedRecommendedUpdates.isEmpty {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text(LocalizedStringKey("cache.offers.empty"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        ForEach(viewModel.cachedRecommendedUpdates) { update in
                            HStack(spacing: 10) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .foregroundStyle(.orange)
                                Text(update.displayName)
                                    .font(.body.weight(.medium))
                                if !update.displayVersion.isEmpty {
                                    StatusBadgePill(text: update.displayVersion, color: .orange)
                                }
                                Spacer()
                                Text(update.id)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.tertiary)
                            }
                            if update.id != viewModel.cachedRecommendedUpdates.last?.id {
                                Divider()
                            }
                        }
                    }

                    Divider()

                    Text(LocalizedStringKey("cache.offers.note"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var sipProtectedCachesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(LocalizedStringKey("cache.section.sip"))
                    .font(.headline)
                StatusBadgePill(text: "SIP", color: .purple)
                Spacer()
            }
            .padding(.horizontal, 4)

            LiquidGlassCard(cornerRadius: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    if viewModel.sipProtectedCaches.isEmpty {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text(LocalizedStringKey("cache.sip.empty"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        ForEach(viewModel.sipProtectedCaches) { entry in
                            HStack(spacing: 12) {
                                Image(systemName: "lock.doc.fill")
                                    .font(.title3)
                                    .foregroundStyle(.purple)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 8) {
                                        Text(entry.title)
                                            .font(.body.weight(.medium))
                                        Text(entry.formattedSize)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                    Text(entry.path)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }

                                Spacer()

                                if let modDate = entry.modifiedAt {
                                    Text(modDate.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }

                                Button(String(localized: "action.reveal_finder")) {
                                    viewModel.revealPathInFinder(entry.path)
                                }
                                .buttonStyle(.glass)
                            }

                            if entry.id != viewModel.sipProtectedCaches.last?.id {
                                Divider()
                            }
                        }
                    }

                    Divider()

                    Text(LocalizedStringKey("cache.sip.note"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var installersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(LocalizedStringKey("cache.section.installers"))
                    .font(.headline)
                Spacer()
                Button {
                    Task { await viewModel.rescanInstallers(showToast: true) }
                } label: {
                    Label(String(localized: "action.rescan"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(.glass)
                .disabled(viewModel.isScanningInstallers || viewModel.isBusy)
            }
            .padding(.horizontal, 4)

            LiquidGlassCard(cornerRadius: 18) {
                if viewModel.isScanningInstallers {
                    HStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.small)
                        Text(LocalizedStringKey("action.rescan"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
                } else if viewModel.cachedInstallers.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.circle")
                            .font(.title)
                            .foregroundStyle(.green)
                        Text(LocalizedStringKey("cache.empty.detail"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                } else {
                    VStack(spacing: 12) {
                        ForEach(viewModel.cachedInstallers) { item in
                            HStack(spacing: 12) {
                                Image(systemName: "shippingbox.fill")
                                    .font(.title2)
                                    .foregroundStyle(.blue)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 8) {
                                        Text(item.name)
                                            .font(.body.weight(.medium))
                                        if let version = item.version {
                                            StatusBadgePill(text: version, color: .blue)
                                        }
                                    }
                                    Text("\(item.url.path) · \(item.formattedSize)")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Button(String(localized: "action.reveal_finder")) {
                                    viewModel.revealInstaller(item)
                                }
                                .buttonStyle(.glass)

                                Button(String(localized: "action.move_trash"), role: .destructive) {
                                    pendingTrashInstaller = item
                                }
                                .buttonStyle(.glass)
                                .disabled(viewModel.isBusy || viewModel.isScanningInstallers)
                            }

                            if item.id != viewModel.cachedInstallers.last?.id {
                                Divider()
                            }
                        }
                    }
                }
            }
        }
    }
}
