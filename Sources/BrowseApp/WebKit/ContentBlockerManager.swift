import Foundation
import WebKit
import BrowseCore

@MainActor
final class ContentBlockerManager {
    private(set) var compiledRuleList: WKContentRuleList?
    private(set) var isEnabled: Bool
    private var attachedControllers: NSHashTable<WKUserContentController> = .weakObjects()

    init(isEnabled: Bool = true) {
        self.isEnabled = isEnabled
    }

    func prepare() async {
        guard let json = try? AdBlockRuleBuilder.buildJSONString() else { return }
        guard let store = WKContentRuleListStore.default() else { return }

        do {
            let list = try await store.compileContentRuleList(
                forIdentifier: AdBlockRuleBuilder.ruleListIdentifier,
                encodedContentRuleList: json
            )
            self.compiledRuleList = list
            if let list {
                applyToAllControllers(list: list)
            }
        } catch {
            // Fallback: try looking up previously compiled rule list if already cached
            if let cached = try? await store.contentRuleList(forIdentifier: AdBlockRuleBuilder.ruleListIdentifier) {
                self.compiledRuleList = cached
                applyToAllControllers(list: cached)
            }
        }
    }

    func register(userContentController: WKUserContentController) {
        attachedControllers.add(userContentController)
        if isEnabled, let list = compiledRuleList {
            userContentController.add(list)
        }
    }

    func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled
        guard let list = compiledRuleList else { return }
        for controller in attachedControllers.allObjects {
            if enabled {
                controller.add(list)
            } else {
                controller.remove(list)
            }
        }
    }

    private func applyToAllControllers(list: WKContentRuleList) {
        for controller in attachedControllers.allObjects {
            if isEnabled {
                controller.add(list)
            } else {
                controller.remove(list)
            }
        }
    }
}
