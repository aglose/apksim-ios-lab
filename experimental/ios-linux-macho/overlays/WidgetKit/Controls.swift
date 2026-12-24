import AppIntents
import Foundation
import SwiftUI

@MainActor @preconcurrency public struct ControlWidgetButtonDefaultActionLabel: View {
    public var body: some View { EmptyView() }
}
@MainActor @preconcurrency public struct ControlWidgetButton<Label: View, ActionLabel: View, Action>: ControlWidgetTemplate {
    let action: Action
    let label: () -> Label
    public init(action: Action, @ViewBuilder label: @escaping () -> Label)
        where ActionLabel == ControlWidgetButtonDefaultActionLabel, Action: AppIntent {
        self.action = action
        self.label = label
    }
    public var body: Never { noWidgetBody() }
}

@resultBuilder public enum ControlWidgetTemplateBuilder {
    public static func buildBlock<T: ControlWidgetTemplate>(_ template: T) -> T { template }
}

@MainActor @preconcurrency public struct StaticControlConfiguration<Content: ControlWidgetTemplate>: ControlWidgetConfiguration {
    let kind: String
    let content: () -> Content
    public init(kind: String, @ControlWidgetTemplateBuilder content: @escaping () -> Content) {
        self.kind = kind
        self.content = content
    }
    public var body: Never { noWidgetBody() }
}
@MainActor @preconcurrency public struct AppIntentControlConfiguration<Configuration: ControlConfigurationIntent, Content: ControlWidgetTemplate>: ControlWidgetConfiguration {
    let kind: String
    let content: (Configuration) -> Content
    public init(kind: String, intent: Configuration.Type = Configuration.self,
                @ControlWidgetTemplateBuilder content: @escaping (Configuration) -> Content) {
        self.kind = kind
        self.content = content
    }
    public var body: Never { noWidgetBody() }
}

private enum ControlOption {
    case name(LocalizedStringResource), description(LocalizedStringResource), prompt
}
private struct ConfiguredControl<Base: ControlWidgetConfiguration>: ControlWidgetConfiguration {
    let body: Base
    let option: ControlOption
}
extension ControlWidgetConfiguration {
    public func displayName(_ name: LocalizedStringResource) -> some ControlWidgetConfiguration {
        ConfiguredControl(body: self, option: .name(name))
    }
    public func description(_ description: LocalizedStringResource) -> some ControlWidgetConfiguration {
        ConfiguredControl(body: self, option: .description(description))
    }
    public func promptsForUserConfiguration() -> some ControlWidgetConfiguration {
        ConfiguredControl(body: self, option: .prompt)
    }
}
