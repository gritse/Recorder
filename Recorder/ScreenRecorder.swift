//
//  ScreenRecorder.swift
//  Recorder
//
//  Screen recorder using ScreenCaptureKit
//  Based on Nonstrict's working example
//  https://github.com/nonstrict-hq/ScreenCaptureKit-Recording-example

import Foundation
import ScreenCaptureKit
import AVFoundation
import OSLog
import Combine

@MainActor
class ScreenRecorder: NSObject, ObservableObject, SCStreamDelegate {
    @Published var isRecording = false
    @Published var error: Error?
    @Published var outputURL: URL?

    private let logger = Logger(subsystem: "com.recorder", category: "ScreenRecorder")
    private let videoSampleBufferQueue = DispatchQueue(label: "com.recorder.videoSampleBufferQueue")

    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var streamOutput: StreamOutput?
    private var stream: SCStream?

    // Start recording
    func startRecording() async throws {
        guard !isRecording else { return }

        logger.info("Starting screen recording...")

        // Create output URL
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let timestamp = dateFormatter.string(from: Date())
        let fileName = "ScreenRecording_\(timestamp).mov"

        let desktopURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        let url = desktopURL.appendingPathComponent(fileName)
        outputURL = url

        // Get the shareable content (displays and windows)
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)

        // Get the main display
        guard let display = content.displays.first else {
            throw RecorderError.noDisplayFound
        }

        // Get display size and scale factor
        let displaySize = CGDisplayBounds(display.displayID).size
        let displayScaleFactor: Int
        if let mode = CGDisplayCopyDisplayMode(display.displayID) {
            displayScaleFactor = mode.pixelWidth / mode.width
        } else {
            displayScaleFactor = 1
        }

        // Calculate video size (respecting H.264 max resolution)
        let videoSize = downsizedVideoSize(source: displaySize, scaleFactor: displayScaleFactor)

        // Create AVAssetWriter
        let writer = try AVAssetWriter(url: url, fileType: .mov)

        // Use AVOutputSettingsAssistant to get proper settings
        guard let assistant = AVOutputSettingsAssistant(preset: .preset3840x2160) else {
            throw RecorderError.cannotCreateAssistant
        }

        assistant.sourceVideoFormat = try CMVideoFormatDescription(
            videoCodecType: .h264,
            width: videoSize.width,
            height: videoSize.height
        )

        guard var outputSettings = assistant.videoSettings else {
            throw RecorderError.noVideoSettings
        }

        outputSettings[AVVideoWidthKey] = videoSize.width
        outputSettings[AVVideoHeightKey] = videoSize.height
        outputSettings[AVVideoColorPropertiesKey] = [
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
        ]

        // Create video input
        let videoInputWriter = AVAssetWriterInput(mediaType: .video, outputSettings: outputSettings)
        videoInputWriter.expectsMediaDataInRealTime = true

        guard writer.canAdd(videoInputWriter) else {
            throw RecorderError.cannotAddInput
        }

        writer.add(videoInputWriter)

        // Create audio input
        let audioSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 128_000
        ]

        let audioInputWriter = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
        audioInputWriter.expectsMediaDataInRealTime = true

        guard writer.canAdd(audioInputWriter) else {
            throw RecorderError.cannotAddInput
        }

        writer.add(audioInputWriter)

        guard writer.startWriting() else {
            throw writer.error ?? RecorderError.cannotStartWriting
        }

        self.assetWriter = writer
        self.videoInput = videoInputWriter
        self.audioInput = audioInputWriter

        // Create stream output handler
        let output = StreamOutput(videoInput: videoInputWriter, audioInput: audioInputWriter)
        self.streamOutput = output

        // Exclude this app from capture
        let excludedApps = content.applications.filter { app in
            Bundle.main.bundleIdentifier == app.bundleIdentifier
        }

        // Create content filter for the entire display
        let filter = SCContentFilter(display: display, excludingApplications: excludedApps, exceptingWindows: [])

        // Configure stream
        let streamConfig = SCStreamConfiguration()
        streamConfig.queueDepth = 6
        streamConfig.width = Int(displaySize.width) * displayScaleFactor
        streamConfig.height = Int(displaySize.height) * displayScaleFactor
        streamConfig.pixelFormat = kCVPixelFormatType_32BGRA
        streamConfig.colorSpaceName = CGColorSpace.sRGB
        streamConfig.showsCursor = true

        // Enable audio capture
        streamConfig.capturesAudio = true
        streamConfig.sampleRate = 48000
        streamConfig.channelCount = 2

        // Create and start stream
        let captureStream = SCStream(filter: filter, configuration: streamConfig, delegate: self)
        try captureStream.addStreamOutput(output, type: .screen, sampleHandlerQueue: videoSampleBufferQueue)
        try captureStream.addStreamOutput(output, type: .audio, sampleHandlerQueue: videoSampleBufferQueue)
        self.stream = captureStream

        try await captureStream.startCapture()

        // Start the AVAssetWriter session at .zero
        writer.startSession(atSourceTime: .zero)
        output.sessionStarted = true

        isRecording = true
        logger.info("Screen recording started successfully")
    }

    // Stop recording
    func stopRecording() async throws {
        guard isRecording, let writer = assetWriter, let videoInput = videoInput, let audioInput = audioInput, let output = streamOutput else { return }

        logger.info("Stopping screen recording...")

        // Stop the stream
        try await stream?.stopCapture()

        // Repeat last frame to ensure correct duration
        if let originalBuffer = output.lastSampleBuffer {
            let additionalTime = CMTime(seconds: ProcessInfo.processInfo.systemUptime, preferredTimescale: 100) - output.firstSampleTime
            let timing = CMSampleTimingInfo(
                duration: originalBuffer.duration,
                presentationTimeStamp: additionalTime,
                decodeTimeStamp: originalBuffer.decodeTimeStamp
            )
            if let additionalSampleBuffer = try? CMSampleBuffer(copying: originalBuffer, withNewTiming: [timing]) {
                videoInput.append(additionalSampleBuffer)
                output.lastSampleBuffer = additionalSampleBuffer
            }
        }

        // End session and finish writing
        writer.endSession(atSourceTime: output.lastSampleBuffer?.presentationTimeStamp ?? .zero)
        videoInput.markAsFinished()
        audioInput.markAsFinished()
        await writer.finishWriting()

        isRecording = false
        stream = nil
        streamOutput = nil
        self.videoInput = nil
        self.audioInput = nil
        assetWriter = nil

        logger.info("Screen recording stopped successfully")
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in
            self.logger.error("Stream stopped with error: \(error.localizedDescription)")
            self.error = error
            self.isRecording = false
        }
    }

    private func downsizedVideoSize(source: CGSize, scaleFactor: Int) -> (width: Int, height: Int) {
        let maxSize = CGSize(width: 4096, height: 2304) // H.264 max
        let w = source.width * Double(scaleFactor)
        let h = source.height * Double(scaleFactor)
        let r = max(w / maxSize.width, h / maxSize.height)

        return r > 1
            ? (width: Int(w / r), height: Int(h / r))
            : (width: Int(w), height: Int(h))
    }
}
