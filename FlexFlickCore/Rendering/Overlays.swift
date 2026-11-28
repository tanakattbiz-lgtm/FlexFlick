import UIKit

// MARK: - 絵文字

/// 絵文字の一覧（Unicode のプロパティから生成するため、OS の対応に追従する）
public enum EmojiCatalog {
    public struct Category {
        public var name: String
        public var symbol: String
        public var emojis: [String]
    }

    private static func scalars(_ ranges: [ClosedRange<UInt32>]) -> [String] {
        ranges.flatMap { range in
            range.compactMap { value -> String? in
                guard let scalar = Unicode.Scalar(value), scalar.properties.isEmojiPresentation else { return nil }
                return String(Character(scalar))
            }
        }
    }

    private static let symbolPresentation: [String] = {
        // 既定がテキスト表示の記号は異体字セレクタ（VS16）付きで絵文字にする
        (0x2600...0x27BF).compactMap { value -> String? in
            guard let scalar = Unicode.Scalar(UInt32(value)), scalar.properties.isEmoji else { return nil }
            return scalar.properties.isEmojiPresentation ? String(scalar) : String(scalar) + "\u{FE0F}"
        }
    }()

    public static let categories: [Category] = [
        Category(name: "スマイリー", symbol: "😀", emojis: scalars([0x1F600...0x1F64F, 0x1F910...0x1F92F, 0x1F970...0x1F97F, 0x1FAE0...0x1FAEF])),
        Category(name: "人・手", symbol: "👋", emojis: scalars([0x1F440...0x1F487, 0x1F90C...0x1F90F, 0x1F930...0x1F93E, 0x1F9B0...0x1F9DF, 0x1FAF0...0x1FAF8])),
        Category(name: "動物・自然", symbol: "🐶", emojis: scalars([0x1F400...0x1F43F, 0x1F330...0x1F344, 0x1F980...0x1F9AE, 0x1FAB0...0x1FABF])),
        Category(name: "食べ物", symbol: "🍔", emojis: scalars([0x1F345...0x1F37F, 0x1F950...0x1F96F, 0x1FAD0...0x1FADF])),
        Category(name: "活動", symbol: "⚽️", emojis: scalars([0x1F380...0x1F3FA, 0x1F93F...0x1F94F, 0x1FA70...0x1FA7F])),
        Category(name: "乗り物・場所", symbol: "🚗", emojis: scalars([0x1F680...0x1F6FF, 0x1F300...0x1F32F])),
        Category(name: "物", symbol: "💡", emojis: scalars([0x1F488...0x1F4FF, 0x1F500...0x1F5FF, 0x1FA80...0x1FAAF])),
        Category(name: "記号", symbol: "❤️", emojis: symbolPresentation + scalars([0x1F7E0...0x1F7EB])),
        Category(name: "旗", symbol: "🏳️", emojis: ["🇯🇵", "🇺🇸", "🇬🇧", "🇫🇷", "🇩🇪", "🇮🇹", "🇪🇸", "🇨🇳", "🇰🇷", "🇹🇼", "🇨🇦", "🇦🇺", "🇧🇷", "🇮🇳", "🏁", "🚩", "🏳️", "🏴", "🏳️‍🌈"]),
    ]
}

/// 最近使った絵文字（キーボード拡張自身の領域に保存するためフルアクセス不要）
enum RecentEmojiStore {
    private static let key = "recentEmojis"

    static var items: [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    static func add(_ emoji: String) {
        var list = items.filter { $0 != emoji }
        list.insert(emoji, at: 0)
        UserDefaults.standard.set(Array(list.prefix(32)), forKey: key)
    }
}

final class EmojiPanelView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    var onSelect: ((String) -> Void)?
    var onBack: (() -> Void)?
    var onDelete: (() -> Void)?

    private var sections: [EmojiCatalog.Category] = []
    private let collectionView: UICollectionView
    private let bottomBar = UIStackView()
    private var theme: KeyboardTheme?

