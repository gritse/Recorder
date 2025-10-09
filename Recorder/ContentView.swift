//
//  ContentView.swift
//  Recorder
//
//  Created by gritse on 09/10/2025.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var recorder = ScreenRecorder()
    @State private var showError = false

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Circle()
                    .fill(recorder.isRecording ? Color.red : Color.gray)
                    .frame(width: 12, height: 12)

                Text(recorder.isRecording ? "Recording..." : "Ready")
                    .font(.headline)
            }

            Button(action: {
                Task {
                    do {
                        if recorder.isRecording {
                            try await recorder.stopRecording()
                        } else {
                            try await recorder.startRecording()
                        }
                    } catch {
                        recorder.error = error
                        showError = true
                    }
                }
            }) {
                HStack {
                    Image(systemName: recorder.isRecording ? "stop.circle.fill" : "record.circle")
                        .font(.system(size: 24))
                    Text(recorder.isRecording ? "Stop Recording" : "Start Recording")
                        .font(.title3)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(recorder.isRecording ? Color.red : Color.blue)
                .foregroundColor(.white)
                .cornerRadius(10)
            }
            .buttonStyle(.plain)

            // Info text
            Text("Recordings will be saved to your Desktop")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(30)
        .frame(width: 400, height: 200)
        .alert("Error", isPresented: $showError, presenting: recorder.error) { _ in
            Button("OK") { }
        } message: { error in
            Text(error.localizedDescription)
        }
    }
}

#Preview {
    ContentView()
}
