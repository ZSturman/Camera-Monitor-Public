# Setup and troubleshooting

## Find your camera's address

- **Search This Network** finds ONVIF cameras. **Look on one device** checks an address you enter for RTSP, go2rtc, Frigate and
  Home Services.
- Otherwise look in the camera's manual or its own app for "RTSP" or "ONVIF". Many cameras need this turned on, with an
  account of its own.
- Battery cameras and cameras that only work through their maker's cloud usually have no local address. They cannot be
  added.

Away from home you need a private network such as Tailscale, or a VPN. Do not open a camera to the internet.

## Problems

| What you see | What to do |
| --- | --- |
| Can't reach the camera | Check that it is on the same network. On iPhone and iPad allow Settings › Privacy & Security › Local Network › Camera Monitor; on a Mac, System Settings › Privacy & Security › Local Network. |
| Sign-in failed | Many cameras use a separate RTSP or ONVIF account. Open Settings › Connections, choose the connection and enter it again. |
| Connected, but no picture | The camera may use a format other than H.264 or H.265. Choose another stream or profile in its settings. |
| Status is Unknown or Picture stopped | The app could not confirm the picture. Choose the reload button; it also retries by itself. |
| Black picture, or View blocked | The server sees frames but no usable picture. Check the shutter, lens and light. |
| The list shows old pictures instead of live video | You are on mobile data, a hotspot or Low Data Mode. Open a camera to watch it, or turn on **Also on mobile data and hotspots** in Settings. Only the first four cameras play in the list. |
| Save to Photos does nothing | Allow it in Settings › Privacy & Security › Photos › Camera Monitor, or choose **Share**. |
| Token refused over http | Servers that use a token need HTTPS, except on the same device. |

## Known limits

- Watching a stream does not record it. Nothing runs while the app is closed.
- Black and blocked pictures are recognised only with Home Services. For a camera added by address, the status says only
  whether the stream works.
- Audio is not played for RTSP cameras.
- Tested with local test servers, simulated ONVIF, go2rtc and Frigate servers, and one real USB camera through Home
  Services. Camera models have not been tested one by one.
