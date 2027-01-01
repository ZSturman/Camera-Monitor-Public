# Camera Monitor

A free iPhone, iPad and Mac app for watching your own cameras. It connects directly to the cameras and servers you add.
There is no account, no analytics and no cloud service in between.

![Live cameras on a Mac](docs/screenshots/1.1/mac-cameras.png)

<p>
  <img src="docs/screenshots/1.1/iphone-cameras.png" width="200" alt="Live camera list on iPhone">
  <img src="docs/screenshots/1.1/iphone-camera.png" width="200" alt="One camera, with Take Picture and Full Screen">
  <img src="docs/screenshots/1.1/ipad-cameras.png" width="330" alt="Cameras on iPad">
</p>

The screenshots show test patterns.

## Download

- **Mac:** download `CameraMonitor-<version>-mac.zip` from
  [Releases](https://github.com/ZSturman/Camera-Monitor-Public/releases/latest), unzip it, and move **Camera Monitor** to
  Applications. It is signed and notarized by Apple. Or use Homebrew:
  `brew trust --tap zsturman/tap && brew install --cask zsturman/tap/camera-monitor`
- **iPhone and iPad:** see the [project page](https://zacharysturman.com/projects/camera-monitor) for App Store
  availability. You can also build it yourself (below).

**Requires** macOS 14, iOS 17 or iPadOS 17, or later.

## Start in a minute

No camera at hand? Choose **Enter an Address…**, select **HLS stream**, and paste Apple's public test stream:
`https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_16x9/bipbop_16x9_variant.m3u8`

For your own camera use **Search This Network**, or enter the address from its manual (often `rtsp://<address>:554/…`), then
**Test Connection** and **Save**.

## What it connects to

| Connection | Live view | Also |
| --- | --- | --- |
| RTSP address | Built-in player (H.264 and H.265, RTSPS) | |
| HLS address | Yes | |
| MJPEG address | Yes, and says when the picture stops | |
| ONVIF camera | Yes | Snapshots, device information |
| go2rtc server | Every stream | Snapshots |
| Frigate NVR | Yes | Events, clips, export, deletion |
| [Home Services](https://github.com/ZSturman/Home-Services-Public) (optional server) | Yes | Recordings, export, deletion, arming, picture checks |
| Cameras attached to a Mac, or to an iPad with USB-C | Yes | Preview only |

The camera list plays up to four cameras live at once; on mobile data it shows their last pictures instead (you can change this
in Settings). Open a camera to watch it, take a picture, fill the screen or look at its recordings.

**Watching is not recording.** Recordings, motion detection and alerts come from a camera, NVR or server that is always
on. The app shows only what each connection can really do, and "Online" only while it can confirm it.

Widgets show the last known status of your cameras. Alerts use [ntfy](https://ntfy.sh), if your server sends them.

## Help

- [Setup and troubleshooting](docs/HELP.md)
- [Known limits](docs/HELP.md#known-limits)
- [Privacy policy](https://zacharysturman.com/camera-monitor/privacy)
- [Release notes](CHANGELOG.md)
- Found a problem? [Open an issue](https://github.com/ZSturman/Camera-Monitor-Public/issues). Leave out addresses,
  passwords and pictures from your cameras.

## Build from source

Needs Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
xcodegen generate
open CameraMonitor.xcodeproj     # choose your own team under Signing & Capabilities
cd Packages/CameraCore && swift test
```

Tests against servers are skipped unless the local fixtures run: `python3 Scripts/fixtures/serve.py`,
`Scripts/fixtures/rtsp.sh`, then set `CAMERA_MONITOR_FIXTURE_BASE=http://127.0.0.1:8796`. See
[providers](docs/PROVIDERS.md) and [the RTSP player](docs/RTSP_GATE.md) for how it works.

## License

[MIT](LICENSE). The app contains no third-party code. It is not affiliated with Frigate, go2rtc, ntfy, ONVIF or any
camera maker.
