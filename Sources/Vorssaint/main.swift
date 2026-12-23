// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

#if FLOWER_BUILD
if let index = CommandLine.arguments.firstIndex(of: "--flower-preview"),
   CommandLine.arguments.indices.contains(index + 1) {
    let destination = URL(fileURLWithPath: CommandLine.arguments[index + 1])
    MainActor.assumeIsolated {
    FlowbarSideDockController.shared.selectedTab = .chat
    let renderer = ImageRenderer(content: FlowbarSideDockView()
        .environment(\.colorScheme, .dark)
        .frame(width: 420, height: 760)
        .padding(16)
        .background(Color(red: 0.035, green: 0.045, blue: 0.08)))
    renderer.scale = 2
    if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
        do { try png.write(to: destination, options: .atomic); exit(0) }
        catch { fputs("Could not write preview\n", stderr); exit(1) }
    }
    fputs("Could not render preview\n", stderr)
    exit(1)
    }
}
#endif

// Select backup mode before cleanup and diagnostic arguments can act. Invalid
// backup commands must leave files, input mappings and recovery journals alone.
if let command = SettingsBackupSupport.command(in: CommandLine.arguments) {
    SettingsBackup.runCommandAndExit(command)
}

SuperKeyMappingGuard.runIfRequestedAndExit()
Defaults.register()
let configuredFeatureKeys = SettingsBackup.applyConfigFileAtLaunch()
NotchControlItem.keyboardLightIsSupported = { BrightnessService.keyboardLightIsSupported }
MouseAccelerationGuard.runIfRequestedAndExit()
MouseAccelerationService.recoverPendingAtLaunch()

if CommandLine.arguments.contains("--selftest") {
    SelfTest.runAndExit()
}
if CommandLine.arguments.contains("--sensors") {
    SensorDump.runAndExit()
}
if CommandLine.arguments.contains("--uninstall") {
    Uninstaller.runAndExit()
}

#if VORSSAINT_DEVELOPMENT
// A probe mode on its own would otherwise launch the whole app, and TCC kills
// that from a shell whose host app lacks a Bluetooth usage description. The
// commands above come first, so `--selftest` beside a probe mode runs the
// selftest, not the probe.
if NotchPresentationProbe.isRequested(by: CommandLine.arguments) {
    NotchPresentationProbe.runAndExit()
}
#endif

let app = NSApplication.shared
let delegate = AppDelegate()
delegate.configuredFeatureKeys = configuredFeatureKeys
app.delegate = delegate
app.run()
