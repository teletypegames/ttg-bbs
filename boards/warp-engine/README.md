# WarpEngine BBS

The file area of Teletype Games on a telnet line. The WarpEngine of
[teletypegames.org](https://teletypegames.org) keeps directories for machines
without a web browser on the archive's plain HTTP
(`http://archive.teletypegames.org`); this board lends them out: pick a directory,
pick a title, and take it home by ZMODEM or XMODEM. It is the telnet sibling of
[WE64](https://git.teletypegames.org/stores/we-c64), the store that runs on
the C64 itself.

It has two faces on one port, like every board of the network:

- a **modern** one for ANSI terminals: the directories and the titles in two-pane
  windows, and a download by **ZMODEM** (SyncTERM, NetRunner, Qodem, the web
  terminal of bbsweb start it by themselves), **XMODEM-1K** or **XMODEM**;
- a **Commodore 64** one in PETSCII, 40×25: numbered lists, a page a title, and
  a download by **XMODEM-1K** or **XMODEM**, the protocols a C64 terminal
  (CCGMS, Novaterm, UltimateTerm) knows. The caller starts the download in the
  terminal and names the file; it lands on the disk as a program.

The directories are the Commodore 64 one (`/C64`), the one of its disks (`/C64DISK`, `.d64` images)
and the Plus/4 one (`/PLUS4`), listed in `config/directories.yml`. Each has an `INDEX.TXT` in the Directory feed format of
the WarpEngine (`#SHELF 3`, `file|version|size|crc32|title|author|description|category|preview|tags`; the board reads the first seven fields and the tags, so a version 1 or 2 index reads too). The tags are the abbreviations of the title's named tags (`ORIG AI/H`); both faces show them on the title's page, as they are, since the board reads no JSON catalog for their labels.
A file goes out only when its size and CRC-32 match its index line.

XMODEM fills its last block up with SUB bytes, so the received file can be
longer by up to 127 (XMODEM) or 1023 (XMODEM-1K) bytes. A Commodore program
loads all the same. A `.d64` is a whole number of 128-byte blocks, so ZMODEM and plain XMODEM keep
its size; XMODEM-1K would pad it, so the board does not send a disk by it.

**Files > Brochures** (F3; `B` on the C64) shows the brochures of the bigger titles, the same texts as
their pages on teletypegames.org (`/brossure/NAME`), without the HTML: the site sends them as blocks
(`/api/v1/brochures/bbs`, `/api/v1/brochures/NAME/bbs`) and the board draws them. Each opens on a
cover: the title in block letters, a drawing and a sentence. The modern face has the sections on the
left and the page on the right; the C64 turns the pages one by one, then offers a menu of what there
is to choose from.

The drawings and the colours come from the site with the texts, as the block `look`: `logo` (the
words of the title), `gradient` (its five rows), `band` and `accent`, and two drawings 36 pixels wide,
`cover` (up to 8 rows) and `strip` (up to 5, under the pages). A letter is a colour
(`UI::PixelArt::COLORS`), a dot is clear. They are edited on the Brochure tab of the site's admin; both
faces draw from the same block, and a brochure without one gets plain colours and no drawings.

 Both send the title's file when a directory has it, and show the
player and the page on the web as QR codes. A title with a brochure opens it from its own page too
(**Brochure**, `B`).

**Files > The engine room wall** (`W` on the C64) is the board's wall, where callers write and
answer each other; **Files > Write to the sysops** (`F` on the C64) sends the sysops a message,
about the title picked in a directory. Both are ttg-common's (`TTG::Wall`, `TTG::Feedback`) and live
on TTG Gate BBS, the network's Central, asked on the `interstack` network
(`central TTG::CENTRAL`); `lib/content/wall.yml` and `lib/content/feedback.yml` say them the
board's way.

## Running

The board is `boards/warp-engine` of [TTG BBS](https://git.teletypegames.org/bbs/ttg-bbs) and runs
with the other boards in one container. From the repository root:

**Docker Compose** (every board, this one on 2329):

```bash
docker compose up --build
```

**Directly (Ruby 3.x):**

```bash
bundle install
bin/board warp-engine                                            # on 2329 (boards.yml)
cd boards/warp-engine && BBS_PORT=2329 bundle exec ruby bbs.rb   # or on its own
```

Then `telnet localhost 2329`. Every environment variable is in `env-example`
with its default; in Docker the root `compose.yaml` sets the ones that differ (a secret from
the stack's `.env`). Its only secret is `RUBBS_AUTH_SECRET`, the one every board shares.

| Variable | Default | |
|---|---|---|
| `WARP_ENGINE_BBS_ARCHIVE_URL` | `http://archive.teletypegames.org` | the archive's plain HTTP |
| `WARP_ENGINE_BBS_DIRECTORIES` | `config/directories.yml` | the directories and their folders |
| `WARP_ENGINE_BBS_SITE_URL` | `https://teletypegames.org` | the site the brochures are read from |
| `WARP_ENGINE_BBS_INDEX_TTL` | `300` | seconds a directory's `INDEX.TXT` and a brochure are kept |
| `WARP_ENGINE_BBS_DOWNLOAD_MAX` | `1048576` | the largest file sent, in bytes |
| `WARP_ENGINE_BBS_DB` | `data/warp-engine.sqlite3` | the board's SQLite database: the downloads that went through |
| `TTG_CENTRAL_URL` | `http://ttg-gate-bbs:8090` | the network's Central (TTG Gate BBS): feedback and the wall |
| `RUBBS_AUTH_SECRET` | — | the secret every board shares, for the Central (in `.env` on the server) |

The download log feeds the download count shown with each title. `data/` is a
volume. The log was `data/downloads.jsonl` (one JSON line a download) before
SQLite: on the first start a `downloads.jsonl` next to the database is imported
into the empty table in one transaction (a line that does not parse is skipped
and counted), then renamed to `downloads.jsonl.imported`; the log says how many
rows came over.

The archive is read through rubbs' `Rubbs::Common::Web::HTTP` (a deadline, a byte cap, the
board's User-Agent, public addresses only); a directory's index is kept in a
`Rubbs::Common::Storage::Cache` for `WARP_ENGINE_BBS_INDEX_TTL` seconds, so callers opening the
same directory at once share one request, and a dead archive gives the last index
it sent (Reload reads it anew with `Rubbs::Common::Storage::Cache#refresh`, which keeps the old one
when the archive fails). Its lines go through `Rubbs::Common::Text.clean` before they are
shown. The repository raises `Rubbs::Common::Web::HTTP::Error`; the catalog service logs it
and tells the face there is nothing (the rubbs error rule).

Every log line (the board's and rubbs') starts with `warp-engine-bbs:`
(rubbs' `Rubbs.log`, `log_tag`). In the container they are in `docker logs ttg-bbs`, with
`"board":"warp-engine-bbs"`.

## Project structure

```
bbs.rb                      entry point: Rubbs.board (rubbs 2.0 DSL)
config/directories.yml      the directories of the archive
lib/domain.rb               requires the domain in dependency order
lib/domain/
  migrations.rb             the schema of the database, one step per version
  model/download_model.rb   the downloads table (Rubbs::Common::Storage::Model) and the counts
  model/directory_model.rb  a directory: id, name, folder, about
  model/title_model.rb      a line of INDEX.TXT
  model/brochure_model.rb   a brochure in the site's list, with its files
  model/brochure_page_model.rb       a brochure read: sections and offers
  repository/brochure_repository.rb  the brochures from the site (cached)
  repository/directory_repository.rb config/directories.yml
  repository/archive_repository.rb   INDEX.TXT (cached) and the files, over HTTP
  repository/legacy_download_log.rb  the one-time import of data/downloads.jsonl
  service/catalog_service.rb         directories, titles, a checked fetch, the log
  service/brochure_service.rb        the brochures, and the one of a title
  warp_engine_bbs.rb        the composition root (WarpEngineBBS, a Rubbs::Common::Board::Domain)
lib/ui/
  wording.rb                why a download cannot go, both faces
  modern.rb                 UI::Modern::APP: commands, menus, help, desktop
  modern/helpers.rb         its helpers: open a directory, a download, a title's card
  modern/directories_window.rb  the directories window
  modern/titles_window.rb   a directory's titles window and its protocol buttons
  modern/brochures.rb       the brochures' helpers and windows
  petscii/brochures.rb      the brochures on the C64
  petscii/brochure_pages.rb the pages of one, full screens
  brochure_look.rb          the colours and drawings of a brochure, for both faces
  pixel_art.rb              a drawing of pixels as C64 cells or half blocks
  petscii.rb                UI::Petscii: the C64 face (a Rubbs::Petscii::Face)
```

## Tests

The domain (the download table and its legacy import, the archive with its
cache, the index lines, the checked fetch) has minitest tests under `test/`;
they need no network. CI runs them before a deploy. In `boards/warp-engine`:

```bash
bundle exec rake test            # all
bundle exec rake test archive    # the files whose name has the word
```

The downloads are rubbs' `Rubbs::Common::Files::Transfer` (`Rubbs::Common::Files::Zmodem` and `Rubbs::Common::Files::Xmodem`).

## License

MIT, see the repository's `LICENSE`.
