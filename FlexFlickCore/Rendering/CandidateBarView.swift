import UIKit

/// 候補がないときに表示するツールバーの情報
public struct ToolbarInfo: Equatable {
    public var profileName: String
    public var stateName: String
    public var isManual: Bool

    public init(profileName: String, stateName: String, isManual: Bool) {
        self.profileName = profileName
        self.stateName = stateName
        self.isManual = isManual
    }
}

public enum ToolbarAction {
    case quickMenu
    case nextProfile
    case cycleAlignment
    case phrases
    case dismiss
}

/// 変換候補欄。候補がない場合はプロファイル切り替えなどのツールバーを表示する。
final class CandidateBarView: UIView {
    var onSelect: ((Int) -> Void)?
    var onExpand: (() -> Void)?
    var onToolbar: ((ToolbarAction) -> Void)?

    private let scrollView = UIScrollView()
    private let expandButton = UIButton(type: .system)
    private let toolbar = UIStackView()
    private let profileButton = UIButton(type: .system)
    private var candidateButtons: [UIButton] = []
    private var candidates: [ConversionCandidate] = []
    private var selectedIndex: Int?
    private var theme: KeyboardTheme?

    override init(frame: CGRect) {
        super.init(frame: frame)
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        addSubview(scrollView)

        expandButton.setImage(UIImage(systemName: "chevron.down"), for: .normal)
        expandButton.addTarget(self, action: #selector(expandTapped), for: .touchUpInside)
        expandButton.accessibilityLabel = "候補一覧"
        addSubview(expandButton)

        toolbar.axis = .horizontal
        toolbar.distribution = .equalSpacing
        toolbar.alignment = .center
        addSubview(toolbar)
        let items: [(String, ToolbarAction, String)] = [
            ("slider.horizontal.3", .quickMenu, "クイックメニュー"),
            ("arrow.left.and.right", .cycleAlignment, "位置を切り替え"),
            ("text.bubble", .phrases, "定型文"),
            ("keyboard.chevron.compact.down", .dismiss, "キーボードを閉じる"),
        ]
        profileButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        profileButton.addAction(UIAction { [weak self] _ in self?.onToolbar?(.nextProfile) }, for: .touchUpInside)
        profileButton.accessibilityHint = "タップで次のプロファイルに切り替え"
        for (index, item) in items.enumerated() {
            let button = UIButton(type: .system)
            button.setImage(UIImage(systemName: item.0), for: .normal)
            button.accessibilityLabel = item.2
            let action = item.1
            button.addAction(UIAction { [weak self] _ in self?.onToolbar?(action) }, for: .touchUpInside)
            button.widthAnchor.constraint(equalToConstant: 40).isActive = true
            toolbar.addArrangedSubview(button)
            if index == 0 { toolbar.addArrangedSubview(profileButton) }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(candidates: [ConversionCandidate], selectedIndex: Int?, toolbar info: ToolbarInfo, theme: KeyboardTheme) {
        let themeChanged = self.theme?.isDark != theme.isDark || self.theme?.design != theme.design
        self.theme = theme
        backgroundColor = theme.candidateBackground
        expandButton.tintColor = theme.text
        toolbar.arrangedSubviews.forEach { $0.tintColor = theme.text }
        let manualMark = info.isManual ? " 🔒" : ""
        profileButton.setTitle("\(info.profileName)・\(info.stateName)\(manualMark)", for: .normal)
        profileButton.setTitleColor(theme.text, for: .normal)

        let showToolbar = candidates.isEmpty
        toolbar.isHidden = !showToolbar
        scrollView.isHidden = showToolbar
        expandButton.isHidden = showToolbar

        if candidates != self.candidates || themeChanged {
            self.candidates = candidates
            rebuildButtons()
            scrollView.setContentOffset(.zero, animated: false)
        }
        if selectedIndex != self.selectedIndex || themeChanged {
            self.selectedIndex = selectedIndex
            applySelection()
        }
        setNeedsLayout()
    }

    private func rebuildButtons() {
        candidateButtons.forEach { $0.removeFromSuperview() }
        candidateButtons = []
        guard let theme else { return }
        let font = theme.font(size: theme.design.candidateFontSize)
        for (index, candidate) in candidates.enumerated() {
            let button = UIButton(type: .custom)
            button.setTitle(candidate.text, for: .normal)
            button.titleLabel?.font = font
            button.setTitleColor(theme.candidateText, for: .normal)
            button.layer.cornerRadius = 6
            button.tag = index
            button.addTarget(self, action: #selector(candidateTapped(_:)), for: .touchUpInside)
            scrollView.addSubview(button)
            candidateButtons.append(button)
        }
    }

    private func applySelection() {
        guard let theme else { return }
        for (index, button) in candidateButtons.enumerated() {
            button.backgroundColor = index == selectedIndex ? theme.candidateSelected : .clear
        }
        if let index = selectedIndex, candidateButtons.indices.contains(index) {
            scrollView.scrollRectToVisible(candidateButtons[index].frame.insetBy(dx: -20, dy: 0), animated: true)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let expandWidth: CGFloat = 40
        expandButton.frame = CGRect(x: bounds.width - expandWidth, y: 0, width: expandWidth, height: bounds.height)
        scrollView.frame = CGRect(x: 0, y: 0, width: bounds.width - expandWidth, height: bounds.height)
        toolbar.frame = bounds.insetBy(dx: 6, dy: 0)
        guard let theme else { return }
        var x: CGFloat = 4
        let spacing = CGFloat(theme.design.candidateSpacing)
        for button in candidateButtons {
            let width = max(36, button.intrinsicContentSize.width + spacing)
            button.frame = CGRect(x: x, y: 3, width: width, height: bounds.height - 6)
            x += width
        }
        scrollView.contentSize = CGSize(width: x + 4, height: bounds.height)
    }

    @objc private func candidateTapped(_ sender: UIButton) {
        onSelect?(sender.tag)
    }

    @objc private func expandTapped() {
        onExpand?()
    }
}

/// 変換候補一覧（キー領域を覆って全候補を折り返し表示する）
final class CandidateListView: UIView {
    var onSelect: ((Int) -> Void)?
    var onClose: (() -> Void)?

    private let scrollView = UIScrollView()
    private let closeButton = UIButton(type: .system)
    private var buttons: [UIButton] = []
    private var theme: KeyboardTheme?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(scrollView)
        closeButton.setImage(UIImage(systemName: "chevron.up"), for: .normal)
        closeButton.accessibilityLabel = "候補一覧を閉じる"
        closeButton.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
        addSubview(closeButton)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(candidates: [ConversionCandidate], selectedIndex: Int?, theme: KeyboardTheme) {
        self.theme = theme
        backgroundColor = theme.background.withAlphaComponent(1)
        closeButton.tintColor = theme.text
        buttons.forEach { $0.removeFromSuperview() }
        buttons = candidates.enumerated().map { index, candidate in
            let button = UIButton(type: .custom)
            button.setTitle(candidate.text, for: .normal)
            button.titleLabel?.font = theme.font(size: theme.design.candidateFontSize)
            button.setTitleColor(theme.text, for: .normal)
            button.backgroundColor = index == selectedIndex ? theme.candidateSelected : theme.key.withAlphaComponent(0.6)
            button.layer.cornerRadius = 6
            button.tag = index
            button.addAction(UIAction { [weak self] action in
                guard let sender = action.sender as? UIButton else { return }
                self?.onSelect?(sender.tag)
            }, for: .touchUpInside)
            scrollView.addSubview(button)
            return button
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let closeWidth: CGFloat = 40
        closeButton.frame = CGRect(x: bounds.width - closeWidth, y: 0, width: closeWidth, height: 40)
        scrollView.frame = CGRect(x: 0, y: 0, width: bounds.width - closeWidth, height: bounds.height)
        let rowHeight: CGFloat = 40
        var x: CGFloat = 6, y: CGFloat = 4
        let maxWidth = scrollView.bounds.width - 6
        for button in buttons {
            let width = min(maxWidth - 6, max(44, button.intrinsicContentSize.width + 20))
            if x + width > maxWidth {
                x = 6
                y += rowHeight + 4
            }
            button.frame = CGRect(x: x, y: y, width: width, height: rowHeight)
            x += width + 4
        }
        scrollView.contentSize = CGSize(width: scrollView.bounds.width, height: y + rowHeight + 8)
    }
}
