//
//  UninstallerView.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import SwiftUI

struct UninstallerView: View {
    let accentColor: Color
    
    @ObservedObject var service: AppUninstallerService
    @ObservedObject private var fdaManager = FullDiskAccessManager.shared
    @State private var selectedAppID: InstalledApp.ID?
    @State private var searchText: String = ""
    @State private var statusMessage: String?
    @State private var isUninstalling: Bool = false
    @State private var groupResidualsByFolder: Bool = true
    @State private var showSelfDestructAlert = false
    @State private var sortOrder: AppSortOrder = .dateNewest
    @State private var appDatesCache: [String: Date] = [:]
    
    enum AppSortOrder: String, CaseIterable, Identifiable {
        case dateNewest
        case dateOldest
        case name
        case size

        var id: String { rawValue }

        var title: String {
            switch self {
            case .dateNewest: return LanguageManager.tr("uninstaller.sort.date_newest")
            case .dateOldest: return LanguageManager.tr("uninstaller.sort.date_oldest")
            case .name: return LanguageManager.tr("uninstaller.sort.name")
            case .size: return LanguageManager.tr("uninstaller.sort.size")
            }
        }
    }
    
    private func isSelfApp(_ app: InstalledApp) -> Bool {
        let mainBundle = Bundle.main
        let sameBundleID = app.bundleIdentifier != nil && app.bundleIdentifier == mainBundle.bundleIdentifier
        let sameURL = app.appURL.standardizedFileURL.path == mainBundle.bundleURL.standardizedFileURL.path
        return sameBundleID || sameURL
    }
    
