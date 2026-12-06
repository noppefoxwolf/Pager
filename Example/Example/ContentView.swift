import SwiftUI

struct ContentView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> some UIViewController {
        let emptyPager = PageTabBarViewController(pages: [])
        emptyPager.title = "Empty Pages"

        let seededPager = PageTabBarViewController(pages: PageTabBarViewController.seededPages())
        seededPager.title = "Seeded Pages"

        let emptyNav = UINavigationController(rootViewController: emptyPager)
        let seededNav = UINavigationController(rootViewController: seededPager)
        let pushNav = UINavigationController(rootViewController: PushLauncherViewController())

        let vc = UITabBarController(
            tabs: [
                UITab(
                    title: "Empty",
                    image: UIImage(systemName: "square.dashed"),
                    identifier: "empty",
                    viewControllerProvider: { _ in emptyNav }
                ),
                UITab(
                    title: "Seeded",
                    image: UIImage(systemName: "square.stack.3d.up"),
                    identifier: "seeded",
                    viewControllerProvider: { _ in seededNav }
                ),
                UITab(
                    title: "Push",
                    image: UIImage(systemName: "arrow.right.square"),
                    identifier: "push",
                    viewControllerProvider: { _ in pushNav }
                ),
            ]
        )
        #if os(iOS)
        if #available(iOS 26.0, *) {
            vc.tabBarMinimizeBehavior = .onScrollDown
        }
        #endif
        return vc
    }

    func updateUIViewController(_ uiViewController: UIViewControllerType, context: Context) {}
}

private final class PushLauncherViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()

        title = "Push Example"
        view.backgroundColor = .systemBackground

        var seededConfig = UIButton.Configuration.filled()
        seededConfig.title = "Push Seeded Pages"
        let pushSeededButton = UIButton(
            configuration: seededConfig,
            primaryAction: UIAction { [weak self] _ in
                let pager = PageTabBarViewController(pages: PageTabBarViewController.seededPages())
                pager.title = "Seeded Pages"
                self?.navigationController?.pushViewController(pager, animated: true)
            }
        )

        var emptyConfig = UIButton.Configuration.tinted()
        emptyConfig.title = "Push Empty Pages"
        let pushEmptyButton = UIButton(
            configuration: emptyConfig,
            primaryAction: UIAction { [weak self] _ in
                let pager = PageTabBarViewController(pages: [])
                pager.title = "Empty Pages"
                self?.navigationController?.pushViewController(pager, animated: true)
            }
        )

        let stackView = UIStackView(arrangedSubviews: [pushSeededButton, pushEmptyButton])
        stackView.axis = .vertical
        stackView.spacing = 16
        stackView.alignment = .center
        stackView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(stackView)
        NSLayoutConstraint.activate([
            stackView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stackView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }
}
