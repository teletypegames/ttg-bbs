# frozen_string_literal: true

require_relative 'test_helper'
require 'tmpdir'

class WarpJunctionTest < Minitest::Test
  Actor = Rubbs::Common::Central::Actor

  def setup
    @dir   = Dir.mktmpdir
    @db    = Rubbs::Common::Storage::Database.open(File.join(@dir, 'wj.sqlite3'), TTG::WarpJunction::MIGRATIONS)
    @store = TTG::WarpJunction::Store.new(@db)
  end

  def teardown = FileUtils.remove_entry(@dir)

  def token = @store.mint('1.2.3.4')[:token]

  def score(tok, points, initials: 'ABC', mode: 'endless', map: 3)
    @store.record(
      token:      tok,
      mode:       mode,
      map:        map,
      initials:   initials,
      score:      points,
      delivered:  9,
      frame:      999,
      caller_key: '1.2.3.4'
    )
  end

  def test_a_game_gets_a_token_and_a_line_only_a_few
    assert_match(/\A\h{16}\z/, token)
    4.times { token }
    assert_equal :limited, @store.mint('1.2.3.4')
    assert_equal({ name: nil }, @store.hello(@store.mint('5.6.7.8')[:token]))
    assert_equal :unknown_token, @store.hello('0123456789abcdef')
  end

  def test_the_list_keeps_the_best_game_of_each_player
    a = token
    b = token
    assert_equal({ rank: 1 }, score(a, 100))
    assert_equal({ rank: 2 }, score(b, 50, initials: 'XYZ'))
    score(a, 30)
    score(b, 300, initials: 'XYZ', map: 7)
    rows = @store.top('endless')[:rows]
    assert_equal([%w[XYZ 300], %w[ABC 100]], rows.map { |r| [r[:name], r[:score].to_s] })
    assert_equal 1, @store.top('endless', 3)[:rows].first[:rank]
  end

  def test_every_player_has_a_place_however_many_games_were_played
    keen = token
    2100.times { |number| @db[:wj_scores].insert(row(keen, 500 + number)) }
    late = token
    @db[:wj_scores].insert(row(late, 100))
    assert_equal({ rank: 2 }, score(late, 200, initials: 'LAT'))
    assert_equal([2599, 200], @store.top('endless')[:rows].map { |r| r[:score] })
  end

  def row(tok, points)
    {
      created_at: '2026-01-01T00:00:00Z',
      mode:       'endless',
      map:        3,
      initials:   'KEE',
      score:      points,
      delivered:  1,
      frame:      1,
      token_hash: Digest::SHA256.hexdigest(tok),
      caller_key: 'x'
    }
  end

  def test_bad_scores_are_refused
    assert_equal :bad_score, score(token, 10, initials: 'ab')
    assert_equal :bad_score, score(token, 10, mode: 'campaign')
    assert_equal :unknown_token, score('0123456789abcdef', 10)
  end

  def test_a_code_links_the_game_to_an_account
    tok  = token
    code = @store.pair(tok)[:code]
    assert_equal :login_needed, @store.redeem(Actor.guest('x'), code)
    assert_equal :unknown_code, @store.redeem(Actor.new(id: 7, name: 'Ada'), 'NOPE12')
    assert_equal :ok, @store.redeem(Actor.new(id: 7, name: 'Ada'), code.downcase)
    assert_equal({ name: 'Ada' }, @store.hello(tok))
    score(tok, 40)
    assert_equal([['Ada', true]], @store.top('endless')[:rows].map { |r| [r[:name], r[:account]] })
  end
end
