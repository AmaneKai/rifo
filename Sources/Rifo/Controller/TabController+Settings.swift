extension TabController {
    // At start and on "reload-config". Apps newly listed as floating apply to windows opened
    // from now on.
    func loadSettings() {
        let result = settingsFile.load()
        if !result.isRejected { settings = result.settings }
        for problem in result.problems { Log.warning("config: \(problem)") }
        setResizeMode(false)
        onSettingsChange?(settings)
        Log.info("config loaded, \(result.problems.count) problem(s)")
    }
}