    private func triggerSelfDestruct(app: InstalledApp) {
        let selectedResidualPaths = app.residuals
            .filter(\.isSelected)
            .map(\.url.path)

        var targets = selectedResidualPaths
        let appPath = app.appURL.standardizedFileURL.path
        if !targets.contains(appPath) {
            targets.append(appPath)
        }

        let shellScript = """
        sleep 0.6
        TRASH_DIR="$HOME/.Trash"
        mkdir -p "$TRASH_DIR"
        for target in "$@"; do
            [ -e "$target" ] || continue
            base="$(basename "$target")"
            dest="$TRASH_DIR/$base"
            if [ -e "$dest" ]; then
                dest="$TRASH_DIR/${base}_$(date +%s)_$$"
            fi
            mv "$target" "$dest" 2>/dev/null || rm -rf "$target" 2>/dev/null || true
        done
        """

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", shellScript, "cleanmac-selfdestruct"] + targets
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            NSApp.terminate(nil)
        } catch {
            statusMessage = LanguageManager.tr("uninstaller.uninstall_error_format", error.localizedDescription)
        }
    }
    
    private func appDate(for app: InstalledApp) -> Date {
        if let cached = appDatesCache[app.id.uuidString] {
            return cached
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: app.appURL.path)
        return (attrs?[.modificationDate] as? Date)
            ?? (attrs?[.creationDate] as? Date)
            ?? .distantPast
    }
    
    private var filteredApps: [InstalledApp] {
        let base: [InstalledApp]
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            base = service.apps
        } else {
            base = service.apps.filter {
                $0.name.localizedCaseInsensitiveContains(searchText) ||
                ($0.bundleIdentifier?.localizedCaseInsensitiveContains(searchText) ?? false)
            }
        }

        return base.sorted { lhs, rhs in
            switch sortOrder {
            case .dateNewest:
                let lDate = appDate(for: lhs)
                let rDate = appDate(for: rhs)
                if lDate != rDate { return lDate > rDate }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending

            case .dateOldest:
                let lDate = appDate(for: lhs)
                let rDate = appDate(for: rhs)
                if lDate != rDate { return lDate < rDate }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending

            case .name:
                let cmp = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
                if cmp != .orderedSame { return cmp == .orderedAscending }
                return lhs.appSize > rhs.appSize

            case .size:
                if lhs.appSize != rhs.appSize { return lhs.appSize > rhs.appSize }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        }
    }

    private func resolvedAppDate(for app: InstalledApp) -> Date {
        if let cached = appDatesCache[app.id.uuidString] {
            return cached
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: app.appURL.path)
        return (attrs?[.modificationDate] as? Date)
            ?? (attrs?[.creationDate] as? Date)
            ?? .distantPast
    }

    private func refreshAppDatesCache() {
        var updated: [String: Date] = [:]
        for app in service.apps {
            let attrs = try? FileManager.default.attributesOfItem(atPath: app.appURL.path)
            updated[app.id.uuidString] = (attrs?[.modificationDate] as? Date)
                ?? (attrs?[.creationDate] as? Date)
                ?? .distantPast
        }
        appDatesCache = updated
    }
    
    private var selectedAppIndex: Int? {
        guard let id = selectedAppID else { return nil }
        return service.apps.firstIndex(where: { $0.id == id })
    }
    
    private struct ResidualFolderGroup {
        let folderName: String
        let indices: [Int]
    }

    private func groupedResidualIndices(for appIndex: Int) -> [ResidualFolderGroup] {
        let residuals = service.apps[appIndex].residuals
        var buckets: [String: [Int]] = [:]
        var order: [String] = []

        for i in residuals.indices {
            let item = residuals[i]
            let parentPath = item.url.deletingLastPathComponent().path
            let folderLabel: String
            if parentPath.contains("/var/folders/") {
                folderLabel = item.category.isEmpty ? "System Cache" : item.category
            } else {
                let name = item.url.deletingLastPathComponent().lastPathComponent
                folderLabel = name.isEmpty ? parentPath : name
            }

            if buckets[folderLabel] == nil {
                order.append(folderLabel)
            }
            buckets[folderLabel, default: []].append(i)
        }

        return order.map { key in
            ResidualFolderGroup(folderName: key, indices: buckets[key] ?? [])
        }
    }
    
    var body: some View {
        HStack(spacing: 16) {
            leftColumn
                .frame(width: 320)
            
            rightColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.top, 44)
        .padding([.leading, .trailing, .bottom], 20)
        .task {
            fdaManager.refreshStatus()
            if service.apps.isEmpty && !service.isLoadingApps {
                await service.loadApplications()
            }

            var updated: [String: Date] = [:]
            for app in service.apps {
                let attrs = try? FileManager.default.attributesOfItem(atPath: app.appURL.path)
                updated[app.id.uuidString] = (attrs?[.modificationDate] as? Date)
                    ?? (attrs?[.creationDate] as? Date)
                    ?? .distantPast
            }
            appDatesCache = updated
        }
        .onChange(of: selectedAppID) { newValue in
            guard let newValue else { return }
            Task {
                await triggerResidualScan(for: newValue)
            }
        }
        .onChange(of: fdaManager.hasFullDiskAccess) { hasAccess in
            guard hasAccess, let id = selectedAppID,
                  let idx = service.apps.firstIndex(where: { $0.id == id }) else { return }
            Task {
                await service.scanResiduals(for: idx)
            }
        }
        .maximizeWindowOnDoubleClick()
    }
    
    // MARK: - Левая колонка: поиск и список приложений
    private var leftColumn: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.white.opacity(0.5))
                TextField(LanguageManager.tr("uninstaller.search_placeholder"), text: $searchText)
                    .textFieldStyle(.plain)
                    .foregroundColor(.white)
                if !searchText.isEmpty {
                    Button(action: { searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.white.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                }
                
                Menu {
                    ForEach(AppSortOrder.allCases) { order in
                        Button {
                            sortOrder = order
                        } label: {
                            HStack {
                                Text(order.title)
                                if sortOrder == order {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 11, weight: .semibold))
                        Text(sortOrder.title)
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                    }
                    .foregroundColor(.white.opacity(0.75))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.08), in: Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .padding(10)
            .background(Color.white.opacity(0.07))
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
            
            if service.isLoadingApps {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(LanguageManager.tr("uninstaller.loading_apps"))
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filteredApps) { app in
                            Button {
                                selectedAppID = app.id
                            } label: {
                                AppRowView(
                                    app: app,
                                    isSelected: app.id == selectedAppID,
                                    accentColor: accentColor
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.04))
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
    
    // MARK: - Правая колонка: детали и остаточные файлы
    private var rightColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !fdaManager.hasFullDiskAccess {
                fullDiskAccessBanner
            }

            if let statusMessage {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundColor(.white)
                    Spacer()
                    Button(LanguageManager.tr("uninstaller.hide")) {
                        self.statusMessage = nil
                    }
                    .font(.caption)
                    .buttonStyle(.plain)
                    .foregroundColor(.white.opacity(0.6))
                }
                .padding(10)
                .background(Color.green.opacity(0.15))
                .cornerRadius(10)
            }
            
            if let idx = selectedAppIndex {
                let app = service.apps[idx]
                
                HStack(spacing: 16) {
                    Image(nsImage: app.icon)
                        .resizable()
                        .frame(width: 64, height: 64)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(app.name)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                        
                        Text(app.bundleIdentifier ?? LanguageManager.tr("uninstaller.no_bundle_id"))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.white.opacity(0.55))
                        
                        Text(LanguageManager.tr("uninstaller.app_version_and_size_format", app.version, app.appSize.formattedFileSize))
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.7))
                    }
                    
                    Spacer()
                }
                
                Divider().background(Color.white.opacity(0.12))
                
                HStack(spacing: 10) {
                    Text(LanguageManager.tr("uninstaller.leftovers_title"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))

                    if app.isScanningResiduals {
                        ProgressView()
                            .scaleEffect(0.7)
                    }

                    Spacer()

                    if !app.residuals.isEmpty {
                        let allSelected = app.residuals.allSatisfy(\.isSelected)

                        Button {
                            let targetState = !allSelected
                            for i in service.apps[idx].residuals.indices {
                                service.apps[idx].residuals[i].isSelected = targetState
                            }
                        } label: {
                            Text(LanguageManager.tr(allSelected ? "uninstaller.deselect_all" : "uninstaller.select_all"))
                                .font(.caption.weight(.medium))
                                .foregroundColor(.white.opacity(0.85))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                groupResidualsByFolder.toggle()
                            }
                        } label: {
                            Label(
                                LanguageManager.tr(groupResidualsByFolder ? "uninstaller.group_by_folder" : "uninstaller.group_as_list"),
                                systemImage: groupResidualsByFolder ? "folder.fill" : "list.bullet"
                            )
                            .font(.caption.weight(.medium))
                            .foregroundColor(groupResidualsByFolder ? accentColor : .white.opacity(0.75))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    let residualsTotal = app.residuals.filter(\.isSelected).reduce(0) { $0 + $1.size }
                    Text(LanguageManager.tr("uninstaller.leftovers_size_format", residualsTotal.formattedFileSize))
                        .font(.caption)
                        .foregroundColor(accentColor)
                        .fixedSize(horizontal: true, vertical: false)
                }
                
                if app.residuals.isEmpty && !app.isScanningResiduals {
                    VStack(spacing: 8) {
                        Image(systemName: "tray")
                            .font(.system(size: 28))
                            .foregroundColor(.white.opacity(0.35))
                        Text(LanguageManager.tr("uninstaller.no_leftovers_found"))
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.55))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if groupResidualsByFolder {
                    let grouped = groupedResidualIndices(for: idx)
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(grouped, id: \.folderName) { group in
                                VStack(alignment: .leading, spacing: 6) {
                                    let groupSelected = group.indices.allSatisfy { service.apps[idx].residuals[$0].isSelected }
                                    let groupSize = group.indices
                                        .filter { service.apps[idx].residuals[$0].isSelected }
                                        .reduce(0) { $0 + service.apps[idx].residuals[$1].size }

                                    HStack(spacing: 8) {
                                        Button {
                                            let nextState = !groupSelected
                                            for rIdx in group.indices {
                                                service.apps[idx].residuals[rIdx].isSelected = nextState
                                            }
                                        } label: {
                                            Image(systemName: groupSelected ? "checkmark.square.fill" : "square")
                                                .foregroundColor(groupSelected ? accentColor : .white.opacity(0.45))
                                        }
                                        .buttonStyle(.plain)

                                        Image(systemName: "folder")
                                            .font(.caption)
                                            .foregroundColor(.white.opacity(0.65))

                                        Text(LanguageManager.localizedCategory(group.folderName))
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.85))
                                            .lineLimit(1)

                                        Text(verbatim: "(\(group.indices.count))")
                                            .font(.caption2)
                                            .foregroundColor(.white.opacity(0.45))

                                        Spacer()

                                        Text(groupSize.formattedFileSize)
                                            .font(.caption2.monospacedDigit())
                                            .foregroundColor(.white.opacity(0.65))
                                    }
                                    .padding(.horizontal, 6)

                                    ForEach(group.indices, id: \.self) { rIdx in
                                        ResidualRowView(
                                            item: $service.apps[idx].residuals[rIdx],
                                            accentColor: accentColor
                                        )
                                    }
                                }
                                .padding(8)
                                .background(Color.white.opacity(0.025), in: RoundedRectangle(cornerRadius: 10))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color.white.opacity(0.06), lineWidth: 1)
                                )
                            }
                        }
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(app.residuals.indices, id: \.self) { rIdx in
                                ResidualRowView(
                                    item: $service.apps[idx].residuals[rIdx],
                                    accentColor: accentColor
                                )
                            }
                        }
                    }
                }
                
                Spacer(minLength: 0)
                
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LanguageManager.tr("uninstaller.total_to_trash"))
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.6))
                        Text(app.totalRemovalSize.formattedFileSize)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                    }
                    
                    Spacer()
                    
                    let selfApp = isSelfApp(app)

                    Button {
                        if selfApp {
                            showSelfDestructAlert = true
                        } else {
                            Task {
                                await performUninstall(app: app)
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if isUninstalling {
                                ProgressView()
                                    .scaleEffect(0.75)
                            } else {
                                Image(systemName: selfApp ? "flame.fill" : "trash.fill")
                            }
                            Text(
                                selfApp
                                    ? LanguageManager.tr("uninstaller.self_destruct")
                                    : LanguageManager.tr(isUninstalling ? "uninstaller.uninstalling" : "uninstaller.move_to_trash")
                            )
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(selfApp ? Color.red : accentColor))
                        .overlay(
                            Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isUninstalling)
                    .alert(
                        LanguageManager.tr("uninstaller.self_destruct_title"),
                        isPresented: $showSelfDestructAlert,
                        presenting: app
                    ) { targetApp in
                        Button(LanguageManager.tr("common.cancel"), role: .cancel) {}
                        Button(LanguageManager.tr("uninstaller.self_destruct_confirm"), role: .destructive) {
                            triggerSelfDestruct(app: targetApp)
                        }
                    } message: { targetApp in
                        Text(LanguageManager.tr("uninstaller.self_destruct_message_format", targetApp.name))
                    }
                }
                .padding(.top, 8)
                
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "app.dashed")
                        .font(.system(size: 40))
                        .foregroundColor(.white.opacity(0.35))
                    Text(LanguageManager.tr("uninstaller.select_app_prompt"))
                        .foregroundColor(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(20)
        .background(Color.white.opacity(0.04))
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    private var fullDiskAccessBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text(LanguageManager.tr("uninstaller.fda_banner_title"))
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white)
                Text(LanguageManager.tr("uninstaller.fda_banner_subtitle"))
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.68))
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            Button {
                fdaManager.openSystemSettings()
            } label: {
                Text(LanguageManager.tr("uninstaller.open_settings_button"))
                    .font(.caption.weight(.medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize()
        }
        .padding(10)
        .background(Color.orange.opacity(0.12))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
        )
    }
    
    private func triggerResidualScan(for appID: InstalledApp.ID) async {
        guard let idx = service.apps.firstIndex(where: { $0.id == appID }) else { return }
        if service.apps[idx].residuals.isEmpty {
            await service.scanResiduals(for: idx)
        }
    }
    
    private func performUninstall(app: InstalledApp) async {
        isUninstalling = true
        defer { isUninstalling = false }
        
        do {
            let freed = app.totalRemovalSize
            try await service.uninstall(app: app)
            statusMessage = LanguageManager.tr("uninstaller.moved_to_trash_format", app.name, freed.formattedFileSize)
            selectedAppID = service.apps.first?.id
        } catch {
            statusMessage = LanguageManager.tr("uninstaller.uninstall_error_format", error.localizedDescription)
        }
    }
}

