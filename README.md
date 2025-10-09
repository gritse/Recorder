# macOS Screen Recorder

A working example of screen and system audio recording on macOS using ScreenCaptureKit.

## Features

- Screen recording using ScreenCaptureKit
- System audio capture support
- Records to .mov files on Desktop
- SwiftUI interface with start/stop controls
- Proper timestamp synchronization between video and audio
- H.264 video encoding with AAC audio

## Requirements

- macOS 15.7 or later
- Xcode 26.0 or later
- Swift 5.0

## Permissions

The app requires the following permissions:
- Screen Recording permission
- Audio Input permission (for system audio capture)

macOS will prompt you to grant these permissions when you first run the app.

## Usage

1. Open the project in Xcode
2. Build and run the app
3. Click "Start Recording" to begin capturing screen and audio
4. Click "Stop Recording" to finish
5. Recording will be saved to your Desktop with a timestamp

## Credits

Based on the excellent working example by [Nonstrict](https://github.com/nonstrict-hq/ScreenCaptureKit-Recording-example).

## License

MIT License - see [LICENSE](LICENSE) file for details.
