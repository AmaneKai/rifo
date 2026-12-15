import Foundation

// While resize mode is on, plain H J K L are taken from every app, so it also ends by itself
// when left alone.
extension TabController {
    func setResizeMode(_ on: Bool) {
        resizeMode = on
        restartResizeTimeout()
    }

    // Each resize key gives the mode its full time again.
    func restartResizeTimeout() {
        resizeTimeout?.cancel()
        resizeTimeout = nil
        guard resizeMode else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.resizeTimeout = nil
            self?.resizeMode = false
            self?.render()
        }
        resizeTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + settings.resizeModeTimeout, execute: work)
    }
}
