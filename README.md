# tacet-mobile

Flutter mobile and tablet client for the [Tacet](https://github.com/nchapman/tacet) media server, targeting iOS and Android.

## Architecture

- **Design system**: Dark-only palette (`#09090b` background, `#111114` surfaces, Geist / Geist Mono typography, Lucide icons) aligned with the Tacet React web app.
- **Responsive layout**:
  - **Phone (`< 840dp`)**: 5-tab bottom navigation (`Home`, `Search`, `Albums`, `Artists`, `Settings`), docked `MobileMiniPlayer`, and modal `NowPlayingSheet` / `QueuePanel`.
  - **Tablet (`>= 840dp`)**: Persistent 240dp left `TacetSidebar` (with `Home`, `Search`, `Albums`, `Artists`, `Songs`, Settings gear, and library count footer), collapsible 320dp right queue drawer, and full-width bottom `DesktopPlayerBar`.
- **Networking & state**:
  - `TacetClient` + `ZoneClient` (`lib/core/api/tacet_client.dart`) implementing `/api/v1/*` REST endpoints and `/api/v1/events` SSE live updates with automatic reconnect.
  - `flutter_riverpod` for server connection, live SSE session state, and data queries; `go_router` with `StatefulShellRoute.indexedStack` for navigation.

## Development

Tooling is managed via [mise](https://mise.jdx.dev/) (`mise.toml`).

```bash
mise install          # Installs pinned Flutter SDK
mise run get          # flutter pub get
mise run check        # format-check, flutter analyze, flutter test
mise exec -- flutter run
```
