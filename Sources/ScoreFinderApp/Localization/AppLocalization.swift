import Foundation
import ScoreFinderCore

nonisolated enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case ru
    case uk
    case en

    var id: String { rawValue }

    func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> ResolvedLanguage {
        switch self {
        case .ru: return .ru
        case .uk: return .uk
        case .en: return .en
        case .system:
            for code in preferredLanguages {
                let lower = code.lowercased()
                if lower.hasPrefix("ru") { return .ru }
                if lower.hasPrefix("uk") { return .uk }
                if lower.hasPrefix("en") { return .en }
            }
            return .en
        }
    }
}

nonisolated enum ResolvedLanguage: String, Sendable {
    case ru
    case uk
    case en

    var nativeDisplayName: String {
        switch self {
        case .ru: "Русский"
        case .uk: "Українська"
        case .en: "English"
        }
    }
}

nonisolated struct L10n: Sendable {
    let language: ResolvedLanguage

    private func pick(_ ru: String, _ uk: String, _ en: String) -> String {
        switch language {
        case .ru: ru
        case .uk: uk
        case .en: en
        }
    }

    // MARK: - General & Commands
    var ok: String { pick("ОК", "ОК", "OK") }
    var cancel: String { pick("Отмена", "Скасувати", "Cancel") }
    var searchMenuCommand: String { pick("Поиск композиции", "Пошук композиції", "Find Piece") }
    var quickSearchCommand: String { pick("Быстрый поиск", "Швидкий пошук", "Quick Find") }
    var updateIndexCommand: String { pick("Обновить индекс", "Оновити індекс", "Refresh Index") }
    var exportPagesCommand: String { pick("Экспорт страниц в PDF…", "Експорт сторінок у PDF…", "Export Pages to PDF…") }

    // MARK: - Theme & Language Names
    func themeTitle(_ theme: AppTheme) -> String {
        switch theme {
        case .system: pick("Системная", "Системна", "System")
        case .light: pick("Светлая", "Світла", "Light")
        case .dark: pick("Тёмная", "Темна", "Dark")
        }
    }

    func languageTitle(_ appLang: AppLanguage) -> String {
        switch appLang {
        case .system:
            let detected = AppLanguage.system.resolved().nativeDisplayName
            return pick("Системный (\(detected))", "Системна (\(detected))", "System (\(detected))")
        case .ru:
            return "Русский"
        case .uk:
            return "Українська"
        case .en:
            return "English"
        }
    }

    // MARK: - Sources & Formats
    var allFiles: String { pick("Все файлы", "Усі файли", "All Files") }
    var hiddenFolderTag: String { pick("Скрыта", "Схована", "Hidden") }

    func sourceKindTitle(_ kind: SourceKind) -> String {
        switch kind {
        case .iCloudDrive: "iCloud Drive"
        case .googleDrive: "Google Drive"
        case .custom: pick("Этот Mac", "Цей Mac", "This Mac")
        }
    }

    func allInSourceKind(_ kind: SourceKind) -> String {
        switch kind {
        case .iCloudDrive: pick("Весь iCloud Drive", "Весь iCloud Drive", "All iCloud Drive")
        case .googleDrive: pick("Весь Google Drive", "Весь Google Drive", "All Google Drive")
        case .custom: pick("Все папки на Mac", "Усі теки на Mac", "All Mac Folders")
        }
    }

    var formatAll: String { pick("Все", "Усі", "All") }
    var formatPDF: String { "PDF" }
    var formatImages: String { pick("Фото", "Фото", "Images") }

    // MARK: - Welcome Onboarding
    var welcomeSubtitle: String {
        pick(
            "Поиск названий композиций и точных страниц внутри PDF-сборников, сканов и фото.",
            "Пошук назв композицій і точних сторінок у PDF-збірках, сканах та фото.",
            "Find piece titles and exact page numbers inside PDFs, scans, and images."
        )
    }

    var chooseFoldersButton: String { pick("Выбрать папки…", "Вибрати теки…", "Choose Folders…") }
    var entireICloudButton: String { pick("Весь iCloud", "Весь iCloud", "Entire iCloud") }
    var entireGoogleDriveButton: String { pick("Весь диск", "Весь диск", "Entire Drive") }
    var thisMacSubtitle: String {
        pick(
            "Локальные папки на компьютере",
            "Локальні теки на компʼютері",
            "Local folders on this computer"
        )
    }

    func connectEntireCloudMenu(_ kind: SourceKind) -> String {
        switch kind {
        case .iCloudDrive: pick("Подключить весь iCloud Drive", "Підключити весь iCloud Drive", "Add Entire iCloud Drive")
        case .googleDrive: pick("Подключить весь Google Drive", "Підключити весь Google Drive", "Add Entire Google Drive")
        case .custom: chooseFoldersButton
        }
    }

    // MARK: - Toolbar & Sidebar Actions
    var addFolderTooltip: String { pick("Добавить папки", "Додати теки", "Add Folders") }
    var refreshIndexLabel: String { pick("Обновить", "Оновити", "Refresh") }
    var stopLabel: String { pick("Стоп", "Стоп", "Stop") }
    var themeMenuTooltip: String { pick("Тема оформления", "Тема оформлення", "Appearance") }
    var languageMenuTooltip: String { pick("Язык интерфейса", "Мова інтерфейсу", "Language") }

    var hideInSearch: String { pick("Скрыть из поиска", "Приховати з пошуку", "Hide from Search") }
    var showInSearch: String { pick("Показывать в поиске", "Показувати в пошуку", "Show in Search") }
    var revealInFinder: String { pick("Показать в Finder", "Показати у Finder", "Reveal in Finder") }
    var removeFolderFromIndex: String { pick("Удалить из индекса", "Видалити з індексу", "Remove from Index") }

    var downloadingFromCloud: String { pick("Загрузка из облака…", "Завантаження з хмари…", "Downloading from cloud…") }
    var indexingInProgress: String { pick("Индексация…", "Індексація…", "Indexing…") }
    var fileErrorsTitle: String { pick("Ошибки чтения файлов", "Помилки читання файлів", "File Read Errors") }

    func indexSummary(files: Int, pages: Int) -> String {
        pick("\(files) файлов • \(pages) стр.", "\(files) файлів • \(pages) стор.", "\(files) files • \(pages) pp.")
    }

    func ocrSummary(pages: Int) -> String {
        pick("OCR: \(pages) стр.", "OCR: \(pages) стор.", "OCR: \(pages) pp.")
    }

    // MARK: - Search & Results
    var searchPlaceholder: String {
        pick("Название композиции, ноты или фраза…", "Назва композиції, ноти або фраза…", "Song title, score, or phrase…")
    }
    var indexEmptyStatus: String { pick("Индекс пуст", "Індекс порожній", "Index is empty") }
    var resetFilter: String { pick("Сбросить фильтр", "Скинути фільтр", "Reset Filter") }

    func recentFilesCount(_ count: Int) -> String {
        pick("Недавние: \(count)", "Нещодавні: \(count)", "Recent: \(count)")
    }

    func matchesCount(_ count: Int) -> String {
        pick("Совпадений: \(count)", "Збігів: \(count)", "Matches: \(count)")
    }

    var runIndexingTitle: String { pick("Запустите индексацию", "Запустіть індексацію", "Index Your Folders") }
    var runIndexingDescription: String {
        pick(
            "Нажмите «Обновить», чтобы прочитать содержимое PDF-сборников, сканов и изображений.",
            "Натисніть «Оновити», щоб прочитати вміст PDF-збірок, сканів та зображень.",
            "Click Refresh to scan and index your PDFs, scans, and images."
        )
    }
    var noResultsTitle: String { pick("Ничего не найдено", "Нічого не знайдено", "No Matches Found") }
    var noResultsDescription: String {
        pick(
            "Попробуйте изменить запрос или сбросить фильтр формата.",
            "Спробуйте змінити запит або скинути фільтр формату.",
            "Try a different query or clear active filters."
        )
    }

    func shortPageBadge(_ page: Int) -> String {
        pick("Стр. \(page)", "Стор. \(page)", "p. \(page)")
    }

    var photoBadge: String { pick("Фото", "Фото", "Image") }

    func matchKindTitle(_ kind: MatchKind) -> String {
        switch kind {
        case .outline: pick("Оглавление", "Зміст", "Contents")
        case .header: pick("Заголовок", "Заголовок", "Title")
        case .fileName: pick("Имя файла", "Назва файлу", "File Name")
        case .body: pick("Текст", "Текст", "Body")
        case .fuzzy: pick("Похожее", "Схоже", "Fuzzy")
        }
    }

    // MARK: - Preview & File Actions
    var previewEmptyTitle: String { pick("Предпросмотр страницы", "Попередній перегляд", "Page Preview") }
    var previewEmptyDescription: String {
        pick(
            "Выберите найденную композицию слева, чтобы сразу открыть нужную страницу.",
            "Виберіть знайдену композицію зліва, щоб одразу відкрити потрібну сторінку.",
            "Select a result to jump straight to its page."
        )
    }

    func pageOfTotal(page: Int, total: Int) -> String {
        pick("\(page) / \(total)", "\(page) / \(total)", "\(page) / \(total)")
    }

    var openInPreview: String { pick("Открыть в Preview", "Відкрити у Preview", "Open in Preview") }
    var openWholeFileInPreview: String { pick("Открыть весь файл в Preview", "Відкрити весь файл у Preview", "Open Full File in Preview") }
    func openSinglePageInPreview(_ page: Int) -> String {
        pick("Открыть только стр. \(page) в Preview", "Відкрити лише стор. \(page) у Preview", "Open Only Page \(page) in Preview")
    }
    var exportPDFTooltip: String { pick("Экспорт страниц в PDF…", "Експорт сторінок у PDF…", "Export Pages to PDF…") }
    var revealInFinderTooltip: String { pick("Показать в Finder", "Показати у Finder", "Reveal in Finder") }
    var copyReferenceTooltip: String { pick("Копировать ссылку на страницу", "Копіювати посилання на сторінку", "Copy Page Reference") }
    var copiedFeedback: String { pick("Скопировано", "Скопійовано", "Copied") }
    var unreadableImageError: String { pick("Не удалось открыть изображение", "Не вдалося відкрити зображення", "Could Not Open Image") }

    func copyMenuTitle(fileName: String, page: Int) -> String {
        pick("Копировать («\(fileName) — стр. \(page)»)", "Копіювати («\(fileName) — стор. \(page)»)", "Copy (\"\(fileName) — p. \(page)\")")
    }

    func copiedReferenceString(fileName: String, page: Int, isPDF: Bool) -> String {
        guard isPDF else { return fileName }
        return pick("\(fileName) — стр. \(page)", "\(fileName) — стор. \(page)", "\(fileName) — p. \(page)")
    }

    // MARK: - Open/Save Panels
    var openPanelPrompt: String { pick("Добавить", "Додати", "Add") }
    var openPanelMessage: String {
        pick(
            "Выберите папку с нотами, PDF или изображениями",
            "Виберіть теку з нотами, PDF або зображеннями",
            "Select a folder with sheet music, PDFs, or images"
        )
    }

    func exportFileDefaultName(baseName: String, range: ClosedRange<Int>) -> String {
        let suffix: String
        if range.lowerBound == range.upperBound {
            suffix = pick("стр. \(range.lowerBound)", "стор. \(range.lowerBound)", "p. \(range.lowerBound)")
        } else {
            suffix = pick("стр. \(range.lowerBound)-\(range.upperBound)", "стор. \(range.lowerBound)-\(range.upperBound)", "pp. \(range.lowerBound)-\(range.upperBound)")
        }
        return "\(baseName) (\(suffix)).pdf"
    }

    // MARK: - Export Pages Sheet
    var exportSheetTitle: String { pick("Экспорт страниц в PDF", "Експорт сторінок у PDF", "Export Pages to PDF") }
    func exportSheetFileSummary(name: String, total: Int) -> String {
        pick("Файл: \(name) (страниц: \(total))", "Файл: \(name) (сторінок: \(total))", "File: \(name) (\(total) pages)")
    }
    func fromPageStepper(_ page: Int) -> String { pick("От страницы: \(page)", "Від сторінки: \(page)", "From page: \(page)") }
    func toPageStepper(_ page: Int) -> String { pick("До страницы: \(page)", "До сторінки: \(page)", "To page: \(page)") }
    func onlyPageButton(_ page: Int) -> String { pick("Только стр. \(page)", "Лише стор. \(page)", "Only p. \(page)") }
    func twoPagesButton(_ from: Int) -> String { pick("2 стр. (\(from)–\(from + 1))", "2 стор. (\(from)–\(from + 1))", "2 pp. (\(from)–\(from + 1))") }
    func threePagesButton(_ from: Int) -> String { pick("3 стр. (\(from)–\(from + 2))", "3 стор. (\(from)–\(from + 2))", "3 pp. (\(from)–\(from + 2))") }
    var savePDFButton: String { pick("Сохранить PDF…", "Зберегти PDF…", "Save PDF…") }

    // MARK: - Settings
    var settingsAppearanceSection: String { pick("Тема и язык", "Тема і мова", "Appearance & Language") }
    var settingsThemeLabel: String { pick("Тема оформления", "Тема оформлення", "Theme") }
    var settingsLanguageLabel: String { pick("Язык интерфейса", "Мова інтерфейсу", "Interface Language") }
    var settingsCloudSection: String { pick("Облачные файлы (iCloud Drive и Google Drive)", "Хмарні файли (iCloud Drive і Google Drive)", "Cloud Files (iCloud Drive & Google Drive)") }
    var settingsAutoDownload: String {
        pick(
            "Автоматически подкачивать файлы из облака при индексации",
            "Автоматично підкачувати файли з хмари під час індексації",
            "Automatically download cloud-only files while indexing"
        )
    }
    func settingsDownloadTimeout(_ seconds: Int) -> String {
        pick("Таймаут скачивания: \(seconds) сек.", "Таймаут завантаження: \(seconds) сек.", "Download timeout: \(seconds)s")
    }
    var settingsAutoWatch: String {
        pick(
            "Автоматически обновлять индекс при появлении новых файлов",
            "Автоматично оновлювати індекс при появі нових файлів",
            "Watch folders for new or updated files"
        )
    }
    var settingsOCRSection: String { pick("Распознавание (OCR) и лимиты", "Розпізнавання (OCR) та ліміти", "OCR & Limits") }
    func settingsMaxFileSize(_ mb: Int) -> String {
        pick("Максимальный размер файла: \(mb) МБ", "Максимальний розмір файлу: \(mb) МБ", "Max file size: \(mb) MB")
    }
    func settingsConcurrency(_ count: Int) -> String {
        pick("Параллельных файлов: \(count)", "Паралельних файлів: \(count)", "Concurrent files: \(count)")
    }
    var settingsOCRLanguagesLabel: String { pick("Языки OCR (через запятую)", "Мови OCR (через кому)", "OCR languages (comma-separated)") }
    var settingsOCRLanguagesHint: String { pick("Например: en-US, ru-RU, uk-UA, it-IT", "Наприклад: en-US, uk-UA, ru-RU, it-IT", "Example: en-US, ru-RU, uk-UA, it-IT") }
    var settingsIndexSection: String { pick("Индекс", "Індекс", "Index") }
    func settingsFilesIndexed(_ count: Int) -> String { pick("Файлов в индексе: \(count)", "Файлів в індексі: \(count)", "Indexed files: \(count)") }
    func settingsPagesIndexed(total: Int, ocr: Int) -> String {
        pick("Страниц: \(total) (OCR: \(ocr))", "Сторінок: \(total) (OCR: \(ocr))", "Pages: \(total) (OCR: \(ocr))")
    }
    var settingsRebuildButton: String { pick("Пересобрать индекс с нуля", "Перебудувати індекс з нуля", "Rebuild Index") }

    // MARK: - Menu Bar
    var menuBarPlaceholder: String { pick("Быстрый поиск композиции…", "Швидкий пошук композиції…", "Quick search…") }
    var menuBarEmptySources: String {
        pick(
            "Подключите папки в главном окне ScoreFinder.",
            "Підключіть теки в головному вікні ScoreFinder.",
            "Connect folders in the main ScoreFinder window."
        )
    }
    var menuBarOpenApp: String { pick("Открыть ScoreFinder", "Відкрити ScoreFinder", "Open ScoreFinder") }
    func menuBarFilesCount(_ count: Int) -> String { pick("\(count) файлов", "\(count) файлів", "\(count) files") }

    // MARK: - Help & Search Guide
    var helpMenuTitle: String { pick("Справка ScoreFinder", "Довідка ScoreFinder", "ScoreFinder Help") }
    var helpMenuTooltip: String { pick("Справка: как пользоваться и что искать", "Довідка: як користуватися та що шукати", "Help: How to use & what to search") }
    var helpSearchTipsButton: String { pick("Что и как можно искать?", "Що та як можна шукати?", "What and how to search?") }
    var helpSheetTitle: String { pick("Руководство по поиску и использованию", "Посібник із пошуку та використання", "Search Guide & How to Use") }
    var helpSheetSubtitle: String {
        pick(
            "ScoreFinder мгновенно находит точную страницу в многостраничных PDF-сборниках, сканах и фото нот.",
            "ScoreFinder миттєво знаходить точну сторінку в багатосторінкових PDF-збірках, сканах та фото нот.",
            "ScoreFinder instantly finds the exact page inside multi-page PDF songbooks, scans, and sheet music images."
        )
    }
    var helpCloseButton: String { pick("Понятно", "Зрозуміло", "Got It") }
    var helpTryExampleTip: String { pick("Нажмите на любой пример, чтобы вставить его в поиск:", "Натисніть на будь-який приклад, щоб вставити його в пошук:", "Click any example to try searching for it:") }
}
