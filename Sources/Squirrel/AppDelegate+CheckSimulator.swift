//
//  AppDelegate+CheckSimulator.swift
//  Squirrel
//
//  Created by Kai Quan Tay on 2/2/23.
//

import Cocoa

extension AppDelegate {
    func openSimulator() -> Bool {
        guard !isSimulatorOpen(), viewModel.launchSimulatorOnStartup else { return true }
        let url = URL(fileURLWithPath: viewModel.simulatorPath)
        if NSWorkspace.shared.open(url) {
            return true
        }
        /// If it failed to open the simulator, don't quit if simulator is closed
        /// As it will result in the app quitting right after startup
        viewModel.quitIfSimulatorClosed = false
        return false
    }

    func checkIfSimulatorIsOpen() {
        if !isSimulatorOpen() && viewModel.quitIfSimulatorClosed {
            viewModel.quitApplication()
        }

        /// Check again after the configured interval.
        Task { [weak self] in
            guard let frequency = self?.viewModel.simulatorCheckFrequency else { return }
            try? await Task.sleep(for: .seconds(frequency))
            self?.checkIfSimulatorIsOpen()
        }
    }

    func isSimulatorOpen() -> Bool {
        let bundleUrl = URL(fileURLWithPath: viewModel.simulatorPath)
        let applications = NSWorkspace.shared.runningApplications
        return applications.contains { app in
            app.bundleURL == bundleUrl
        }
    }
}