// Строка приложения в левом списке
private struct AppRowView: View {
    let app: InstalledApp
    let isSelected: Bool
    let accentColor: Color
    
    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: app.icon)
                .resizable()
                .frame(width: 32, height: 32)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                Text(app.appSize.formattedFileSize)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.55))
            }
            
            Spacer()
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isSelected ? accentColor.opacity(0.22) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? accentColor.opacity(0.5) : Color.clear, lineWidth: 1)
        )
    }
}

// Строка остаточного файла с чекбоксом
private struct ResidualRowView: View {
    @Binding var item: ResidualItem
    let accentColor: Color
    
    var body: some View {
        HStack(spacing: 10) {
            Toggle(isOn: $item.isSelected)
            {
                EmptyView()
            }
                .toggleStyle(.checkbox)
                .tint(accentColor)
                .labelsHidden()
            
            VStack(alignment: .leading, spacing: 2) {
                Text(item.url.lastPathComponent)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(item.isSelected ? 0.95 : 0.45))
                    .lineLimit(1)

                Text(verbatim: item.url.path)
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.45))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            
            Spacer()

            if item.isDockTile {
                Text(LanguageManager.tr("uninstaller.dock_tile"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .fixedSize(horizontal: true, vertical: false)
            } else if item.isAccessRestricted {
                Text(LanguageManager.tr("uninstaller.access_restricted"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.orange.opacity(0.9))
                    .fixedSize(horizontal: true, vertical: false)
                    .help(LanguageManager.tr("uninstaller.access_restricted_help"))
            } else {
                Text(item.size.formattedFileSize)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .fixedSize(horizontal: true, vertical: false)
            }

            Button {
                revealInFinder(url: item.url)
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .buttonStyle(.plain)
            .help(LanguageManager.tr("common.show_in_finder"))
        }
        .padding(8)
        .background(Color.white.opacity(0.04))
        .cornerRadius(8)
        .contextMenu {
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.url.path, forType: .string)
            } label: {
                Label(LanguageManager.tr("common.copy_path"), systemImage: "doc.on.doc")
            }
        }
    }
    
    private func revealInFinder(url: URL) {
        let targetURL = url.standardizedFileURL
        NSWorkspace.shared.activateFileViewerSelecting([targetURL])
    }
}
