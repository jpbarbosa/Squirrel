//
//  ViewModel+Preferences.swift
//  Squirrel
//
//  Created by A. Zheng (github.com/aheze) on 2/1/23.
//  Copyright © 2023 A. Zheng. All rights reserved.
//

import SwiftUI

/// Stores the default preferences..
enum Preferences {
    static let enabled = true
    static let naturalScrolling = true
    static let pointerColor = 0x007EEF
    static let pointerLength = CGFloat(20)
    static let pointerOpacity = CGFloat(0.95)
    static let pointerScaleRatio = CGFloat(1.4)

    static let launchSimulatorOnStartup: Bool = false
    static let quitIfSimulatorClosed: Bool = false
    static let numberOfScrollSteps = 10
    static let scrollInactivityTimeout = CGFloat(1)
    static let scrollInterval = CGFloat(0.015)
    static let deviceBezelInsetTop = CGFloat(180)
    static let deviceBezelInsetLeft = CGFloat(20)
    static let deviceBezelInsetRight = CGFloat(20)
    static let deviceBezelInsetBottom = CGFloat(100)
    static let simulatorPath: String = "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app/"
    static let simulatorCheckFrequency: TimeInterval = 10
    static let menuMaximumHeight = CGFloat(650)
    static let menuWidth = CGFloat(200)
}

extension ViewModel {
    func resetPreferences() {
        enabled = Preferences.enabled
        naturalScrolling = Preferences.naturalScrolling
        pointerColor = Preferences.pointerColor
        pointerLength = Preferences.pointerLength
        pointerOpacity = Preferences.pointerOpacity
        pointerScaleRatio = Preferences.pointerScaleRatio

        launchSimulatorOnStartup = Preferences.launchSimulatorOnStartup
        quitIfSimulatorClosed = Preferences.quitIfSimulatorClosed
        numberOfScrollSteps = Preferences.numberOfScrollSteps
        scrollInactivityTimeout = Preferences.scrollInactivityTimeout
        scrollInterval = Preferences.scrollInterval
        deviceBezelInsetTop = Preferences.deviceBezelInsetTop
        deviceBezelInsetLeft = Preferences.deviceBezelInsetLeft
        deviceBezelInsetRight = Preferences.deviceBezelInsetRight
        deviceBezelInsetBottom = Preferences.deviceBezelInsetBottom
        simulatorPath = Preferences.simulatorPath
        simulatorCheckFrequency = Preferences.simulatorCheckFrequency
        menuMaximumHeight = Preferences.menuMaximumHeight
        menuWidth = Preferences.menuWidth

        redrawPreferences.send()
    }
}
