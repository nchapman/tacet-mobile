# Web/Desktop parity: what changed since v0.12.1

Reference: `../tacet` `2c0668e` (Release v0.12.1) → `1bc54fc` (Release v0.15.1), 2026‑11‑29 → 2026‑12‑02.
Releases in that window: **v0.12.2, v0.12.3, v0.13.0, v0.14.0, v0.15.0, v0.15.1**.
Scope of this doc: user-facing features and API/model changes that mobile does not yet have. Pure web/desktop UI polish (Tauri titlebar drag, Radix tooltips, Tailwind hover polish) is summarized at the end and mostly N/A for Flutter.

Status legend: **[ ]** not started · **[~]** partially present in mobile · **N/A** web/desktop-only.

---

## 1. Playlists (new feature, v0.13.0) — biggest gap

A full local + Qobuz-hybrid playlist system: REST API, SSE, SQLite store, web UI, and `tacet-rec`-powered suggestions.

### 1.1 REST API (`src/api/handlers_playlists.rs`, `web/src/api/client.ts`)

| Method | Path | Notes |
|---|---|---|
| `GET` | `/api/v1/playlists` | `{ playlists: PlaylistSummary[], total }` |
| `POST` | `/api/v1/playlists` | body `{ name, description?, trackIds?, tracks?: PlaylistTrackInput[], syncToQobuz? }` → `PlaylistDetail` |
| `POST` | `/api/v1/playlists/sync` | Pull Qobuz playlists → `{ synced, playlists, total }` |
| `GET` | `/api/v1/playlists/{id}` | `PlaylistDetail` |
| `PATCH` | `/api/v1/playlists/{id}` | `{ name?, description?, syncToQobuz? }`; name/description + `syncToQobuz` are applied atomically |
| `DELETE` | `/api/v1/playlists/{id}` | `{ removed, id }`; emits `playlists.updated { playlistId, deleted: true }` |
| `POST` | `/api/v1/playlists/{id}/copy` | `{ name?, syncToQobuz? }` → `PlaylistDetail` ("Duplicate"; `syncToQobuz` publishes a new remote playlist with rollback on failure) |
| `POST` | `/api/v1/playlists/{id}/tracks` | `{ trackIds?, tracks?, allowDuplicates? }` → `{ playlist, added, skipped, localOnly? }` |
| `DELETE` | `/api/v1/playlists/{id}/tracks/{itemId}` | `PlaylistDetail` |
| `POST` | `/api/v1/playlists/{id}/tracks/{itemId}/move` | `{ toPosition }` → `PlaylistDetail` |
| `GET` | `/api/v1/playlists/{id}/suggestions?limit&scope=all\|local\|qobuz&exclude=` | `{ tracks: Track[], sourceCounts, signalsUsed }`; `exclude` lets "Refresh" return a fresh batch |

Note: these routes are **not** in `src/api/openapi.yaml`; the source of truth is `handlers_playlists.rs` + `web/src/api/client.ts`.

### 1.2 Models (`web/src/api/types.ts`)

```ts
PlaylistTrackInput { trackId, title?, artist?, album?, albumId?, durationSec?, artworkUrl?, isrc? }
PlaylistSummary    { id, source, isReadOnly, name, description?, artworkUrl?, mosaicArtworkUrls[], trackCount, durationSec, createdAt, updatedAt, lastPlayedAt? }
PlaylistItem       { id, position, trackId, addedAt, available, notSynced?, track: Track }
PlaylistDetail     extends PlaylistSummary { items: PlaylistItem[] }
PlaylistsUpdatedEvent { playlistId, deleted? }   // SSE "playlists.updated"
```

Semantics worth preserving on mobile:
- `source`: `local` vs `qobuz` (read-only remote mirror) vs hybrid (local playlist linked via `qobuz_id`).
- `isReadOnly` for Qobuz-imported playlists; `notSynced: true` marks local-only tracks kept on a synced playlist.
- Hybrid sync preserves interleaved local-only positions and matched `local:...` track IDs; Qobuz logout / remote deletion demotes to local instead of wiping items.
- Linking/unlinking requires a non-readonly playlist and a positive `qobuz_id`.

