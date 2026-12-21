# frozen_string_literal: true

require 'rubbs'
require 'json'
require 'webrick'

module Web
  # The Exhibition read over HTTP, for teletypegames.org: JSON, read only,
  # on the inner network of the server (interstack), never on a public
  # port. It runs in the board's process beside the telnet line. A work goes
  # out as cells any renderer can draw: a character and two C64 colour
  # indexes (0-15) a cell, whatever kind the work is; a PETSCII work's
  # screen codes become the characters they look like and its reverse
  # cells swapped colours. A PETSCII work also carries its character set
  # (+upper+ or +lower+) and its screen codes (two hex digits a cell), for a
  # reader that draws real C64 glyphs. The picture is drawn by the reader,
  # never here.
  #
  #   GET /health          {"ok":true}
  #   GET /works[?limit=N] the works newest first, without their cells:
  #                        DEFAULT_LIMIT of them, at most MAX_LIMIT
  #   GET /works/ID        one work with its cells
  class Api
    DEFAULT_LIMIT = 50
    MAX_LIMIT     = 200

    def initialize(bbs, port:, host: '0.0.0.0')
      @exhibition = bbs.exhibition
      @server = WEBrick::HTTPServer.new(
        BindAddress: host,
        DoNotListen: true,
        Logger:      WEBrick::Log.new($stderr, WEBrick::Log::WARN),
        AccessLog:   []
      )
      @server.listeners << Rubbs::Common::Line::Listener.tcp(host, port)
      @server.mount_proc('/') { |req, res| serve(req, res) }
    end

    def start = Rubbs.background('web') { @server.start }

    def stop = @server.shutdown

    # A work as the API sends it: the summary, and with +cells+ its picture.
    def self.work(work, cells: false)
      summary = {
        id:         work.id,
        title:      work.title,
        author:     work.handle,
        created_at: work.created_at.utc.iso8601,
        face:       work.petscii? ? 'petscii' : 'ansi',
        cols:       CanvasModel::COLS,
        rows:       CanvasModel::ROWS
      }
      return summary unless cells

      summary.merge(work.petscii? ? petscii(work.petscii) : canvas(work.canvas))
    end

    def self.canvas(canvas)
      hash = canvas.to_h
      { border: 0, background: 0, chars: hash['chars'], fg: hash['fg'], bg: hash['bg'] }
    end

    def self.petscii(picture)
      rows = PetsciiModel::SIZE.times.map { |i| petscii_cell(picture, i) }.each_slice(PetsciiModel::COLS).to_a
      {
        border:     picture.border,
        background: picture.background,
        charset:    picture.charset.to_s,
        screen:     picture.to_h['screen']
      }.merge(petscii_rows(rows))
    end

    # The rows of PETSCII cells as the characters and the two colour rows.
    def self.petscii_rows(rows)
      {
        chars: rows.map { |row| row.map(&:first).join },
        fg:    rows.map { |row| row.map { |cell| cell[1].to_s(16) }.join },
        bg:    rows.map { |row| row.map { |cell| cell[2].to_s(16) }.join }
      }
    end

    # The cell +index+ of a PETSCII picture: [character, fg, bg], the
    # reverse bit as swapped colours.
    def self.petscii_cell(picture, index)
      code  = picture.screen[index]
      color = picture.colors[index]
      look  = PetsciiGlyphModel.look(code, picture.charset)
      code >= PetsciiModel::REVERSE ? [look, picture.background, color] : [look, color, picture.background]
    end

    private

    def serve(req, res)
      status, body = req.request_method == 'GET' ? route(req) : [405, { error: 'read only' }]
      res.status = status
      res['Content-Type'] = 'application/json; charset=utf-8'
      res.body = JSON.generate(body)
    rescue StandardError => e
      Rubbs.log('web', e)
      res.status = 500
      res.body = JSON.generate(error: 'internal error')
    end

    def route(req)
      case String.new(req.path, encoding: Encoding::UTF_8)
      when '/health' then [200, { ok: true }]
      when '/works'  then [200, { works: @exhibition.all.first(limit(req)).map { |w| Api.work(w) } }]
      when %r{\A/works/(\d{8}-\d{6}-\h{4})\z}
        work = @exhibition.find(Regexp.last_match(1))
        work ? [200, Api.work(work, cells: true)] : [404, { error: 'no such work' }]
      else [404, { error: 'not found' }]
      end
    end

    def limit(req)
      n = req.query['limit'].to_i
      n.positive? ? [n, MAX_LIMIT].min : DEFAULT_LIMIT
    end
  end
end
