//
//  StreamOutput.swift
//  Recorder
//
//  Created by gritse on 30/10/2025.
//


import Foundation
import ScreenCaptureKit
import AVFoundation
import OSLog
import Combine

class StreamOutput: NSObject, SCStreamOutput {
    let videoInput: AVAssetWriterInput
    let audioInput: AVAssetWriterInput
    var sessionStarted = false
    var firstSampleTime: CMTime = .zero
    var lastSampleBuffer: CMSampleBuffer?

    init(videoInput: AVAssetWriterInput, audioInput: AVAssetWriterInput) {
        self.videoInput = videoInput
        self.audioInput = audioInput
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sessionStarted else { return }
        guard sampleBuffer.isValid else { return }

        switch type {
        case .screen:
            // Validate frame status for video
            guard let attachmentsArray = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                  let attachments = attachmentsArray.first,
                  let statusRawValue = attachments[SCStreamFrameInfo.status] as? Int,
                  let status = SCFrameStatus(rawValue: statusRawValue),
                  status == .complete
            else { return }

            if videoInput.isReadyForMoreMediaData {
                // Save first sample timestamp
                if firstSampleTime == .zero {
                    firstSampleTime = sampleBuffer.presentationTimeStamp
                }

                // Offset timestamp relative to first sample
                let lastSampleTime = sampleBuffer.presentationTimeStamp - firstSampleTime

                // Save last sample buffer
                lastSampleBuffer = sampleBuffer

                // Create retimed sample buffer
                let timing = CMSampleTimingInfo(
                    duration: sampleBuffer.duration,
                    presentationTimeStamp: lastSampleTime,
                    decodeTimeStamp: sampleBuffer.decodeTimeStamp
                )
                if let retimedSampleBuffer = try? CMSampleBuffer(copying: sampleBuffer, withNewTiming: [timing]) {
                    videoInput.append(retimedSampleBuffer)
                } else {
                    print("Couldn't copy CMSampleBuffer, dropping frame")
                }
            } else {
                print("AVAssetWriterInput isn't ready, dropping frame")
            }

        case .audio:
            if audioInput.isReadyForMoreMediaData {
                // Save first sample timestamp if not set yet
                if firstSampleTime == .zero {
                    firstSampleTime = sampleBuffer.presentationTimeStamp
                }

                // Offset timestamp relative to first sample
                let audioTime = sampleBuffer.presentationTimeStamp - firstSampleTime

                // Create retimed audio sample buffer
                let timing = CMSampleTimingInfo(
                    duration: sampleBuffer.duration,
                    presentationTimeStamp: audioTime,
                    decodeTimeStamp: sampleBuffer.decodeTimeStamp
                )
                if let retimedSampleBuffer = try? CMSampleBuffer(copying: sampleBuffer, withNewTiming: [timing]) {
                    audioInput.append(retimedSampleBuffer)
                } else {
                    print("Couldn't copy audio CMSampleBuffer, dropping audio sample")
                }
            } else {
                print("Audio AVAssetWriterInput isn't ready, dropping audio sample")
            }

        case .microphone:
            break
        @unknown default:
            break
        }
    }
}
