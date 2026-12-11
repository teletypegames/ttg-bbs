# Warp Junction BBS

The leaderboard of [Warp Junction](https://git.teletypegames.org/games/warp-junction), the hyperspace
traffic game of Teletype Games for the Commodore 64, as a telnet board of the Teletype Games BBS
network, powered by [rubbs](https://git.teletypegames.org/engines/rubbs).

It answers on one port:

- **people** on a **modern** terminal (ANSI: a desktop, windows, the mouse) or a **Commodore 64**
  (PETSCII, 40×25): the daily challenge's list, the endless shift's list of all time, and the form
  that links a game to the caller's account;
- **the game itself** on a C64 Ultimate: it names the protocol `WJ1` with telnet NEW-ENVIRON
  (`RUBBS_MACHINE`, rubbs' `machine` handlers) and gets its line (`lib/ui/line.rb`).

## The game's line (WJ1)

Every command is a line of ASCII words, every answer one line; `ERR <reason>` refuses.

| Command | Answer |
|---|---|
| `HELLO <token>` or `HELLO -` | `OK <token> <account or ->` (a new token for a game without one) |
| `DAILY` | `DAILY <day> <the map: 28 bytes as hex>` |
| `SUBMIT ENDLESS\|DAILY <map> <initials> <end frame> <flips as hex or ->` | `SCORE <score> <rank>` |
| `TOP ENDLESS` / `TOP DAILY [<day>]` | `TOP <n>`, then n lines `<rank> <score> <name>` |
| `PAIR` | `PAIR <code>`: typed in on the board, it links the game to an account |
| `BYE` | `BYE` |

A score counts only after the board played its replay through again with the game's own rule
book, `wj verify` of the game's `tools/wj` (built into the TTG BBS image at a pinned commit). Day 0
of the daily challenge is 2026-01-01 (UTC); a day takes scores until the end of the next.

The lists live on the network's Central (TTG Gate BBS, `TTG::WarpJunction` in ttg-common): the
games' tokens (only their SHA-256), the scores and the codes. Only this board writes there.

## Running

The board is `boards/warp-junction` of [TTG BBS](https://git.teletypegames.org/bbs/ttg-bbs) and runs
with the other boards in one container. From the repository root:

```bash
docker compose up --build                            # every board, this one on 2339
bin/board warp-junction                              # this board alone, on 2339 (boards.yml)
```

`WARP_JUNCTION_BBS_WJ` is where the `wj` tool is (default `/usr/local/bin/wj`); for a run outside
the image, build it from the game: `cd tools/wj && go build -o /usr/local/bin/wj .`.

## Tests

```bash
BOARDS=warp-junction bundle exec rake    # from the repository root
```
