# frozen_string_literal: true

require_relative '../test_helper'
require 'ttg/common'
require_relative '../../lib/ui/logo'
require_relative '../../lib/ui/arts'
require_relative '../../lib/ui/login'
require_relative '../../lib/ui/modern'
require_relative '../../lib/ui/petscii'

# The games room on both faces: a station for every door, its spots inside
# the room and apart from the other stations', a name and a screen for it.
class GamesRoomTest < Minitest::Test
  DOORS = %i[sermo c64 plus4 ra trivia fediverse].freeze
  SPOTS = { modern: %i[lamp glow count screen label], c64: %i[lamp count screen label] }.freeze

  def test_every_door_has_its_spots_inside_the_room
    SPOTS.each do |face, kinds|
      room = UI::Arts.load(face, 'games_room')
      DOORS.product(kinds).each do |door, kind|
        spot = room.hotspot(:"#{kind}_#{door}")
        assert spot.col + spot.width <= room.cols && spot.row < room.rows, "#{face} #{kind}_#{door} leaves the room"
      end
    end
  end

  def test_no_station_covers_another
    SPOTS.each do |face, kinds|
      room = UI::Arts.load(face, 'games_room')
      kinds.each do |kind|
        cells = DOORS.flat_map do |door|
          spot = room.hotspot(:"#{kind}_#{door}")
          (spot.col...(spot.col + spot.width)).map { |col| [col, spot.row] }
        end
        assert_equal cells.uniq.size, cells.size, "#{face}: two #{kind} spots overlap"
      end
    end
  end

  def test_every_door_has_a_name_and_a_screen
    assert_equal DOORS, UI::Modern::GamesRoom::SCREENS.keys
    assert_equal DOORS, UI::Petscii::Clubhouse::GamesRoom::SCREENS.keys
    assert_equal DOORS, UI::Petscii::Clubhouse::GamesRoom::LABELS.keys
    assert_equal TeletypeDoors::NAMES.size, DOORS.size
  end
end
