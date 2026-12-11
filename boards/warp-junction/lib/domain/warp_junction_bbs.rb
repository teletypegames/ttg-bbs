# frozen_string_literal: true

# The board itself, whatever calls it: the lists of Warp Junction for people
# on both faces, and the game's own line (UI::Line) for the Commodore 64
# that plays it. Its settings are WARP_JUNCTION_BBS_*.
class WarpJunctionBBS
  include Rubbs::Common::Board::Domain

  setting :wj, '/usr/local/bin/wj'

  service(:leaderboard) { LeaderboardService.new }
  service(:replays) { ReplayService.new(wj) }

  # What is wrong with the board, for its health probe: the tool missing.
  def health = super + (replays.available? ? [] : ["the wj tool is not at #{wj}"])
end
