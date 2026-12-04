# JSON contract fixtures

Captured from a live Tacet server and trimmed (a couple of zones / playlist
items) so they stay readable. `test/core/api/models_contract_test.dart`
parses them with the real models; refresh a fixture when the server adds a
field the app should start reading. **Sanitize before committing**: replace
account names, LAN addresses (use the 192.0.2.0/24 documentation range),
device UUIDs/hosts and absolute library paths with placeholders — the server
happily reports the real ones.

```sh
curl -sN --max-time 4 http://127.0.0.1:4320/api/v1/events | head -c 200000   # snapshot frame
curl -s http://127.0.0.1:4320/api/v1/playlists/<id>                          # playlist detail
```
