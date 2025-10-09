//
//  RecorderError.swift
//  Recorder
//
//  Created by gritse on 30/10/2025.
//


import Foundation
import ScreenCaptureKit
import AVFoundation
import OSLog
import Combine

enum RecorderError: LocalizedError {
    case noDisplayFound
    case cannotCreateAssistant
    case noVideoSettings
    case cannotAddInput
    case cannotStartWriting

    var errorDescription: String? {
        switch self {
        case .noDisplayFound:
            return "No display found to record"
        case .cannotCreateAssistant:
            return "Cannot create AVOutputSettingsAssistant"
        case .noVideoSettings:
            return "AVOutputSettingsAssistant has no video settings"
        case .cannotAddInput:
            return "Cannot add input to AVAssetWriter"
        case .cannotStartWriting:
            return "Cannot start writing with AVAssetWriter"
        }
    }
}