    override init(frame: CGRect) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 0
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: frame)
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.register(EmojiCell.self, forCellWithReuseIdentifier: "cell")
        addSubview(collectionView)
        bottomBar.axis = .horizontal
        bottomBar.distribution = .fillEqually
        addSubview(bottomBar)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func reload(theme: KeyboardTheme) {
        self.theme = theme
        let recent = RecentEmojiStore.items
        sections = (recent.isEmpty ? [] : [EmojiCatalog.Category(name: "最近", symbol: "🕘", emojis: recent)]) + EmojiCatalog.categories
        rebuildBottomBar()
        collectionView.reloadData()
    }

    private func rebuildBottomBar() {
        bottomBar.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let theme else { return }
        let back = UIButton(type: .system)
        back.setTitle("あいう", for: .normal)
        back.titleLabel?.font = theme.font(size: 14)
        back.setTitleColor(theme.text, for: .normal)
        back.addAction(UIAction { [weak self] _ in self?.onBack?() }, for: .touchUpInside)
        bottomBar.addArrangedSubview(back)
        for (index, section) in sections.enumerated() {
            let button = UIButton(type: .system)
            button.setTitle(section.symbol, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 17)
            button.accessibilityLabel = section.name
            button.addAction(UIAction { [weak self] _ in self?.scroll(to: index) }, for: .touchUpInside)
            bottomBar.addArrangedSubview(button)
        }
        let delete = UIButton(type: .system)
        delete.setImage(UIImage(systemName: "delete.left"), for: .normal)
        delete.tintColor = theme.text
        delete.accessibilityLabel = "削除"
        delete.addAction(UIAction { [weak self] _ in self?.onDelete?() }, for: .touchUpInside)
        bottomBar.addArrangedSubview(delete)
    }

    private func scroll(to section: Int) {
        guard sections.indices.contains(section), !sections[section].emojis.isEmpty else { return }
        collectionView.scrollToItem(at: IndexPath(item: 0, section: section), at: .left, animated: false)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let barHeight: CGFloat = 36
        collectionView.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height - barHeight)
        bottomBar.frame = CGRect(x: 0, y: bounds.height - barHeight, width: bounds.width, height: barHeight)
        collectionView.collectionViewLayout.invalidateLayout()
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int { sections.count }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        sections[section].emojis.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
        (cell as? EmojiCell)?.label.text = sections[indexPath.section].emojis[indexPath.item]
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let rows: CGFloat = max(3, floor(collectionView.bounds.height / 44))
        let side = floor(collectionView.bounds.height / rows)
        return CGSize(width: side, height: side)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let emoji = sections[indexPath.section].emojis[indexPath.item]
        RecentEmojiStore.add(emoji)
        onSelect?(emoji)
    }

    private final class EmojiCell: UICollectionViewCell {
        let label = UILabel()

        override init(frame: CGRect) {
            super.init(frame: frame)
            label.textAlignment = .center
            label.font = .systemFont(ofSize: 28)
            contentView.addSubview(label)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            label.frame = contentView.bounds
        }
    }
}

// MARK: - クイックメニュー（プロファイル・端末状態・位置の手動切り替え）

public struct QuickMenuModel {
    public var profiles: [(id: UUID, name: String)]
    public var activeProfileID: UUID
    public var profileLocked: Bool
    public var states: [DeviceState]
    /// nil なら自動判定
    public var manualState: DeviceState?
    public var currentState: DeviceState
    public var alignment: KeyboardAlignment
}

public enum QuickMenuAction {
    case selectProfile(UUID)
    case toggleLock
    case selectState(DeviceState?)
    case setAlignment(KeyboardAlignment)
    case openSettingsHint
    case close
}

