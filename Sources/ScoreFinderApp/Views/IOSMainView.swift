#if os(iOS)
import PDFKit
import ScoreFinderCore
import SwiftUI
import UIKit

struct IOSMainView: View {
    @Bindable var model: AppModel
    @State private var selectedTab: IOSTab = .search
    @State private var readingResult: SearchResult?
    @State private var showFileImporter = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    enum IOSTab: String, CaseIterable, Identifiable {
        case search
        case sources
        case settings

        var id: String { rawValue }

        var title: String {
            switch self {
            case .search: "Поиск"
            case .sources: "Папки нот"
            case .settings: "Настройки"
            }
        }

        var systemImage: String {
            switch self {
            case .search: "magnifyingglass"
            case .sources: "folder"
            case .settings: "gearshape"
            }
        }
    }

    init(model: AppModel) {
        self.model = model
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            IOSSearchView(model: model, readingResult: $readingResult)
                .tabItem {
                    Label(IOSTab.search.title, systemImage: IOSTab.search.systemImage)
                }
                .tag(IOSTab.search)

            IOSSourcesView(model: model, showFileImporter: $showFileImporter)
                .tabItem {
                    Label(IOSTab.sources.title, systemImage: IOSTab.sources.systemImage)
                }
                .tag(IOSTab.sources)

            IOSSettingsView(model: model)
                .tabItem {
                    Label(IOSTab.settings.title, systemImage: IOSTab.settings.systemImage)
                }
                .tag(IOSTab.settings)
        }
        .sheet(item: $readingResult) { result in
            IOSDocumentReaderView(model: model, result: result)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: true
        ) { outcome in
            switch outcome {
            case .success(let urls):
                Task {
                    for url in urls {
                        await model.addSecurityScopedFolder(url: url)
                    }
                }
            case .failure(let error):
                model.alertMessage = error.localizedDescription
            }
        }
        .alert(
            "ScoreFinder",
            isPresented: Binding(
                get: { model.alertMessage != nil },
                set: { if !$0 { model.alertMessage = nil } }
            )
        ) {
            Button(model.l10n.ok, role: .cancel) {
                model.alertMessage = nil
            }
        } message: {
            Text(model.alertMessage ?? "")
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active && !model.sources.isEmpty && !model.progress.isRunning {
                model.startIndexing(forceReindex: false)
            }
        }
    }
}

// MARK: - Search Tab

struct IOSSearchView: View {
    @Bindable var model: AppModel
    @Binding var readingResult: SearchResult?
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchHeaderBar

                if model.progress.isRunning {
                    HStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.75)
                        Text(indexingSummaryText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(Color(uiColor: .secondarySystemBackground))
                }

                filterChipsBar

