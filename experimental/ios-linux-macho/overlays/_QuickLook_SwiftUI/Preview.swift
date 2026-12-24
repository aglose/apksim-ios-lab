// quickLookPreview: images and text in a sheet of ours, as there is no Quick Look here to show other files.
import Foundation
import SwiftUI
import UIKit

@_silgen_name("apx_gap") private func apxGap(_ what: UnsafePointer<CChar>)

extension View {
    nonisolated public func quickLookPreview(_ item: Binding<URL?>) -> some View { background(Presenter(item: item, items: item.wrappedValue.map { [$0] } ?? [])) }
    nonisolated public func quickLookPreview<Items: RandomAccessCollection>(_ selection: Binding<Items.Element?>, in items: Items) -> some View where Items.Element == URL {
        background(Presenter(item: selection, items: Array(items)))
    }
}

private struct Presenter: UIViewControllerRepresentable {
    @Binding var item: URL?
    let items: [URL]
    @MainActor final class Coordinator { weak var shown: Preview? }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIViewController(context: Context) -> UIViewController { let c = UIViewController(); c.view.isUserInteractionEnabled = false; c.view.backgroundColor = .clear; return c }
    func updateUIViewController(_ c: UIViewController, context: Context) {
        let coordinator = context.coordinator, binding = $item
        guard let url = item else { coordinator.shown?.close(); coordinator.shown = nil; return }
        if let p = coordinator.shown { p.choose { binding.wrappedValue = $0 }; p.show(url, of: items); return }
        let preview = Preview()
        preview.choose { binding.wrappedValue = $0 }
        preview.show(url, of: items)
        coordinator.shown = preview
        DispatchQueue.main.async {          // the view is in its window by then
            var top = c.view.window?.rootViewController
            while let next = top?.presentedViewController { top = next }
            top?.present(UINavigationController(rootViewController: preview), animated: true)
        }
    }
    static func dismantleUIViewController(_ c: UIViewController, coordinator: Coordinator) { coordinator.shown?.close() }
}

@MainActor private final class Preview: UIViewController {
    private var url: URL?, items: [URL] = [], chosen: (URL?) -> Void = { _ in }, content: UIView?

    func choose(_ f: @escaping (URL?) -> Void) { chosen = f }
    func close() { chosen = { _ in }; (navigationController ?? self).dismiss(animated: true) }
    func show(_ u: URL, of all: [URL]) {
        items = all
        if u != url { url = u; if isViewLoaded { load() } }
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(done))
        load()
    }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); if navigationController?.isBeingDismissed ?? true { chosen(nil) } }
    @objc private func done() { close(); chosen(nil) }
    @objc private func forward() { step(1) }
    @objc private func back() { step(-1) }
    private func step(_ by: Int) { if let url, let i = items.firstIndex(of: url), items.indices.contains(i + by) { chosen(items[i + by]) } }

    private func load() {
        guard let url else { return }
        content?.removeFromSuperview()
        title = url.lastPathComponent
        let at = items.firstIndex(of: url) ?? 0
        let later = UIBarButtonItem(title: ">", style: .plain, target: self, action: #selector(forward)), earlier = UIBarButtonItem(title: "<", style: .plain, target: self, action: #selector(back))
        later.isEnabled = at + 1 < items.count; earlier.isEnabled = at > 0
        navigationItem.rightBarButtonItems = items.count > 1 ? [later, earlier] : nil
        let made: UIView
        if let image = UIImage(contentsOfFile: url.path) {
            let v = UIImageView(image: image); v.contentMode = .scaleAspectFit; made = v
        } else if let text = try? String(contentsOf: url, encoding: .utf8) {
            let v = UITextView(); v.text = text; v.isEditable = false; v.font = .systemFont(ofSize: 15); made = v
        } else {
            apxGap("QuickLook: a preview of a file that is neither an image nor text")
            let v = UILabel(); v.text = url.lastPathComponent + "\nNo preview is available."; v.numberOfLines = 0; v.textAlignment = .center; made = v
        }
        made.frame = view.bounds
        made.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(made)
        content = made
    }
}
