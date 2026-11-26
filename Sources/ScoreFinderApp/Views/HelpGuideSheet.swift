import ScoreFinderCore
import SwiftUI

struct HelpGuideSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: HelpTab = .whatToSearch

    private var l10n: L10n { model.l10n }

    enum HelpTab: String, CaseIterable, Identifiable {
        case whatToSearch
        case howItWorks
        case shortcuts

        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()

            tabPicker
                .padding(.top, 14)
                .padding(.bottom, 10)

            contentScrollView
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            footerView
        }
        .frame(minWidth: 640, idealWidth: 680, minHeight: 520, idealHeight: 580)
        .background(.background)
    }

    private var headerView: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.blue.opacity(0.85), Color.indigo, Color.purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)

                Image(systemName: "music.note.list")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l10n.helpSheetTitle)
                    .font(.headline.weight(.semibold))

                Text(l10n.helpSheetSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .help(l10n.cancel)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    private var tabPicker: some View {
        Picker("", selection: $selectedTab) {
            Text(tabTitle(.whatToSearch)).tag(HelpTab.whatToSearch)
            Text(tabTitle(.howItWorks)).tag(HelpTab.howItWorks)
            Text(tabTitle(.shortcuts)).tag(HelpTab.shortcuts)
        }
        .pickerStyle(.segmented)
        .frame(width: 380)
    }

    @ViewBuilder
    private var contentScrollView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                switch selectedTab {
                case .whatToSearch:
                    whatToSearchTab
                case .howItWorks:
                    howItWorksTab
                case .shortcuts:
                    shortcutsTab
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
    }

    // MARK: - Tab 1: What to Search
    private var whatToSearchTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(l10n.helpTryExampleTip)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            // Category: Piece Titles
            helpSection(
                icon: "music.quarternote.3",
                color: .blue,
                title: titleForCategory(.pieces),
                desc: descForCategory(.pieces),
                examples: ["Лунная соната", "Autumn Leaves", "Ave Maria", "Für Elise", "Libertango", "Времена года"]
            )

            // Category: Authors & Composers
            helpSection(
                icon: "person.text.rectangle",
                color: .purple,
                title: titleForCategory(.composers),
                desc: descForCategory(.composers),
                examples: ["Chopin", "Бах", "Tchaikovsky", "Rachmaninoff", "Piazzolla", "The Beatles"]
            )

            // Category: Opus, Movements, Keys
            helpSection(
                icon: "number",
                color: .orange,
                title: titleForCategory(.opus),
                desc: descForCategory(.opus),
                examples: ["Op. 27 No. 2", "BWV 846", "KV 331", "Allegro", "d-moll", "Часть 1"]
            )

            // Category: Lyrics & Words
            helpSection(
                icon: "text.quote",
                color: .teal,
                title: titleForCategory(.lyrics),
                desc: descForCategory(.lyrics),
                examples: ["Yesterday", "Спят усталые игрушки", "O sole mio", "Hallelujah"]
            )

            // Category: Fuzzy & Typo Tolerance
            helpSection(
                icon: "sparkles",
                color: .pink,
                title: titleForCategory(.fuzzy),
                desc: descForCategory(.fuzzy),
                examples: ["Чаиковский", "Бетховин", "Шопенн"]
            )
        }
    }

    private func helpSection(
        icon: String,
        color: Color,
        title: String,
        desc: String,
        examples: [String]
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(color)
                    .font(.subheadline.weight(.semibold))

                Text(title)
                    .font(.subheadline.weight(.semibold))
            }

            Text(desc)
                .font(.caption)
                .foregroundStyle(.secondary)

            // Example interactive chips
            FlowLayout(spacing: 6) {
                ForEach(examples, id: \.self) { ex in
                    Button {
                        model.trySearchExample(ex)
                    } label: {
                        HStack(spacing: 4) {
                            Text(ex)
                                .font(.caption)
                            Image(systemName: "arrow.up.forward")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(TactileButtonStyle())
                    .help("Искать «\(ex)»")
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    // MARK: - Tab 2: How It Works
    private var howItWorksTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            stepCard(
                step: "1",
                icon: "folder.badge.plus",
                color: .blue,
                title: howItWorksStepTitle(1),
                desc: howItWorksStepDesc(1)
            )

            stepCard(
                step: "2",
                icon: "text.viewfinder",
                color: .indigo,
                title: howItWorksStepTitle(2),
                desc: howItWorksStepDesc(2)
            )

            stepCard(
                step: "3",
                icon: "doc.badge.arrow.up",
                color: .green,
                title: howItWorksStepTitle(3),
                desc: howItWorksStepDesc(3)
            )

            // Cloud & Format Highlights
            HStack(spacing: 12) {
                cloudPill(title: "iCloud Drive", icon: "icloud", subtitle: "С автоподгрузкой .icloud")
                cloudPill(title: "Google Drive", icon: "externaldrive.badge.icloud", subtitle: "Локальный клиент")
                cloudPill(title: "Этот Mac", icon: "laptopcomputer", subtitle: "Любые папки")
            }
            .padding(.top, 4)
        }
    }

    private func stepCard(step: String, icon: String, color: Color, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.15))
                    .frame(width: 36, height: 36)

                Text(step)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(color)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .foregroundStyle(color)
                        .font(.caption.weight(.semibold))

                    Text(title)
                        .font(.subheadline.weight(.semibold))
                }

                Text(desc)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    private func cloudPill(title: String, icon: String, subtitle: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(Color.accentColor)

            Text(title)
                .font(.caption.weight(.semibold))

            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    // MARK: - Tab 3: Shortcuts
    private var shortcutsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            shortcutRow(key: "⌘ F  или  ⌘ K", title: shortcutTitle(.search), desc: shortcutDesc(.search))
            shortcutRow(key: "⌘ R", title: shortcutTitle(.refresh), desc: shortcutDesc(.refresh))
            shortcutRow(key: "⌘ E", title: shortcutTitle(.export), desc: shortcutDesc(.export))
            shortcutRow(key: "⌘ ,", title: shortcutTitle(.settings), desc: shortcutDesc(.settings))
            shortcutRow(key: "⌘ ?", title: shortcutTitle(.help), desc: shortcutDesc(.help))
            shortcutRow(key: "Esc", title: shortcutTitle(.clear), desc: shortcutDesc(.clear))
        }
    }

    private func shortcutRow(key: String, title: String, desc: String) -> some View {
        HStack(spacing: 14) {
            Text(key)
                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .frame(width: 140, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(desc)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(12)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    // MARK: - Footer
    private var footerView: some View {
        HStack {
            Spacer()
            Button(l10n.helpCloseButton) {
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // MARK: - Localized Helpers
    private func tabTitle(_ tab: HelpTab) -> String {
        switch tab {
        case .whatToSearch:
            switch model.language.resolved() {
            case .ru: "Что можно искать"
            case .uk: "Що можна шукати"
            case .en: "What to Search"
            }
        case .howItWorks:
            switch model.language.resolved() {
            case .ru: "Как это работает"
            case .uk: "Як це працює"
            case .en: "How It Works"
            }
        case .shortcuts:
            switch model.language.resolved() {
            case .ru: "Горячие клавиши"
            case .uk: "Гарячі клавіші"
            case .en: "Shortcuts"
            }
        }
    }

    private enum CategoryKind {
        case pieces, composers, opus, lyrics, fuzzy
    }

    private func titleForCategory(_ cat: CategoryKind) -> String {
        let lang = model.language.resolved()
        switch cat {
        case .pieces:
            return lang == .ru ? "Названия пьес, песен и композиций" : (lang == .uk ? "Назви п'єс, пісень та композицій" : "Piece, Song & Score Titles")
        case .composers:
            return lang == .ru ? "Композиторы, авторы и аранжировщики" : (lang == .uk ? "Композитори, автори та аранжувальники" : "Composers, Authors & Arrangers")
        case .opus:
            return lang == .ru ? "Опусы, номера, каталоги и темпы" : (lang == .uk ? "Опуси, номери, каталоги та темпи" : "Opus, Catalog Numbers & Tempos")
        case .lyrics:
            return lang == .ru ? "Слова из песен и вокальных нот" : (lang == .uk ? "Слова з пісень та вокальних нот" : "Lyrics & Vocal Text")
        case .fuzzy:
            return lang == .ru ? "Поиск с опечатками и буквы «ё»/«е»" : (lang == .uk ? "Пошук з друкарськими помилками" : "Typo & Fuzzy Search Tolerance")
        }
    }

    private func descForCategory(_ cat: CategoryKind) -> String {
        let lang = model.language.resolved()
        switch cat {
        case .pieces:
            return lang == .ru
                ? "Поиск находит название в оглавлении PDF-сборника (Outline/TOC), в текстовом слое или на самом скане нот через Apple Vision OCR."
                : (lang == .uk
                    ? "Пошук знаходить назву у змісті PDF-збірки, у текстовому шарі або на скані через Apple Vision OCR."
                    : "Finds the title in the PDF table of contents (outline), text layer, or on scanned sheet music via Apple Vision OCR.")
        case .composers:
            return lang == .ru
                ? "Фамилия или имя композитора, автора слов или исполнителя в шапке партитуры или оглавлении."
                : (lang == .uk
                    ? "Прізвище чи ім'я композитора, автора слів або виконавця у шапці партитури чи змісті."
                    : "Composer, author, or arranger name located in score headers or book outline.")
        case .opus:
            return lang == .ru
                ? "Номера опусов («Op. 27»), каталоги («BWV 846», «KV 331»), обозначения темпа («Adagio», «Allegro») или части («Часть 1»)."
                : (lang == .uk
                    ? "Номери опусів («Op. 27»), каталоги («BWV 846»), темпи («Adagio») або частини."
                    : "Opus numbers, catalogs (BWV, KV), tempos (Adagio, Allegro), and movement titles.")
        case .lyrics:
            return lang == .ru
                ? "Фразы из куплетов или припевов вокальных сборников, хоровых партий и песенников со словами."
                : (lang == .uk
                    ? "Фрази з куплетів чи приспівів вокальних збірок та пісенників зі словами."
                    : "Phrases and lines from song lyrics and vocal sheet music.")
        case .fuzzy:
            return lang == .ru
                ? "Если вы случайно ошиблись в букве (например, «Бетховин» или «Чаиковский»), умный алгоритм всё равно найдёт правильный документ."
                : (lang == .uk
                    ? "Якщо ви випадково припустилися помилки в літері, розумний алгоритм однаково знайде потрібний документ."
                    : "Smart Damerau-Levenshtein distance handles minor typos and spelling differences automatically.")
        }
    }

    private func howItWorksStepTitle(_ step: Int) -> String {
        let lang = model.language.resolved()
        switch step {
        case 1: return lang == .ru ? "Подключите ваши папки с нотами" : (lang == .uk ? "Підключіть ваші теки з нотами" : "Connect Your Sheet Music Folders")
        case 2: return lang == .ru ? "Умная индексация и поиск страницы" : (lang == .uk ? "Розумна індексація та пошук сторінки" : "Smart Indexing & Exact Page Matching")
        default: return lang == .ru ? "Мгновенный переход и экспорт в PDF" : (lang == .uk ? "Миттєвий перехід та експорт у PDF" : "Instant Preview & Page Export")
        }
    }

    private func howItWorksStepDesc(_ step: Int) -> String {
        let lang = model.language.resolved()
        switch step {
        case 1:
            return lang == .ru
                ? "Нажмите кнопку «+» или выберите iCloud Drive, Google Drive или папки на Mac. Нескачанные облачные файлы .icloud подгружаются на лету."
                : (lang == .uk
                    ? "Натисніть кнопку «+» або виберіть iCloud Drive, Google Drive чи теки на Mac. Хмарні файли .icloud підкачуються автоматично."
                    : "Click '+' or choose iCloud Drive, Google Drive, or Mac folders. Cloud-only files are downloaded transparently.")
        case 2:
            return lang == .ru
                ? "Приложение сканирует оглавления PDF, извлекает заголовки, а для отсканированных страниц запускает распознавание Apple Vision OCR."
                : (lang == .uk
                    ? "Додаток сканує зміст PDF, витягує заголовки, а для відсканованих сторінок запускає розпізнавання Apple Vision OCR."
                    : "The app parses PDF outlines, extracts text, and runs Apple Vision OCR on scans without text layers.")
        default:
            return lang == .ru
                ? "Кликните по результату — откроется точная страница произведения. Нажмите ⌘E, чтобы экспортировать только эти страницы в отдельный PDF для печати или iPad."
                : (lang == .uk
                    ? "Клікніть на результат — відкриється точна сторінка твору. Натисніть ⌘E для експорту лише цих сторінок в окремий PDF."
                    : "Click a result to open the exact page. Press ⌘E to export just these pages into a standalone PDF for printing or your tablet.")
        }
    }

    private enum ShortcutKind {
        case search, refresh, export, settings, help, clear
    }

    private func shortcutTitle(_ kind: ShortcutKind) -> String {
        let lang = model.language.resolved()
        switch kind {
        case .search: return lang == .ru ? "Строка поиска" : (lang == .uk ? "Пошуковий рядок" : "Search Field")
        case .refresh: return lang == .ru ? "Обновить индекс" : (lang == .uk ? "Оновити індекс" : "Refresh Index")
        case .export: return lang == .ru ? "Экспорт страниц в PDF" : (lang == .uk ? "Експорт сторінок у PDF" : "Export Pages to PDF")
        case .settings: return lang == .ru ? "Настройки" : (lang == .uk ? "Параметри" : "Settings")
        case .help: return lang == .ru ? "Открыть это окно справки" : (lang == .uk ? "Відкрити цю довідку" : "Open Search Guide")
        case .clear: return lang == .ru ? "Сброс поиска / Закрыть" : (lang == .uk ? "Скинути пошук / Закрити" : "Clear Search / Dismiss")
        }
    }

    private func shortcutDesc(_ kind: ShortcutKind) -> String {
        let lang = model.language.resolved()
        switch kind {
        case .search: return lang == .ru ? "Мгновенно переводит фокус ввода в поиск" : (lang == .uk ? "Миттєво переводить фокус у пошук" : "Focuses the search input field immediately")
        case .refresh: return lang == .ru ? "Проверяет появление новых файлов в подключенных папках" : (lang == .uk ? "Перевіряє нові файли у підключених теках" : "Checks connected folders for new or modified files")
        case .export: return lang == .ru ? "Сохранить диапазон страниц выбранного произведения" : (lang == .uk ? "Зберегти діапазон сторінок твору" : "Export current piece pages to standalone PDF")
        case .settings: return lang == .ru ? "Выбор темы (светлая/тёмная), языка и параметров OCR" : (lang == .uk ? "Вибір теми, мови та параметрів OCR" : "Configure theme, language, OCR, and limits")
        case .help: return lang == .ru ? "Подробные подсказки, что и как искать" : (lang == .uk ? "Підказки, що та як шукати" : "View search tips and help anytime")
        case .clear: return lang == .ru ? "Очищает текущий запрос или закрывает вспомогательные окна" : (lang == .uk ? "Очищує запит або закриває вікно" : "Clears query or closes sheet")
        }
    }
}

// FlowLayout helper for wrapping chip badges
private struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        var height: CGFloat = 0
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > width && currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
        }
        height = currentY + lineHeight
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentX = bounds.minX
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: ProposedViewSize(size))
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
        }
    }
}
