# Providers

What each connection type uses, and how it was tested. "Simulated" means the local fixture server
(`Scripts/fixtures/serve.py`), which imitates the documented interface and does not certify a product.

| Provider | Uses | Tested with |
| --- | --- | --- |
| RTSP | OPTIONS, DESCRIBE, SETUP, PLAY over TCP or TLS; Basic and Digest; H.264 and H.265 | mediamtx test streams |
| HLS, MJPEG | Sign-in only for the stream's own address. MJPEG needs two frames and is stale after 10 s without one | Test streams |
| ONVIF | Profile S subset: device information, profiles, stream and snapshot address, WS-Security. Search works on macOS; on iPhone and iPad enter the address | Simulated |
| go2rtc | `/api/streams`, `/api/frame.jpeg`, RTSP, HLS or MJPEG output. Source addresses are never shown, because they can contain passwords | Simulated; stream list of a real server |
| Frigate | Configuration, events, clips, snapshots, RTSP restream, deletion, retain, sign-in | Simulated |
| Home Services | API contract 1.x: live sessions, recordings, export, deletion, arming, picture status | Real server and camera; a fixture for changes |
| Cameras on this device | AVCaptureDevice: built-in, USB and Continuity Cameras | macOS |

Detection and recording switches of Frigate are shown but cannot be changed, because Frigate offers them only through
MQTT. Alerts use ntfy: the app sends a test message and lists recent ones.

Each provider is independent. One that fails never hides the cameras of another, and a feature appears only when the
server really offers it. The code is in `Packages/CameraCore/Sources/CameraCore/Providers`.
