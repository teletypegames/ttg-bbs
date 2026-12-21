# frozen_string_literal: true

require 'test_helper'
require 'ui/line'

class LineTest < Minitest::Test
  include TmpDir

  Bbs = Struct.new(:exhibition)
  Canvas = Struct.new(:snapshot)

  # A machine line that plays +lines+ and keeps what the board wrote.
  class FakeLine
    attr_reader :identity

    def initialize(lines, identity)
      @lines    = lines.dup
      @identity = identity
    end

    def machine_line(**) = @lines.shift
    def write_raw(text) = (@written ||= +'') << text
    def answers = @written.to_s.split("\r\n")
    def caller_key = '192.0.2.1'
    def face = nil
  end

  def ada = Rubbs::Common::Auth::Identity.new(id: 7, name: 'Ada Lovelace', roles: [], source: :terminal)

  def exhibition
    @exhibition ||= ExhibitionService.new(WorkRepository.new(File.join(@dir, 'works')), canvas: Canvas.new(PetsciiModel.blank))
  end

  def talk(*lines, identity: ada)
    session = FakeLine.new(lines, identity)
    UI::Line.new(session, Bbs.new(exhibition)).run
    session.answers
  end

  def hex_lines(data) = data.unpack1('H*').scan(/.{1,#{UI::Line::HEX}}/o)

  def test_a_picture_is_hung_under_the_account
    logo    = tcv_fixture('ttg-logo')
    answers = talk("HANG #{logo.bytesize} The TTG logo", *hex_lines(logo), 'BYE')
    work    = exhibition.all.first
    assert_equal ['PX1 READY Ada_Lovelace', 'GO', "WORK #{work.id}", 'BYE'], answers
    assert_equal 'The TTG logo', work.title
    assert_equal 'Ada Lovelace', work.handle
    assert_predicate work, :petscii?
  end

  def test_a_guest_is_refused_before_the_data
    answers = talk('HANG 2016 Logo', identity: Rubbs::Common::Auth::Identity.guest)
    assert_equal ['PX1 READY -', 'ERR LOGIN'], answers
  end

  def test_the_cooldown_is_said_in_seconds
    logo = tcv_fixture('ttg-logo')
    talk("HANG #{logo.bytesize} One", *hex_lines(logo))
    answer = talk('HANG 2016 Two').last
    assert_match(/\AERR WAIT \d+\z/, answer)
  end

  def test_game_graphics_and_bad_lines_are_refused
    tiles = tcv_fixture('game-tiles')
    assert_equal 'ERR GAME_GRAPHICS', talk("HANG #{tiles.bytesize} Tiles", *hex_lines(tiles)).last
    assert_equal ['GO', 'ERR DATA'], talk('HANG 4 Bad', 'zz12').drop(1)
    assert_equal 'ERR SIZE', talk('HANG 99999 Big').last
    assert_equal 'ERR TITLE', talk('HANG 10').last
    assert_equal 'ERR COMMAND', talk('PUT').last
  end

  def test_a_broken_file_says_why
    assert_match(/\AERR BROKEN /, talk('HANG 4 Junk', '00112233').last)
  end
end
