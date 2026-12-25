import UIKit

class EmptyStateView: UIView {
    
    private let stackView = UIStackView()
    private let iconContainer = UIView()
    private let iconImageView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let actionButton = UIButton(type: .system)
    private var actionHandler: (() -> Void)?
    
    init(iconName: String = "checkmark.circle.fill", title: String = L("common.empty_default_title"), subtitle: String = L("common.empty_default_subtitle"), iconColor: UIColor = .systemBlue) {
        super.init(frame: .zero)
        setupUI()
        configure(iconName: iconName, title: title, subtitle: subtitle, iconColor: iconColor)
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }
    
    private func setupUI() {
        stackView.axis = .vertical
        stackView.alignment = .center
        stackView.spacing = 14
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)
        
        // Icon Container
        iconContainer.layer.cornerRadius = 40
        iconContainer.clipsToBounds = true
        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        stackView.addArrangedSubview(iconContainer)
        
        iconImageView.contentMode = .scaleAspectFit
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.addSubview(iconImageView)
        
        // Title Label
        titleLabel.font = UIFont.roundedFont(ofSize: 20, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        stackView.addArrangedSubview(titleLabel)
        
        // Subtitle Label
        subtitleLabel.font = UIFont.roundedFont(ofSize: 14, weight: .medium)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        stackView.addArrangedSubview(subtitleLabel)
        
        // Optional Action Button
        actionButton.titleLabel?.font = UIFont.roundedFont(ofSize: 15, weight: .bold)
        actionButton.setTitleColor(.white, for: .normal)
        actionButton.layer.cornerRadius = 20
        actionButton.contentEdgeInsets = UIEdgeInsets(top: 10, left: 22, bottom: 10, right: 22)
        actionButton.isHidden = true
        actionButton.addTarget(self, action: #selector(didTapAction), for: .touchUpInside)
        actionButton.translatesAutoresizingMaskIntoConstraints = false
        stackView.addArrangedSubview(actionButton)
        
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            stackView.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            stackView.centerXAnchor.constraint(equalTo: centerXAnchor),
            stackView.centerYAnchor.constraint(equalTo: centerYAnchor),
            stackView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 16),
            stackView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16),
            
            iconContainer.widthAnchor.constraint(equalToConstant: 80),
            iconContainer.heightAnchor.constraint(equalToConstant: 80),
            
            iconImageView.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
            iconImageView.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
            iconImageView.widthAnchor.constraint(equalToConstant: 42),
            iconImageView.heightAnchor.constraint(equalToConstant: 42),
            
            actionButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 40)
        ])
    }
    
    @objc private func didTapAction() {
        actionHandler?()
    }
    
    func configure(
        iconName: String,
        title: String,
        subtitle: String,
        iconColor: UIColor = .systemBlue,
        buttonTitle: String? = nil,
        buttonColor: UIColor? = nil,
        onAction: (() -> Void)? = nil
    ) {
        iconImageView.image = UIImage(systemName: iconName)
        iconImageView.tintColor = iconColor
        iconContainer.backgroundColor = iconColor.withAlphaComponent(0.12)
        titleLabel.text = title
        subtitleLabel.text = subtitle
        
        if let buttonTitle = buttonTitle, !buttonTitle.isEmpty {
            actionHandler = onAction
            actionButton.setTitle(buttonTitle, for: .normal)
            actionButton.backgroundColor = buttonColor ?? iconColor
            actionButton.isHidden = false
        } else {
            actionHandler = nil
            actionButton.isHidden = true
        }
    }
}
