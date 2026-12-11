# frozen_string_literal: true

require 'rubbs'
require 'ttg/common'
require_relative 'lib/domain'
require_relative 'lib/ui/modern'
require_relative 'lib/ui/petscii'
require_relative 'lib/ui/line'

# Warp Junction BBS: the lists of the game for people, on a modern terminal
# and a Commodore 64, and the game's own line (WJ1) on the same port.
board = Rubbs.board 'Warp Junction BBS', WarpJunctionBBS do
  preset  TTG::PRESET
  central TTG::CENTRAL
  auth    login: :menu
  machine(UI::Line::PROTOCOL) { |session, bbs| UI::Line.new(session, bbs).run }
  modern  UI::Modern::APP
  petscii UI::Petscii
  goodbye 'Every score here was played through again by the game\'s own rules.'
end

board.run! if Rubbs.main?(__FILE__)
