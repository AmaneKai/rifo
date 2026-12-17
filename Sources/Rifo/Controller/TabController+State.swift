import Foundation

extension TabController {
    // Before the first scan, so remembered windows keep their places as they are found.
    func restoreModel() {
        guard let saved = store.load() else { return }
        model = saved
        lastSaved = saved
        restore.begin(
            remembering: saved.windowIDs, until: Date() + Config.restoreGrace)
    }

    // Written only when something changed, which most refreshes do not.
    func saveModel() {
        guard model != lastSaved else { return }
        do {
            try store.save(model)
            lastSaved = model
            saveFailed = false
        } catch {
            if !saveFailed { Log.error("cannot save state: \(error.localizedDescription)") }
            saveFailed = true
        }
    }
}
