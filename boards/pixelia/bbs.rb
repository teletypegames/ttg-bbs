# frozen_string_literal: true

require 'rubbs'
require 'ttg/common'
require_relative 'lib/domain'
require_relative 'lib/ui/modern'
require_relative 'lib/ui/petscii'
require_relative 'lib/ui/line'
require_relative 'lib/web/api'

# The PETSCII & ANSI art gallery of Teletype Games on a telnet line, two faces
# on one port: an ANSI terminal gets the modern desktop, a Commodore 64 the
# PETSCII screens. Both paint on one canvas. TTG Canvas 64 hangs its
# pictures on the Exhibition by itself on a line of its own (UI::Line, PX1),
# logged in with the call. Beside the telnet line, Web::Api serves the
# Exhibition to teletypegames.org.
board = Rubbs.board 'Pixelia BBS', PixeliaBBS do
  preset  TTG::PRESET
  central TTG::CENTRAL
  badges  TTG::Badges.load(__dir__)
  auth    login: :menu, terminal_login: true
  modern  UI::Modern::APP
  petscii UI::Petscii
  machine(UI::Line::PROTOCOL) { |session, bbs| UI::Line.new(session, bbs).run }
  goodbye color: UI::Petscii::PU
  on_session_end { |session, bbs| bbs.canvas.leave(session.session_id) }
  on_start { |bbs| bbs.api = Web::Api.new(bbs, port: bbs.http_port).tap(&:start) if bbs.http_port.positive? }
  on_drain { |bbs| bbs.api&.stop }
  on_stop { |bbs| bbs.api&.stop }
end

board.run! if Rubbs.main?(__FILE__)
