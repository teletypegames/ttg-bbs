# frozen_string_literal: true

require 'test_helper'
require 'ui/line'

class LineTest < Minitest::Test
  # A board domain with a leaderboard and replays of its own.
  Bbs = Struct.new(:leaderboard, :replays)

  # The lists in memory.
  class Lists
    attr_reader :records

    def initialize = @records = []
    def mint(_caller) = 'abcdefabcdef0123'
    def hello(token) = token == '0123456789abcdef' ? 'Ada Lovelace' : :unknown_token
    def pair(_token) = 'K7P2QX'

    def record(**fields)
      @records << fields
      1
    end

    def top(_mode, _map = nil, limit: 10)
      [LeaderboardService::Row.new(rank: 1, name: 'Ada Lovelace', account: true, score: 900, delivered: 40)].first(limit)
    end
  end

  # A rule book that knows one replay.
  class Replays
    def level(_mode, _n) = 'ab' * 28

    def verify(mode, map, end_frame, flips)
      return { 'ok' => false } unless [mode, map.to_i, end_frame.to_i, flips] == ['endless', 3, 1200, '780000']

      { 'ok' => true, 'score' => 150, 'delivered' => 9, 'frame' => 1200 }
    end
  end

  def talk(*lines)
    session = FakeLine.new(lines)
    @lists  = Lists.new
    UI::Line.new(session, Bbs.new(@lists, Replays.new)).run
    session.answers
  end

  def test_a_new_game_gets_a_token_and_a_known_one_its_account
    assert_equal ['WJ1 READY', 'OK abcdefabcdef0123 -', 'OK 0123456789abcdef Ada_Lovelace', 'BYE'],
                 talk('HELLO -', 'HELLO 0123456789abcdef', 'BYE')
  end

  def test_a_score_counts_after_its_replay
    answers = talk('HELLO -', 'SUBMIT ENDLESS 3 ABC 1200 780000', 'SUBMIT ENDLESS 3 ABC 1201 780000')
    assert_equal ['SCORE 150 1', 'ERR REPLAY'], answers[2..]
    assert_equal 'ABC', @lists.records.first[:initials]
  end

  def test_initials_that_are_not_three_letters_are_refused
    answers = talk('HELLO -', "SUBMIT ENDLESS 3 \xC1BC 1200 780000".b, 'SUBMIT ENDLESS 3 AB 1200 780000')
    assert_equal ['ERR BAD_SCORE', 'ERR BAD_SCORE'], answers[2..]
    assert_empty @lists.records
  end

  def test_nothing_before_hello
    assert_equal ['ERR HELLO_FIRST', 'ERR HELLO_FIRST'], talk('SUBMIT ENDLESS 3 ABC 1200 780000', 'PAIR')[1..]
  end

  def test_daily_top_and_pair
    answers = talk('HELLO -', 'DAILY', 'TOP ENDLESS', 'PAIR', 'WHAT')
    assert_equal "DAILY #{Day.number} #{'ab' * 28}", answers[2]
    assert_equal ['TOP 1', '1 900 Ada_Lovelace', 'PAIR K7P2QX', 'ERR COMMAND'], answers[3..]
  end

  def test_an_old_day_is_closed
    assert_equal 'ERR CLOSED', talk('HELLO -', "SUBMIT DAILY #{Day.number - 5} ABC 10 -")[2]
  end
end