                if model.results.isEmpty {
                    emptySearchState
                } else {
                    resultsListView
                }
            }
            .navigationTitle("Поиск нот")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if model.progress.isRunning {
                        ProgressView()
                            .scaleEffect(0.85)
                    } else if !model.sources.isEmpty {
                        Button {
                            model.startIndexing(forceReindex: false)
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
            }
        }
    }

    private var indexingSummaryText: String {
        let percent = Int(model.progress.fractionCompleted * 100)
        let folderPrefix = model.progress.currentFolderName.map { "«\($0)»: " } ?? ""
        if model.progress.isDownloadingFromCloud {
            let file = model.progress.currentFileName ?? "файл"
            return "\(folderPrefix)загрузка «\(file)» из iCloud... (\(percent)%)"
        }
        if let page = model.progress.currentPage, let total = model.progress.totalPagesInCurrentFile {
            return "\(folderPrefix)\(model.progress.currentFileName ?? "") • стр. \(page)/\(total) (\(percent)%)"
        }
        return "\(folderPrefix)\(model.progress.currentFileName ?? "сканирование...") (\(percent)%)"
    }

    private var searchHeaderBar: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .padding(.top, 2)

            TextField("Произведение, автор, тональность...", text: $model.query, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...4)
                .focused($isSearchFocused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .onChange(of: model.query) { _, _ in
                    model.performSearch()
                }

            if !model.query.isEmpty {
                Button {
                    model.query = ""
                    model.performSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private var filterChipsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chipButton(title: "Все источники", isSelected: model.filter.sourceKind == nil) {
                    model.filter.sourceKind = nil
                    model.performSearch()
                }

                ForEach(SourceKind.allCases) { kind in
                    chipButton(title: kind.displayName, isSelected: model.filter.sourceKind == kind) {
                        model.filter.sourceKind = (model.filter.sourceKind == kind) ? nil : kind
                        model.performSearch()
                    }
                }

                chipButton(title: "Только PDF", isSelected: model.filter.documentType == .pdf) {
                    model.filter.documentType = (model.filter.documentType == .pdf) ? nil : .pdf
                    model.performSearch()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
    }

    private func chipButton(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    isSelected ? Color.accentColor : Color(uiColor: .secondarySystemBackground),
                    in: Capsule()
                )
                .foregroundStyle(isSelected ? Color.white : Color.primary)
        }
        .buttonStyle(TactileButtonStyle())
    }

    private var resultsListView: some View {
        List {
            Section {
                ForEach(model.results) { result in
                    Button {
                        model.selectResult(result)
                        readingResult = result
                    } label: {
                        IOSSearchResultCard(result: result)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Найдено: \(model.results.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.plain)
        .refreshable {
            if !model.progress.isRunning {
                model.startIndexing(forceReindex: false)
            }
        }
    }

    @ViewBuilder
    private var emptySearchState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "music.note.list")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor.opacity(0.8))

            if model.sources.isEmpty {
                Text("Нет добавленных папок")
                    .font(.headline)
                Text("Перейдите во вкладку «Папки нот» и выберите сборники из iCloud Drive или Файлов.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            } else if model.query.isEmpty {
                Text("Введите запрос для поиска")
                    .font(.headline)
                Text("Ищите по названию («Ritornello»), автору («Бетховен»), темпу («Adagio») или тональности («до минор», «cis moll»).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            } else {
                Text("Ничего не найдено")
                    .font(.headline)
                Text("Попробуйте изменить запрос или сбросить фильтры.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

// MARK: - Result Card

struct IOSSearchResultCard: View {
    let result: SearchResult

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                Text(result.displayTitle)
                    .font(.headline)
                    .foregroundStyle(Color.primary)

                Spacer()

                HStack(spacing: 4) {
                    Text(result.matchKind.badgeTitle)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .foregroundStyle(.secondary)

                    if result.documentType == .pdf {
                        Text("Стр. \(result.pageNumber)")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }

            Text(result.fileName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if !result.snippet.isEmpty {
                Text(highlightedSnippetAttributedString(result.snippet))
                    .font(.caption)
                    .lineLimit(2)
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Sources Tab

struct IOSSourcesView: View {
    @Bindable var model: AppModel
    @Binding var showFileImporter: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Добавить папку из Файлов / iCloud", systemImage: "folder.badge.plus")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)
                    }
                }

                if model.progress.isRunning {
                    Section("Индексация нот") {
                        VStack(alignment: .leading, spacing: 8) {
                            if let folder = model.progress.currentFolderName {
                                HStack(spacing: 5) {
                                    Image(systemName: "folder.fill")
                                        .font(.caption2)
                                        .foregroundStyle(Color.accentColor)
                                    Text("Папка: «\(folder)»")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Color.accentColor)
                                }
                            }

                            HStack {
                                Text(model.progress.currentFileName ?? "Сканирование...")
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                Spacer()
                                Text("\(Int(model.progress.fractionCompleted * 100))%")
                                    .font(.caption.bold())
                                    .foregroundStyle(Color.accentColor)
                            }

                            ProgressView(value: model.progress.fractionCompleted)
                                .tint(Color.accentColor)

                            HStack(spacing: 6) {
                                if model.progress.isDownloadingFromCloud {
                                    Image(systemName: "icloud.and.arrow.down")
                                        .foregroundStyle(Color.accentColor)
                                    Text("Загрузка этого файла из iCloud...")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else if let page = model.progress.currentPage, let total = model.progress.totalPagesInCurrentFile {
                                    Image(systemName: "doc.text.magnifyingglass")
                                        .foregroundStyle(Color.accentColor)
                                    Text("Стр. \(page) из \(total)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if model.progress.totalFiles > 0 {
                                    Text("Файл \(min(model.progress.totalFiles, model.progress.processedFiles + 1)) из \(model.progress.totalFiles)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                Button {
                                    model.cancelIndexing()
                                } label: {
                                    Text("Остановить")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.red)
                                }
                                .buttonStyle(.borderless)
                                .padding(.leading, 6)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Подключенные каталоги (\(model.sources.count))") {
                    if model.sources.isEmpty {
                        Text("Папки пока не подключены. Нажмите «Добавить папку» выше.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(model.sources) { source in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Image(systemName: source.kind.systemImage)
                                        .foregroundStyle(Color.accentColor)
                                    Text(source.displayName)
                                        .font(.headline)
                                    Spacer()
                                    if model.progress.isRunning && model.progress.currentSourceID == source.id {
                                        HStack(spacing: 4) {
                                            ProgressView()
                                                .scaleEffect(0.7)
                                            Text(model.progress.isDownloadingFromCloud ? "Загрузка..." : "Синхронизация...")
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(Color.accentColor)
                                        }
                                    } else if !source.isEnabled {
                                        Text("Отключена")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Text(source.path)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .padding(.vertical, 4)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    Task {
                                        await model.removeSource(source)
                                    }
                                } label: {
                                    Label("Удалить", systemImage: "trash")
                                }
                            }
                        }
                    }
                }

                Section("Интеграция с Google Drive") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Как подключить ноты из Google Drive:")
                            .font(.subheadline.bold())
                        Text("1. Установите Google Диск из App Store и войдите в аккаунт.\n2. Откройте приложение «Файлы», нажмите «Обзор» и включите Google Drive.\n3. Вернитесь в ScoreFinder, нажмите «Добавить папку» и выберите вашу папку с нотами в Google Drive.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Папки нот")
            .refreshable {
                if !model.progress.isRunning {
                    model.startIndexing(forceReindex: false)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !model.sources.isEmpty && !model.progress.isRunning {
                        Button("Синхронизировать") {
                            model.startIndexing(forceReindex: false)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }
            }
        }
    }
}

// MARK: - Settings & Help Tab

struct IOSSettingsView: View {
    @Bindable var model: AppModel
    @State private var showResetConfirm = false

    var body: some View {
        NavigationStack {
            List {
                Section("Статистика базы") {
                    LabeledContent("Сборников", value: "\(model.stats.fileCount)")
                    LabeledContent("Страниц", value: "\(model.stats.pageCount)")
                    LabeledContent("Распознано OCR", value: "\(model.stats.ocrPageCount)")
                    if model.stats.errorCount > 0 {
                        LabeledContent("Ошибок", value: "\(model.stats.errorCount)")
                    }
                }

                Section("Оформление") {
                    Picker("Тема", selection: $model.theme) {
                        ForEach(AppTheme.allCases) { theme in
                            Label(theme.rawValue.capitalized, systemImage: theme.systemImage)
                                .tag(theme)
                        }
                    }
                }

                Section("Параметры облачной загрузки") {
                    Toggle("Скачивать файлы из iCloud автоматически", isOn: $model.options.autoDownloadCloudFiles)
                }

                Section("Справка для музыканта") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Советы по поиску:")
                            .font(.subheadline.bold())
                        Text("• Ищите по названию: «Ritornello», «Лунная соната»\n• По автору: «Бах», «Chopin», «Григ»\n• По тональности: «cis moll», «до минор», «D dur»\n• По темпу: «Allegro», «Adagio», «Andante»")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    Button(role: .destructive) {
                        showResetConfirm = true
                    } label: {
                        Text("Очистить базу данных и переиндексировать")
                    }
                }
            }
            .navigationTitle("Настройки")
            .confirmationDialog(
                "Очистить базу данных?",
                isPresented: $showResetConfirm,
                titleVisibility: .visible
            ) {
                Button("Очистить и переиндексировать", role: .destructive) {
                    model.rebuildIndexFromScratch()
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Это удалит существующий индекс и выполнит повторное сканирование сборников.")
            }
        }
    }
}

// MARK: - Document Reader (Viewer)

struct ShareableURLItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct IOSDocumentReaderView: View {
    @Bindable var model: AppModel
    let result: SearchResult
    @Environment(\.dismiss) private var dismiss
    @State private var currentPage: Int
    @State private var totalPages: Int
    @State private var shareItem: ShareableURLItem?

    init(model: AppModel, result: SearchResult) {
        self.model = model
        self.result = result
        _currentPage = State(initialValue: max(1, result.pageNumber))
        _totalPages = State(initialValue: max(1, result.totalPages))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if result.documentType == .pdf {
                    PDFPreviewRepresentable(
                        filePath: result.filePath,
                        pageNumber: currentPage,
                        searchQuery: model.query
                    )
                } else {
                    ImagePreviewPane(
                        filePath: result.filePath,
                        zoomScale: 1.0,
                        unreadableMessage: "Изображение недоступно"
                    )
                }

                bottomToolbar
            }
            .navigationTitle(result.displayTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Закрыть") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        prepareAndShare()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
            .sheet(item: $shareItem) { item in
                IOSShareSheet(activityItems: [item.url])
            }
        }
    }

    private var bottomToolbar: some View {
        HStack {
            Button {
                if currentPage > 1 {
                    currentPage -= 1
                    model.goToPage(currentPage)
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline)
            }
            .disabled(currentPage <= 1)

            Spacer()

            Text("Стр. \(currentPage) из \(totalPages)")
                .font(.subheadline.weight(.semibold))

            Spacer()

            Button {
                if currentPage < totalPages {
                    currentPage += 1
                    model.goToPage(currentPage)
                }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.headline)
            }
            .disabled(currentPage >= totalPages)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(Color(uiColor: .systemBackground))
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private func prepareAndShare() {
        if result.documentType == .pdf {
            do {
                let exportedURL = try model.createExportedPDF(
                    from: result,
                    range: currentPage...currentPage
                )
                self.shareItem = ShareableURLItem(url: exportedURL)
            } catch {
                model.alertMessage = error.localizedDescription
            }
        } else {
            self.shareItem = ShareableURLItem(url: URL(fileURLWithPath: result.filePath))
        }
    }
}

// MARK: - Activity View Controller (Share Sheet)

struct IOSShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]
    let applicationActivities: [UIActivity]? = nil

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(
            activityItems: activityItems,
            applicationActivities: applicationActivities
        )
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
