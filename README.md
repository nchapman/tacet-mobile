# tacet-mobile

Flutter mobile and tablet client for the [Tacet](https://github.com/nchapman/tacet) media server, targeting iOS and Android.

Tacet is a self-hosted, multi-zone hi-res audio server: it serves your local library, aggregates Qobuz, and groups playback devices into zones. This app is a full client — browse and control zones, or turn the phone itself into a playback device.

## Features

- **Library browsing** — albums, artists, and songs from the server library, with artwork and detail pages.
- **Search** — server-side search with client-side dedup.
- **Playlists** — browse, create, and reorder playlists; sync two-way with Qobuz.
- **Queue & suggestions** — manage the active zone's queue, plus radio and similar-track suggestions (`tacet-rec` powered, Qobuz-backed).
- **Zone control** — pick and switch between server zones (groups of playback devices).
- **On-device player** — register the phone as a Tacet player: the server sends transport commands over SSE and the app plays locally with `just_audio` (ExoPlayer/AVPlayer), with background playback, lock-screen/media-notification controls, interruption handling, and native FLAC passthrough (no transcoding for supported codecs).
- **Developer mode** — exposes experimental controls (e.g. suggestion mode overrides).

## Architecture

- **Design system**: Dark-only palette (`#09090b` background, `#111114` surfaces, Geist / Geist Mono typography, Lucide icons) aligned with the Tacet React web app.
- **Responsive layout**:
  - **Phone (`< 840dp`)**: 5-tab bottom navigation (`Home`, `Search`, `Albums`, `Artists`, `Settings`), docked `MobileMiniPlayer`, and modal `NowPlayingSheet` / `QueuePanel`.
  - **Tablet (`>= 840dp`)**: Persistent 240dp left `TacetSidebar`, collapsible 320dp right queue drawer, and full-width bottom `DesktopPlayerBar`.
- **Networking & state**:
  - `TacetClient` + `ZoneClient` (`lib/core/api/tacet_client.dart`) implementing `/api/v1/*` REST endpoints and `/api/v1/events` SSE live updates with automatic reconnect.
  - `flutter_riverpod` for server connection, live SSE session state, and data queries; `go_router` with `StatefulShellRoute.indexedStack` for navigation.
- **On-device playback** (`lib/core/player/`):
  - `LocalAudioEngine` executes server player commands (`set_uri`, `play`, `seek`, …) against a pluggable `LocalAudioBackend`, serializes commands, preloads the next track, and reports state back to the server.
  - `JustAudioBackend` wraps two `AudioPlayer` instances (active/standby) for gapless-ish track transitions; `TacetAudioHandler` (via `audio_service`) bridges OS media controls.
  - `audio_session` configures the music session, interruption, and becoming-noisy behavior.

## Development

Tooling is managed via [mise](https://mise.jdx.dev/) (`mise.toml`).

```bash
mise install          # Installs pinned Flutter SDK
mise run get          # flutter pub get
mise run check        # format-check, flutter analyze, flutter test
mise exec -- flutter run
```

Other tasks: `mise run coverage` (lcov report), `mise run release` (obfuscated release APK with symbol dump for crash de-obfuscation).

Tests live in `test/` (unit + widget, with fixtures) and `integration_test/` (driven via `test_driver/`).