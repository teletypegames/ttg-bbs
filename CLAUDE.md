# CLAUDE.md

TTG BBS: every board of the network in one repository, `boards/<name>` each, run by
rubbs' `Rubbs::MultiRunner` (`bbs.rb`) in one container. README.md has the whole picture.
The board rules (DSL, faces, names) are the `ruby/rubbs` styleguide of the ttg
plugin (tools/ttg-marketplace); what follows is this repo's own.

- A board stays self-contained in its folder: `bbs.rb` (`board = Rubbs.board …` and
  `board.run! if Rubbs.main?(__FILE__)`), `lib/`, `test/`, `env-example`, `.rubocop.yml`,
  `README.md`. Boards may name their classes alike: each runs (and is tested) in its own process.
- A new board: its folder, an entry in `boards.yml` (port, max_sessions, memory), its port in
  `compose.yaml` (port and data mount), and on the server: `ALLOW_PORTS` of
  `/etc/ci-deploy/ttg-bbs.conf`, ufw, Kuma, the bbs-web and gate lists.
- `boards/common` is ttg-common (a gem by path): shared TTG parts only; general BBS machinery goes
  to rubbs (engines/rubbs). Its RDoc is 100% (CI).
- Before a push: `bundle exec rake`, `bundle exec rake rubocop` and `bundle exec rake types` (CI runs all three).
- ttg-common (`boards/common`) and impostor (`boards/impostor`) are typed in full: `sig/` mirrors `lib/`, Steep checks both
  at the strict level (root `Steepfile`); `steep/stubs` holds check-only declarations and is not shipped.
- A change in `boards/<name>` restarts only that board on deploy; a change of the core
  (Gemfile.lock, boards/common, bbs.rb, boards.yml, compose.yaml, Dockerfile, bin/) restarts all.
