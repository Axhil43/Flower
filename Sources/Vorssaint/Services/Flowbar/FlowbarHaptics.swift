// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit

/// Light trackpad feedback. Macs without a Force Touch trackpad ignore it.
enum FlowerHaptics {
    /// A button or a choice.
    static func tap() { perform(.alignment) }
    /// A slider passing a quarter mark, or a mode change.
    static func step() { perform(.levelChange) }

    /// A knock: something is done or needs an answer.
    static func alert() {
        for beat in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(beat) * 0.12) { perform(beat == 1 ? .generic : .levelChange) }
        }
    }

    private static func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        guard FlowbarSettings.shared.hapticsEnabled else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}
