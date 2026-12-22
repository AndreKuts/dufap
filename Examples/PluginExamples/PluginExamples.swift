import Dufap
import Foundation

nonisolated enum Analytics {
    static func track(_ name: String) {
        print("track:", name)
    }
}

nonisolated struct AnalyticsActionPlugin: ActionPlugin {
    func receive(_ event: ActionLifecycleEvent) {
        guard event.phase == .willTrigger, let login = event.action as? LoginExampleAction,
            case .submitTapped = login
        else { return }
        Analytics.track("login_submitted")
    }
}

@discardableResult
func configurePlugins() -> ActionTracer? {
    ActionPluginRegistry.register(AnalyticsActionPlugin())
    #if DEBUG
        let tracer = ActionTracer(limit: 100)
        ActionPluginRegistry.register(LoggerActionPlugin(logsWillTrigger: false))
        ActionPluginRegistry.register(tracer)
        return tracer
    #else
        return nil
    #endif
}
