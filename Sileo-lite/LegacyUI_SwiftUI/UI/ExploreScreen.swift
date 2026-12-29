import SwiftUI

enum ExploreSort: String, CaseIterable, Identifiable {
    case updated, name, popularity, size
    var id: String { rawValue }
    var title: String {
        switch self {
        case .updated: return "Recently updated"
        case .name: return "Name"
        case .popularity: return "Popularity"
        case .size: return "Size"
        }
    }
}

struct ExploreScreen: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: AppRouter
    @State private var search = ""
    @State private var selectedCategory = "All"
    @State private var selectedSource: UUID?
    @State private var sort: ExploreSort = .updated
    @State private var showFilters = false
    @State private var hideInstalled = false
    @State private var compatibleOnly = false
    @State private var trustedOnly = false
    @FocusState private var searchFocused: Bool

    private var sourceScopedCatalog: [PackageRecord] {
        let scoped = selectedSource.map { id in model.catalog.filter { $0.sourceID == id } } ?? model.catalog
        let grouped = Dictionary(grouping: scoped, by: \.packageID)
        return grouped.values.compactMap { records in
            records.max { DebVersion.compare($0.version, $1.version) < 0 }
        }
    }

    private var categories: [String] {
        ["All"] + Array(Set(sourceScopedCatalog.map { $0.section.isEmpty ? "Other" : $0.section })).sorted()
    }

    private var filtered: [PackageRecord] {
        let snapshot = DeviceSnapshot.current()
        var result = sourceScopedCatalog.filter { package in
            let category = package.section.isEmpty ? "Other" : package.section
            guard selectedCategory == "All" || category == selectedCategory else { return false }
            if !search.trimmed.isEmpty {
                let query = search.trimmed
                let haystack = [package.name, package.packageID, package.author, package.maintainer, package.summary, package.details, package.tags.joined(separator: " ")].joined(separator: " ")
                guard haystack.localizedCaseInsensitiveContains(query) else { return false }
            }
            if hideInstalled, model.installedPackage(for: package.packageID) != nil { return false }
            if compatibleOnly {
                let os = PackageRuntimeSupport.osCompatible(minimum: package.minIOS, maximum: package.maxIOS, snapshot: snapshot)
                let arch = PackageRuntimeSupport.architectureCompatible(packageArchitecture: package.architecture, manifest: nil, snapshot: snapshot)
                guard os.0 && arch.0 else { return false }
            }
            if trustedOnly {
                guard let source = model.sources.first(where: { $0.id == package.sourceID }) else { return false }
                guard PackageVerifier.sourceTrust(source).0.rank >= TrustLevel.trusted.rank else { return false }
            }
            return true
        }
        switch sort {
        case .updated:
            result.sort { ($0.publishedAt ?? $0.indexedAt) > ($1.publishedAt ?? $1.indexedAt) }
        case .name:
            result.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .popularity:
            result.sort { ($0.popularity ?? Int.min) > ($1.popularity ?? Int.min) }
        case .size:
            result.sort { $0.size > $1.size }
        }
        return result
    }

    private var activeFilterCount: Int {
        [hideInstalled, compatibleOnly, trustedOnly].filter { $0 }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 19) {
                    ScreenTitle(eyebrow: "DISCOVER", title: "Explore",
                                subtitle: "\(sourceScopedCatalog.count) packages across \(model.sources.count) source(s)")
                    searchBar
                    categoriesRow
                    sourceRow
                    sortRow
                    if sourceScopedCatalog.isEmpty {
                        if model.isRefreshingSources || !model.bootstrapped {
                            LoadingSkeletonList(count: 4)
                        } else {
                            EmptyStateView(icon: "safari", title: "Nothing to explore yet",
                                           message: "Connect a repository to search its real package index, inspect package security and install supported tweaks.",
                                           actionTitle: "Add a repository") { router.showAddSource = true }
                        }
                    } else if filtered.isEmpty {
                        EmptyStateView(icon: "line.3.horizontal.decrease.circle", title: "No packages match",
                                       message: "Try another search, category or source, or reset your filters.",
                                       actionTitle: "Reset filters") {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                search = ""; selectedCategory = "All"; selectedSource = nil
                                hideInstalled = false; compatibleOnly = false; trustedOnly = false
                            }
                        }
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 12, alignment: .top)], spacing: 12) {
                            ForEach(filtered) { package in
                                NavigationLink(value: package) {
                                    PackageGridCard(package: package, trust: trust(for: package),
                                                    installedVersion: model.installedPackage(for: package.packageID)?.version,
                                                    hasUpdate: model.installedPackage(for: package.packageID).flatMap { model.availableUpdate(for: $0) } != nil)
                                }
                                .buttonStyle(PressScaleStyle())
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 138)
            }
            .refreshable { await model.refreshAllSources() }
            .navigationDestination(for: PackageRecord.self) { package in PackageDetailScreen(package: package) }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showFilters) { filterSheet }
            .onChange(of: categories) { _, newValue in
                if !newValue.contains(selectedCategory) { selectedCategory = "All" }
            }
            .onAppear {
                if router.exploreSearchFocused {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { searchFocused = true }
                    router.exploreSearchFocused = false
                }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .semibold)).foregroundStyle(searchFocused ? Theme.accent : Theme.textTertiary)
            TextField("Search names, authors, tags…", text: $search)
                .font(Theme.font(14.5, .medium))
                .foregroundStyle(Theme.textPrimary)
                .focused($searchFocused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 15)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Theme.surfaceRaised.opacity(0.88)))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(searchFocused ? Theme.accent.opacity(0.55) : Theme.hairline, lineWidth: 1))
        .animation(.easeOut(duration: 0.2), value: searchFocused)
    }

    private var categoriesRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(categories, id: \.self) { category in
                    FilterChip(title: category, selected: selectedCategory == category) {
                        withAnimation(.easeOut(duration: 0.2)) { selectedCategory = category }
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }

    private var sourceRow: some View {
        Group {
            if model.sources.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        FilterChip(title: "All sources", selected: selectedSource == nil) { selectedSource = nil }
                        ForEach(model.sources.filter(\.enabled)) { source in
                            FilterChip(title: source.displayName, selected: selectedSource == source.id) {
                                selectedSource = selectedSource == source.id ? nil : source.id
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollClipDisabled()
            }
        }
    }

    private var sortRow: some View {
        HStack(spacing: 8) {
            Text("\(filtered.count) result\(filtered.count == 1 ? "" : "s")")
                .font(Theme.font(12, .medium)).foregroundStyle(Theme.textSecondary)
            Spacer()
            Menu {
                ForEach(ExploreSort.allCases) { option in
                    Button {
                        sort = option
                    } label: {
                        Label(option.title, systemImage: sort == option ? "checkmark" : "")
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.arrow.down").font(.system(size: 10, weight: .bold))
                    Text(sort.title).font(Theme.font(12, .semibold))
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 11).padding(.vertical, 8)
                .background(Capsule().fill(Color.white.opacity(0.06)))
                .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
            }
            Button { showFilters = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "line.3.horizontal.decrease").font(.system(size: 11, weight: .bold))
                    Text(activeFilterCount == 0 ? "Filters" : "Filters · \(activeFilterCount)").font(Theme.font(12, .semibold))
                }
                .foregroundStyle(activeFilterCount > 0 ? Theme.accent : Theme.textPrimary)
                .padding(.horizontal, 11).padding(.vertical, 8)
                .background(Capsule().fill(activeFilterCount > 0 ? Theme.accent.opacity(0.13) : Color.white.opacity(0.06)))
                .overlay(Capsule().strokeBorder(activeFilterCount > 0 ? Theme.accent.opacity(0.3) : Theme.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var filterSheet: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Refine").font(Theme.font(26, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
                            Text("Filters are applied locally to the fetched index.").font(Theme.font(12.5, .medium)).foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        CircleIconButton(systemName: "xmark", size: 38) { showFilters = false }
                    }
                    VStack(spacing: 0) {
                        FilterToggleRow(icon: "shippingbox", title: "Hide installed", detail: "Only show packages you have not installed", isOn: $hideInstalled)
                        DividerLine()
                        FilterToggleRow(icon: "iphone.gen3", title: "Compatible only", detail: "Matches iOS version and target architecture metadata", isOn: $compatibleOnly)
                        DividerLine()
                        FilterToggleRow(icon: "checkmark.seal", title: "Signed or pinned sources", detail: "Hide packages from unverified sources", isOn: $trustedOnly)
                    }
                    .glassCard(cornerRadius: 22)
                    Button("Show \(filtered.count) packages") { showFilters = false }
                        .buttonStyle(AccentButtonStyle())
                }
                .padding(20)
            }
        }
        .presentationDetents([.medium])
    }

    private func trust(for package: PackageRecord) -> TrustLevel {
        guard let source = model.sources.first(where: { $0.id == package.sourceID }) else { return .unknown }
        return PackageVerifier.sourceTrust(source).0
    }
}

struct FilterChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.font(12.5, .semibold))
                .lineLimit(1)
                .foregroundStyle(selected ? Color(hex: "#07101C") : Theme.textSecondary)
                .padding(.horizontal, 14).padding(.vertical, 8.5)
                .background(Capsule().fill(selected ? Theme.accent : Color.white.opacity(0.055)))
                .overlay(Capsule().strokeBorder(selected ? Color.clear : Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(PressScaleStyle(scale: 0.96))
    }
}

struct FilterToggleRow: View {
    let icon: String
    let title: String
    let detail: String
    @Binding var isOn: Bool
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.accent).frame(width: 25)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.font(14, .semibold)).foregroundStyle(Theme.textPrimary)
                Text(detail).font(Theme.font(11, .medium)).foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn).labelsHidden().tint(Theme.accent)
        }
        .padding(.vertical, 13)
    }
}
