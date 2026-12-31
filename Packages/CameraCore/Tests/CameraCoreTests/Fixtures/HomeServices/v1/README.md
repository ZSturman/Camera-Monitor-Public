# Home Services contract fixtures

Response bodies copied from the Home Services repository's recorded
contract examples (`contracts/v1/examples/`, contract 1.0, produced by its
real gateway against isolated fixtures, regenerated 2026-10-20).
Each file is named after the example it came from:

| Fixture | Example |
| --- | --- |
| bootstrap-files-token.json | `*_bootstrap` |
| capabilities.json | `*_capabilities` |
| error-contract-version.json | `*_error_contract_version_unsupported` |
| error-unauthenticated.json | `*_error_unauthenticated` |
| error-forbidden.json | `*_error_forbidden_scope` |
| cameras.json | `*_cameras_list` |
| error-arm-unavailable.json | `*_camera_arm_unavailable` |
| error-live-unavailable.json | `*_camera_live_session_unavailable` |
| legacy-events.json | `*_media_legacy_events` |
| media-session.json | `*_media_session_create` |
| error-media-session-expired.json | `*_media_session_expired` |
| cameras-engine-ready.json | `*_camera_recording_get`, wrapped in a list (hls-recorder engine) |
| live-session.json | `*_camera_live_session` |
| recordings.json | `*_camera_recordings` |
| recording-protected.json | `*_camera_protect` |

Derived (not recorded): `bootstrap.json` is the bootstrap example with the
token replaced by the `camera-monitor` preset's scopes.

Contract 1.1 examples regenerated 2026-10-20 after the hls-recorder engine
shipped.
