import SwiftUI
import UIKit

/// 在隐藏系统导航栏的自定义玻璃顶栏页面中恢复边缘右滑返回手势。
///
/// SwiftUI 隐藏 navigation bar 后系统会关闭 `interactivePopGestureRecognizer`；
/// 这里将其 delegate 指向仅判断“导航栈多于一个页面且未处于转场中”的协调器，
/// 保留系统转场动画、滑动返回与手势失败回退，不自己实现手势逻辑。
struct InteractivePopGestureEnabler: UIViewControllerRepresentable {
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.view.backgroundColor = .clear
        controller.view.isUserInteractionEnabled = false
        controller.onAttach = { [weak coordinator = context.coordinator] target in
            coordinator?.attach(to: target)
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: Controller, context: Context) {
        context.coordinator.attach(to: uiViewController)
    }

    /// 在进入视图层级后挂接 delegate，避免 `makeUIViewController` 时 navigationController 尚为 nil。
    final class Controller: UIViewController {
        var onAttach: ((UIViewController) -> Void)?

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            onAttach?(self)
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            onAttach?(self)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private weak var navigationController: UINavigationController?

        func attach(to viewController: UIViewController) {
            DispatchQueue.main.async { [weak self, weak viewController] in
                guard let self, let navigationController = viewController?.navigationController else {
                    return
                }
                self.navigationController = navigationController
                navigationController.interactivePopGestureRecognizer?.delegate = self
                navigationController.interactivePopGestureRecognizer?.isEnabled = true
            }
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let navigationController else {
                return false
            }
            return navigationController.viewControllers.count > 1
                && navigationController.transitionCoordinator == nil
        }
    }
}

extension View {
    /// 为隐藏系统导航栏的压栈页挂接边缘右滑返回能力。
    func qsEnablesInteractivePopGesture() -> some View {
        background {
            InteractivePopGestureEnabler()
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
        }
    }
}