final class QuickMenuView: UIView {
    var onAction: ((QuickMenuAction) -> Void)?
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let closeButton = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 6
        scrollView.addSubview(stack)
        closeButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        closeButton.accessibilityLabel = "閉じる"
        closeButton.addAction(UIAction { [weak self] _ in self?.onAction?(.close) }, for: .touchUpInside)
        addSubview(closeButton)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ model: QuickMenuModel, theme: KeyboardTheme) {
        backgroundColor = theme.background.withAlphaComponent(1)
        closeButton.tintColor = theme.subText
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        func header(_ text: String) -> UILabel {
            let label = UILabel()
            label.text = text
            label.font = .systemFont(ofSize: 12, weight: .semibold)
            label.textColor = theme.subText
            return label
        }
        func chips(_ items: [(String, Bool, QuickMenuAction)]) -> UIView {
            let row = ChipFlowView()
            row.chips = items.map { title, selected, action in
                var configuration = UIButton.Configuration.filled()
                configuration.title = title
                configuration.baseBackgroundColor = selected ? theme.guideActive : theme.key
                configuration.baseForegroundColor = selected ? .white : theme.text
                configuration.cornerStyle = .medium
                configuration.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
                let font = UIFont.systemFont(ofSize: 14, weight: selected ? .semibold : .regular)
                configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                    var attributes = attributes
                    attributes.font = font
                    return attributes
                }
                let button = UIButton(configuration: configuration)
                button.addAction(UIAction { [weak self] _ in self?.onAction?(action) }, for: .touchUpInside)
                return button
            }
            return row
        }

        stack.addArrangedSubview(header("プロファイル"))
        stack.addArrangedSubview(chips(model.profiles.map { ($0.name, $0.id == model.activeProfileID, .selectProfile($0.id)) }
            + [(model.profileLocked ? "🔒 固定中" : "🔓 自動切替", model.profileLocked, .toggleLock)]))
        stack.addArrangedSubview(header("端末状態（現在: \(model.currentState.displayName)）"))
        stack.addArrangedSubview(chips([("自動判定", model.manualState == nil, .selectState(nil))]
            + model.states.map { ($0.displayName, $0 == model.manualState, .selectState($0)) }))
        stack.addArrangedSubview(header("キーボード位置"))
        stack.addArrangedSubview(chips([KeyboardAlignment.left, .center, .right].map { ($0.displayName, $0 == model.alignment, .setAlignment($0)) }))
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        closeButton.frame = CGRect(x: bounds.width - 40, y: 2, width: 36, height: 36)
        scrollView.frame = bounds
        let width = bounds.width - 52
        stack.frame = CGRect(x: 10, y: 8, width: width, height: 0)
        let size = stack.systemLayoutSizeFitting(CGSize(width: width, height: UIView.layoutFittingCompressedSize.height), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        stack.frame.size.height = size.height
        scrollView.contentSize = CGSize(width: bounds.width, height: size.height + 16)
    }
}

/// ボタンを折り返して並べる簡易フローレイアウト
final class ChipFlowView: UIView {
    var chips: [UIButton] = [] {
        didSet {
            oldValue.forEach { $0.removeFromSuperview() }
            chips.forEach(addSubview)
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    private func layout(width: CGFloat, apply: Bool) -> CGFloat {
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for chip in chips {
            let size = chip.intrinsicContentSize
            let w = min(width, size.width), h = max(30, size.height)
            if x > 0, x + w > width {
                x = 0
                y += rowHeight + 6
                rowHeight = 0
            }
            if apply { chip.frame = CGRect(x: x, y: y, width: w, height: h) }
            x += w + 6
            rowHeight = max(rowHeight, h)
        }
        return y + rowHeight
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        _ = layout(width: bounds.width, apply: true)
    }

    override func systemLayoutSizeFitting(_ targetSize: CGSize, withHorizontalFittingPriority horizontalFittingPriority: UILayoutPriority, verticalFittingPriority: UILayoutPriority) -> CGSize {
        CGSize(width: targetSize.width, height: layout(width: targetSize.width, apply: false))
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: layout(width: bounds.width > 0 ? bounds.width : 300, apply: false))
    }
}

// MARK: - 定型文

final class PhraseListView: UIView, UITableViewDataSource, UITableViewDelegate {
    var onSelect: ((Phrase) -> Void)?
    var onClose: (() -> Void)?
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let closeButton = UIButton(type: .system)
    private var phrases: [Phrase] = []
    private var theme: KeyboardTheme?

    override init(frame: CGRect) {
        super.init(frame: frame)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.backgroundColor = .clear
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        addSubview(tableView)
        closeButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        closeButton.accessibilityLabel = "閉じる"
        closeButton.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
        addSubview(closeButton)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(phrases: [Phrase], theme: KeyboardTheme) {
        self.phrases = phrases
        self.theme = theme
        backgroundColor = theme.background.withAlphaComponent(1)
        closeButton.tintColor = theme.subText
        tableView.reloadData()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        tableView.frame = CGRect(x: 0, y: 0, width: bounds.width - 40, height: bounds.height)
        closeButton.frame = CGRect(x: bounds.width - 40, y: 2, width: 36, height: 36)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(1, phrases.count)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        var content = cell.defaultContentConfiguration()
        if phrases.isEmpty {
            content.text = "定型文は設定アプリで登録できます"
            content.textProperties.color = theme?.subText ?? .secondaryLabel
        } else {
            content.text = phrases[indexPath.row].displayTitle
            content.secondaryText = phrases[indexPath.row].title.isEmpty ? nil : phrases[indexPath.row].text
            content.textProperties.color = theme?.text ?? .label
            content.secondaryTextProperties.color = theme?.subText ?? .secondaryLabel
            content.secondaryTextProperties.numberOfLines = 1
        }
        cell.contentConfiguration = content
        cell.backgroundColor = .clear
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard phrases.indices.contains(indexPath.row) else { return }
        onSelect?(phrases[indexPath.row])
    }
}
