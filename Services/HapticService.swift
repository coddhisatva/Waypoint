//
//  HapticService.swift
//  Waypoint
//
//  Created by Conor Egan on 8/16/25.
//

import Foundation
import CoreHaptics
import UIKit

class HapticService: ObservableObject {

    // MARK: - Constants

    private let zoneRange: Double = 20.0        // ±15° zone
    private let minIntensity: Float = 0.1       // Intensity at 15° boundary
    private let maxIntensity: Float = 1.0       // Intensity at center (0°)
    private let feedbackInterval: TimeInterval = 0.1  // Feedback every 0.1 seconds
    private let minSharpness: Float = 0.8  // Haptic feedback sharpness
    private let maxSharpness: Float = 0.0

    // MARK: - State

    private var hapticEngine: CHHapticEngine?
    private var feedbackTimer: Timer?
    private var isInZone = false
    private var currentPlayer: CHHapticPatternPlayer?
    private var engineNeedsStart = true

    // MARK: - Initialization

    init() {
        setupHapticEngine()
    }

    /// Initializes the Core Haptics engine
    private func setupHapticEngine() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            print("Haptic engine not supported on this device")
            return
        }

        do {
            hapticEngine = try CHHapticEngine()

            // Handle engine being stopped by the system (e.g. app backgrounding)
            hapticEngine?.stoppedHandler = { [weak self] reason in
                print("Haptic engine stopped: \(reason.rawValue)")
                self?.engineNeedsStart = true
            }

            // Handle engine reset (e.g. after audio session interruption)
            hapticEngine?.resetHandler = { [weak self] in
                print("Haptic engine reset")
                self?.engineNeedsStart = true
                self?.startEngine()
            }

            startEngine()
        } catch {
            print("Failed to create haptic engine: \(error)")
        }
    }

    /// Starts the haptic engine, called on init and after system interruptions
    private func startEngine() {
        do {
            try hapticEngine?.start()
            engineNeedsStart = false
        } catch {
            print("Failed to start haptic engine: \(error)")
            engineNeedsStart = true
        }
    }

    // MARK: - Main Method

    /// Updates haptic feedback based on compass alignment
    func updateAlignmentFeedback(degreesOffTarget: Double) {
        let absAlignment = abs(degreesOffTarget)

        // Check if we're in the haptic zone
        if absAlignment <= zoneRange {
            if !isInZone {
                // Just entered zone - start continuous feedback
                isInZone = true
                //startContinuousFeedback()   //enhance this if we want continuous, which we don't rn
            }

            // Calculate intensity based on distance from center
            let normalizedDistance = Float(absAlignment / zoneRange)  // 0.0 to 1.0
            let sharpDistance = min(1.0, normalizedDistance * 2.0) // sharpness final range of half the zone
            let intensityDiff = maxIntensity - minIntensity
            let sharpnessDiff = maxSharpness - minSharpness
            let intensity = maxIntensity - Float(normalizedDistance) * intensityDiff
            let sharpness = maxSharpness - Float(normalizedDistance) * sharpnessDiff

            // Provide immediate feedback
            provideFeedback(intensity: intensity, sharpness: sharpness)

            // Debug output
            if degreesOffTarget > 0 {
                print("R")  // Right of target
            } else if degreesOffTarget < 0 {
                print("L")  // Left of target
            } else {
                print("")   // No letter at 0
            }

        } else {
            if isInZone {
                // Left zone - stop continuous feedback
                isInZone = false
                stopContinuousFeedback()
            }
        }
    }

    // MARK: - Timer Management

    /// Starts continuous haptic feedback timer
    private func startContinuousFeedback() {
        feedbackTimer = Timer.scheduledTimer(withTimeInterval: feedbackInterval, repeats: true) { [weak self] _ in
            guard let self = self else { return }

            // Timer will provide continuous feedback while in zone
            // The main feedback is handled in updateAlignmentFeedback
        }
    }

    /// Stops continuous haptic feedback timer
    private func stopContinuousFeedback() {
        feedbackTimer?.invalidate()
        feedbackTimer = nil
    }

    // MARK: - Haptic Feedback

    /// Provides haptic feedback at specified intensity
    private func provideFeedback(intensity: Float, sharpness: Float) {
        guard hapticEngine != nil else { return }

        // Restart engine if it was stopped by the system
        if engineNeedsStart {
            startEngine()
        }

        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
            ],
            relativeTime: 0
        )

        playHapticEvent(event)
    }

    /// Plays the haptic event
    private func playHapticEvent(_ event: CHHapticEvent) {
        do {
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try hapticEngine?.makePlayer(with: pattern)
            try player?.start(atTime: CHHapticTimeImmediate)
            // Retain the player until the next event to prevent premature deallocation
            currentPlayer = player
        } catch {
            print("Failed to play haptic event: \(error)")
            // If playback fails, try restarting the engine for the next attempt
            engineNeedsStart = true
        }
    }

    // MARK: - Cleanup

    /// Resets all haptic state for new destination
    func resetAllState() {
        stopContinuousFeedback()
        isInZone = false
        currentPlayer = nil
    }

    deinit {
        stopContinuousFeedback()
        currentPlayer = nil
        hapticEngine?.stop()
    }
}
