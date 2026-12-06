import Pager
import UIKit

final class ChildViewController: UIViewController {
    let label: UILabel = UILabel()
    let button: UIButton = UIButton(configuration: .filled())
    let text: String
    private var tapCount = 0

    init(text: String) {
        self.text = text
        super.init(nibName: nil, bundle: nil)
        self.title = text
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        label.text = text
        button.configuration?.title = "Update Tab Title"
        button.addAction(
            UIAction { [weak self] _ in
                guard let self else { return }
                tapCount += 1
                let newTitle = "\(text) \(tapCount)"
                pageTab?.title = newTitle
                label.text = newTitle
            },
            for: .touchUpInside
        )

        let stackView = UIStackView(
            arrangedSubviews: [
                label,
                button,
            ]
        )
        stackView.axis = .vertical
        view.addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stackView.centerYAnchor.constraint(
                equalTo: view.centerYAnchor
            ),
            stackView.leadingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.leadingAnchor,
                constant: 20
            ),
            view.safeAreaLayoutGuide.trailingAnchor.constraint(
                equalTo: stackView.trailingAnchor,
                constant: 20
            ),
        ])
    }
}