### 1.3 UI (web)

- **Playlists** route `/playlists` with a 4-album grid (`mosaicArtworkUrls`), matching Albums PageHeader; muted "New Playlist" button until hover.
- **PlaylistView**: hero, reordering (move up/down arrows removed; drag + instant move/remove buttons), `Sync to Qobuz` pill toggle with confirm dialog, generic `Duplicate` modal, quiet `CloudOff` badge on `notSynced` rows, `Cloud` indicator on Qobuz tracks.
- **Add to Playlist** context action on track rows (the `ListMusic` icon is reserved for playlists; `ListOrdered` is used for Queue everywhere).
- **Recommended Songs** drawer: scope `All | Local | Qobuz` (smart default: Local for local playlists, Qobuz for Qobuz playlists), Refresh, stays mounted while refreshing to avoid page jump; softly demotes artists/albums already in the playlist; one track per artist.
- Playback of a playlist uses the existing album/queue playback path (`start_index` etc.).
- Automatic playlist naming was **removed**.

**Mobile status: [x] done** (`14715cc` models/client/SSE, `cbc661c` UI).

- `lib/core/api/models.dart`: `PlaylistSummary`/`PlaylistItem`/`PlaylistDetail` (flat wire, `copyWith`), `PlaylistsResponse`, `PlaylistAddTracksResponse`, `PlaylistSuggestionsResponse`, `PlaylistsUpdatedEvent`, `PlaylistTrackInput.fromTrack` (`durationSec` rounded to the server's `i32`), `PlaylistQueueSource`, `Track.isrc`.
- `lib/core/api/tacet_client.dart`: all 11 endpoints (ids percent-encoded, `syncToQobuz`/`tracks` omitted when unset, `exclude` comma-joined, `toPosition` 0-based as the server expects; GETs served stale-while-revalidate). `TacetSessionState.playlistsRevision` bumps on `playlists.updated` and evicts the `/api/v1/playlists` cache prefix.
- `PlaylistsScreen`: grid (`PlaylistArtwork` 2×2 mosaic / single cover / glass placeholder), All/Local/Qobuz pill when Qobuz playlists exist, Sync-Qobuz when connected, New Playlist, per-filter empty states. Route `/playlists` is a shell branch; sidebar entry after Songs.
- `PlaylistDetailScreen` (`/playlists/:id`): hero with Play / Play Next / Add to queue / Duplicate (modal with optional "Sync to Qobuz"), inline `Sync this playlist to Qobuz?` / `Remove from Qobuz & keep locally?` confirm, `Synced from Qobuz (read-only)` pill, rename/description form, inline `Delete?` confirm, move up/down + remove with optimistic update and rollback, `CloudOff` on `notSynced` rows and `Cloud` on Qobuz tracks.
- `AddToPlaylistDialog` behind "Add to Playlist" in `TrackOverflowMenu`; toasts reproduce web's wording and precedence (`Saved to Playlist`, `Playlist Created`, `Already in Playlist`, `Added to Playlist` with "n already there, m local only").
- Recommended Songs: All/Local/Qobuz pill (default Local for local playlists, Qobuz for Qobuz playlists), Refresh excludes the shown ids (capped at 60, resets when exhausted), add-suggested with `allowDuplicates: false`.
- Differences: Flutter has no drag-reorder; the web's instant up/down buttons are the mobile affordance. The Recommended Songs section is inline (no drawer) to match the other mobile detail screens. Mutation responses are written into the SWR cache via `SwrCache.put` (web's `setQueryData`).
- **Cross-check against `1bc54fc`** (later pass): suggestions request `limit: 12` (web's `PlaylistView.tsx`); the scope pill and the Qobuz default are gated on `qobuzConnected` (web forces `local` otherwise); the Recommended Songs empty/loading/error copy is web's verbatim, scoped per current mode ("No more local matches…", "No more Qobuz matches…", "No more recommendations in this batch…"), and Refresh re-requests the current query (web's react-query `refetch`) — needed after a failed load, since Riverpod 3 retries with backoff before surfacing the error; hero eyebrow `Playlist` / `Qobuz Playlist` / `Qobuz Playlist · Read-only`; Play / Play Next / Add to queue are enabled on `playableCount` (web), unavailable rows show the `Unavailable` badge, don't play, and have no row actions; the `Sync` / `Remove from Qobuz` / `Delete?` confirms use web's `Yes`; Duplicate modal clamps the name to 160 chars including ` (Copy)`, shows "N tracks", defaults sync on for a Qobuz-source playlist when connected, and is disabled on a blank name; `AddToPlaylistDialog` takes `title` / `defaultName` / `onDone` like web's `AddToPlaylistContext` (heading "Add to Playlist", "N tracks selected", "Existing Playlists", "Loading playlists…"), and the Playlists screen opens the created playlist; the grid header count is the filtered count via `formatCount`, shown whenever not loading (web does the same, including on error); editable rows keep the `TrackOverflowMenu` (Play Next / Append to Queue / Song Radio / Add to Playlist / Go to…) alongside move/remove; empty playlist copy is web's.
- Tests: `test/core/api/playlists_client_test.dart`, `test/core/state/playlists_session_test.dart`, `test/features/playlists/playlist_mutations_test.dart`, `test/features/playlists/playlist_screens_test.dart`.

---

## 2. Recommendations: sonic analysis removed, `tacet-rec` 0.8.4 default-on

### 2.1 Removal of Sonic (v0.15.0, `06c0039`)
- Deleted `src/sonic/*`, `track_sonic*` tables (migration v7), the `/similar-sonic` endpoints, `GET /api/v1/library/sonic`, `POST /api/v1/library/sonic/run`, the `sonic.status` SSE event, the Settings card, and `SimilarMode.sonic`.
- OpenAPI paths removed: `/api/v1/tracks/{id}/similar-sonic`, `/api/v1/albums/{id}/similar-sonic`, `/api/v1/artists/similar-sonic`.
- `SimilarMode` is now `"personalized" | "smart" | "qobuz"`.
- Without Qobuz and without a loaded model, Similar shelves return empty; Radio still builds from local metadata.

**Mobile status: [x] done ** — removed `SimilarMode.sonic`, `SonicStatus`, `SnapshotEvent.sonic`, `onSonicStatus`/`sonic.status`, `runSonic`/`getSonicStatus`, and all Settings copy. `SimilarMode.tryFromJson('sonic')` returns null. Tests: `tacet_client_test.dart`, `recommendations_settings_section_test.dart`.

### 2.2 Model defaults, bundles, and status
- `tacet-rec` upgraded to **0.8.4** (decoupled entity-folding basis; `audio_features` API removed). Bundle dirs are `0.8.4-{mini,lite,full}`.
- **Enabled by default** (`a13d678`); stored explicit opt-out (`"false"`/`"0"`) is honored.
- Default **Mini** bundle (~527 MB) is baked into the Docker image; Lite (~1.0 GB) / Full (~3.2 GB) are opt-in under Developer/Debug mode via `PUT /api/v1/recommendations/config { enabled?, variant }`.
- `GET /api/v1/recommendations/status` (also SSE `recommendations.status` and in the initial snapshot):

```ts
RecommendStatus {
  enabled, variant: "mini"|"lite"|"full", approxSizeMb, bundleReady, loaded, loading,
  downloading, hasVibe, hasAcarec, modelVersion?, downloadProgress?, lastError?,
  tasteProfile?: { itemCount, clusters: { weight, itemCount, topGenres[] }[] }
}
```

- Taste profile now rebuilds whenever `(catalog_generation, model_version)` changes (`refresh_taste_profile_if_stale`), so it tracks per-cluster counts/weights live.

### 2.3 Settings → Recommendations UI (web)
- Toggle moved into the card header; the **taste profile is the card body**, rendered as one row per discovered cluster (largest first): proportional weight bar, that cluster's genres, match count. Headline: "Your taste spans N styles · M matched items".
- Debug-only model-size selector sits directly under the header.
- Value-prop line shown as fallback when off / loading / no matches.

**Mobile status: [x] done** — `recommendations_settings_section.dart` rewritten to match web: toggle in header, Developer-Mode-only model-size selector directly under the header (wraps on narrow phones; switching size never flips the toggle on), taste profile as weighted-interest rows (sorted by weight, normalized %, deduped genres, "Mixed styles"), value-prop fallback, Retry on model error, MB/file download progress. The card also ports web's `useRecommendationsStatus`: when the session snapshot carries no status it fetches `GET /recommendations/status` itself, and the toggle is disabled while that is in flight (`disabled={recBusy || recQuery.isLoading}`). Pure helpers `formatRecommendSummarySubtitle` / `buildTasteInterests` are exported and unit-tested; widget tests in `recommendations_settings_section_test.dart`.

### 2.4 Cross-surface normalization (`282861c`)
- One shared scoring path (`score_local_index`) for Similar shelves, Discover rerank, Radio rescore, and playlist suggestions; real artist MBID passed in fallback.
- Shared dedup/identity module (`recommend/dedup.rs`): one conservative `strip_edition_suffix` title normalizer (reissues merge; live/remix stay distinct — note: shelves no longer collapse `(Live)` variants; Radio now merges edition reissues), and shared `artist_spacing_key` that collapses ensemble credits (Trio/Quartet/Orchestra/…).
- Suggested Albums exclude alternate editions and ensemble-credit variants of the seed album.

### 2.5 Unified responses
```ts
UnifiedAlbumsResponse  { items: Album[],               signals?, availableModes?: SimilarMode[] }
UnifiedArtistsResponse { items: UnifiedArtistItem[],   signals?, availableModes? }
UnifiedTracksResponse  { items: UnifiedTrackItem[],    signals?, availableModes? }
```
`availableModes` drives the Developer-mode `SimilarModeSelect` (hidden unless debug mode and >1 mode).

**Mobile status: [x] done** — `SimilarModeSelect` is driven by server `availableModes` (hidden when ≤1 mode, falling back to `["smart"]` like web) with Personalized / Smart / Qobuz labels, shown only in Developer Mode. Album, Artist and the queue's Suggested tab share web's `useSimilarQuery` model: `defaultSimilarModeProvider` ports `useDefaultSimilarMode` (`loaded && clusters > 0 ? personalized : smart`, else `personalized` before any status), the selection is a Developer-Mode-only override (scoped to the track in the queue tab), a remembered server clamp, or the default; requests run under the selection and `availableModes` clamps the effective mode (`clampSimilarMode`). The artist page runs its Suggested Artists query separately from the detail query (keyed by mode, Qobuz-id gated like `readyForUnifiedSimilar`, inline Qobuz similar artists only as the blended-mode warm-up fallback); the queue's Suggested tab queries `limit: 20` and falls back to a Radio *preview* (`limit: 25`) only in blended modes, with web's loading/empty copy. Tests: `default_similar_mode_test.dart`, `similar_mode_select_test.dart`, `artist_detail_screen_test.dart`, `queue_related_tab_test.dart`.

---

## 3. Radio

- **"Similar" → "Suggested"** everywhere user-facing (Queue tab, Album page, Artist page); radio actions labeled by seed kind: **Song / Album / Artist Radio** (tooltips "Start Song Radio", aria-labels "Start Song Radio from X").
- **Suggested Albums / Artists Radio** (`fab26f2`): `candidateAlbumIds` / `candidateArtistIds` optional on the radio request (mutually exclusive, capped at `MAX_SHELF_SEEDS`); a new shelf source gathers playable tracks from the displayed suggested albums or top/local tracks from suggested artists, reranks against the seed + taste profile, sequences ≤25 tracks. Compact icon-only radio buttons next to the Suggested headers.
- Qobuz artist IDs resolved locally in shelf radio; API candidate lists capped.
- Radio engine is `tacet-rec` + local metadata fallback + Qobuz `/radio/*` (→ `/dynamic/suggest` only when sparse); ListenBrains removed earlier, Sonic source removed now.
- Per-artist repeat penalty and ensemble-normalized spacing keys for broader early variety.

**Mobile status: [x] done** — `startRadio` accepts `candidateAlbumIds`/`candidateArtistIds` (capped at 24, omitted when empty) plus a `keySuffix` so shelf-scoped stations spin independently (`album:<id>:suggested`). `radioKindLabel` → Song/Album/Artist Radio; default icon-button tooltips read "Start <Kind> Radio from <seed>" and the overflow menu reads "Start Song Radio". Toasts follow web's `App.tsx`: the title is the server's `seedLabel` when present, else `<Kind> Started`; the detail is `<Kind> Radio · N tracks`. Suggested Albums/Artists headers have a `TacetRadioIconButton` seeded from the displayed shelf (`qobuz:<id>` or name for artists); the button returns nothing for an empty seed. Radio actions and Signal Path are hidden in the player bar / now-playing sheet while `trackId == ''` (external playback). Queue surfaces use `LucideIcons.listOrdered` and the Queue tab reads **Suggested**. Tests: `tacet_client_test.dart`, `zone_selection_test.dart` (session loading key + forwarding), `tacet_radio_button_test.dart`, `artist_detail_screen_test.dart` (local-only artist regression).

---

## 4. External (UPnP/OpenHome/LinkPlay) playback sync — v0.14.0

Server-side robustness; mostly transparent to clients, but with two client-visible additions.

- `ZoneSnapshot.currentTrack` now reflects **external playback** (Spotify Connect / AirPlay / Bluetooth / renderer-native queue) via `external_track`, with `currentItemId: ""`. Native-queue auto-advance on LinkPlay/WiiM is recognized so history stays on Tacet's Track.
- External takeovers with empty `TrackURI` are detected; position resets on first takeover; `position_updated_at` re-anchors on `!Playing → Playing` and buffering→playing at 0:00.
- Polling at 2 s during `TRANSITIONING` and for 8 s after a command; stale pre-seek positions (>3 s off) ignored for 2 s after seek.
- **`GET /api/v1/zones/{zoneId}/external-art`**: proxies self-signed LAN HTTPS cover art (e.g. WiiM `lmp_cover_*.jpeg`), pinned to the renderer IP, per-zone cached, with size + magic-byte checks.
- LinkPlay: targets the named `tacet` queue; `insert_queue_at` via `AppendTracksInQueueEx` so Play Next works natively; `native_queue_dirty` reloads Tacet's authoritative queue after a failed sync.
- Fixed off-by-one in native radio tail sync (`remove_queue_range`) that restarted the current track.

**Mobile status: [x] done (client scope)** — investigation showed the web client has no `external-art` code: for LAN-HTTPS renderer art the **server** rewrites `artwork_url` to a relative `/api/v1/zones/{id}/external-art?v=…` path. Mobile's `TacetClient.resolveUrl` already resolves server-relative paths and `resolveArtworkUrl` leaves the proxy path untouched (no width bucket); both now covered by tests. Queue highlighting already treats an empty `currentItemId` as "no current item" (index -1), same as web. The one real divergence was the playback-clock key: web's `||` treats the server's `currentItemId: ""` for external tracks as absent, while Dart's `??` returned `""`, so successive external tracks shared one key. `playbackTrackKey(ZoneSnapshot)` now ports web's `usePlaybackClock` precedence: non-empty `currentItemId` → track id → `title\0artist\0album` → `idx:n`. Transport commands are forwarded to the server like web (no client gating). Tests: `playback_clock_test.dart` (+5), `tacet_client_test.dart`.

---

## 5. Library / metadata

- `added_at` for newly added files is now the **scan time**, not filesystem mtime, so copied/moved folders surface at the top of Recently Added (`864640e`).
- Qobuz matching: bracketed edition suffixes and ensemble variants normalized when matching local albums to Qobuz; unified album/artist matcher with shared cached IDs (`cf22d01`, `006fb4f`, `39b0689`).
- `Track.isrc` added to `PlaylistTrackInput` (and tracks); ISRC fallback in Qobuz resolution.

**Mobile status: [x] done (server-side)** — `Album.addedAt` exists and Recently Added is ordered by the server, so the scan-time change needs no client work. `Track.isrc` is parsed and `PlaylistTrackInput.fromTrack` carries it (§1). Matcher normalization is server-only.

---

## 6. Settings

- Recommendations card rewritten (§2.3).
- Sonic / Library Intelligence controls removed.
- `SimilarModeSelect` options: Personalized / Smart / Qobuz (no Sonic).

**Mobile status: [x] done** — Sonic removal (`821a42a`, §2.1), Recommendations card rewrite (§2.3), and `SimilarModeSelect` options (§2.5) are all in place.

---

## 7. Web/desktop UI polish (mostly N/A for Flutter)

| Change | Mobile relevance |
|---|---|
| Circular icon-only secondary actions (Play Next → Add to Queue → Radio → Library) with Play as the only pill; consistent order across heroes, cards, track rows (`ac2a87c`) | **Ported** (visual QA pass): album hero is Play → Play Next → Add to Queue → Radio → Add to Playlist → Library as 36px `TacetIconButton.subtle` circles in web's order, with web's aria-labels; playlist hero is Play → Play Next → Add to Queue → Duplicate → Sync (Cloud when synced / CloudOff when local) → Edit → Delete, with the inline Sync/`Delete?` confirms taking the circle's place; the artist hero is a Radio circle (`TacetRadioButton.circle`). Dialog, settings and page-header CTAs ("New Playlist") stay labelled, as on web. |
| UltraBlur ambient backdrop spanning the whole window under a `bg-black/30` + `border-r border-white/[0.07]` sidebar; the album route feeds the global backdrop via `onAmbientArt` and clears it on leaving (`App.tsx`, `Sidebar.tsx`, `AmbientBackdrop`) | **Ported** (visual QA pass): `TacetSidebar` is `TacetColors.sidebarBg` (`bg-black/30`) + `borderSubtle` over `TacetShell`'s single `AmbientBackdrop`; album and artist pages claim `ambientArtworkOverrideProvider` while showing (`AmbientArtworkClaim` mixin) and release when popped or hidden in an inactive navigation branch, so the sidebar always shares the visible page's palette. The pages keep their own opaque backdrop (`adca37c`, iOS push/pop bleed), so stage and sidebar render the same palette from two backdrop instances rather than one continuous gradient. |
| Hero eyebrows: playlist `Playlist` / `Qobuz Playlist`, artist `Artist`, album `album.genre \|\| "Album"` — 11px semibold uppercase (`ArtistHero.tsx`, `AlbumHero.tsx`, `PlaylistView.tsx`) | **Done**: playlist heroes already had it; the visual QA pass added the artist `Artist` eyebrow and the album `Album` fallback (genre shown uppercased when present). |
| Radix `Tip` tooltips + confirmation toasts for Play Next / Add to Queue / Added–Removed from Library (`3779504`, `c74731e`) | **Open**: mobile's `TrackOverflowMenu`/album hero queue actions are silent (no "Playing Next" / "Added to Queue" toast). `TacetToaster` exists; wiring is small but out of the v0.15.1 scope above. |
| Track-row library `+` becomes a removable emerald checkmark when saved; optimistic with spinner (`92dd996`) | **Open**: mobile track rows have no per-track saved indicator; library add is album-level via the hero. |
| Search: Start Radio on `TopResultCard` + `TrackResultRow`; action order Play → Play Next → Add to Queue → Radio (`60d659a`) | **Done** for track rows: `SearchTrackRow` has an inline `TacetRadioIconButton` ("Start Song Radio from <title>"); **open** for `TopResultCard` (no radio / Play Next yet). Other actions stay in the overflow menu on mobile. |
| Mobile web polish (`11ad22a`): hide per-track checkmarks on `<sm` when whole album is in library; hide duration on `<sm` in search rows; hide label in hero on `<sm` | **Done** (`cc1d60f`, `fc76f56`): `TacetBreakpoints.isSmUp` (Tailwind `sm` = 640px) gates the search-row duration, the hero label and — matching the pre-existing `hidden sm:` gates in web's `AlbumTracklist` (`a9609d5`) — the durations on album, artist-popular and Songs rows (`isTablet` for Songs, as on web). Per-track checkmarks are not rendered by the mobile `AlbumTrackRow`, so that rule needs no port. |
| Mobile navigation: 6-item bottom nav with Playlists at position 4 (`Sidebar.tsx`) | **Done** (`fc76f56`): `MobileBottomNav` adds Playlists in web's order; `responsive_shell_test` asserts it. |
| Queue icon standardized to `ListOrdered`; `ListMusic` reserved for playlists (`d4c1d49`) | **Done** (`43bb1cc`): queue surfaces use `LucideIcons.listOrdered`. |
| Device picker: protocol badge + IP removed; model name in secondary line (`dd261bd`) | **Done**: `ZonePickerSheet` rows show `model` else the renderer kind ("OpenHome" / `UPNP`), never the protocol badge or host. |
| Album art in desktop player bar navigates to album (`76a017f`) | **Done (mobile idiom)**: the mini player opens the now-playing sheet, whose artwork navigates to the album when `albumId` is set. |
| Tauri titlebar drag/maximize, drag cursor (`75b4ad3`, `fcdd0fa`, `3440448`, `08d2f74`) | N/A |
| Test coverage pushes (`5a1f430`, `0b10cef`, `1f96011`) | N/A |

---

## 8. Suggested mobile work order

1. ~~**Remove Sonic** from mobile~~ — **done**.
2. ~~**Recommendations Settings parity**~~ — **done**.
3. ~~**Radio wording + Suggested radio**~~ — **done**. — §3
4. ~~**External playback**~~ — **done** (client scope; see §4).
5. ~~**Playlists**~~ — **done** (`14715cc`, `cbc661c`; see §1).
6. ~~**Mobile-web layout polish**~~ — **done** (`cc1d60f`, `fc76f56`; see §7).

---

## 9. Cross-check against `1bc54fc`

A second pass compared every surface above with the web source at `1bc54fc` and fixed the verified deltas in themed commits: `43bb1cc` (radio toasts/labels, radio hidden during external playback, queue icon + "Suggested", clock key includes album), `fc76f56` (`sm` duration gates, Playlists in the bottom nav), `8355fbf` (playlists, see §1.3), `28bb05d` (similar-mode selection, see §2.5). Claims that did not hold against the source were left alone.

Still open, by choice (small, non-blocking, or where web itself has no branch):

- `TopResultCard` radio / Play Next; queue confirmation toasts ("Playing Next" / "Added to Queue"); per-track saved checkmark; `hasPlayable` transport gating (web `TransportControls.tsx`) — see §7.
- The Playlists header count shows `0` next to the load error and the Add-to-Playlist dialog says "No playlists yet" after a failed fetch — both exactly as web does at `1bc54fc`.
- Songs uses web's `md` breakpoint where the mobile shell uses `isTablet` (768px); treated as equivalent.
