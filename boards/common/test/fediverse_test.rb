# frozen_string_literal: true

require_relative 'test_helper'
require 'rubbs/test'
require 'tmpdir'

class FediverseTest < Minitest::Test
  Actor = Rubbs::Common::Central::Actor

  def setup
    @dir   = Dir.mktmpdir
    @db    = open_db('fediverse', TTG::Fediverse::MIGRATIONS)
    @store = TTG::Fediverse::Store.new(@db)
    @ada   = Actor.new(id: 7, name: 'Ada')
  end

  def teardown = FileUtils.remove_entry(@dir)

  def open_db(name, migrations) = Rubbs::Common::Storage::Database.open(File.join(@dir, "#{name}.sqlite3"), migrations)

  def test_an_account_gets_an_address_of_its_own
    assert_equal({ handle: 'ada' }, @store.enable(@ada))
    assert_equal :handle_taken, @store.enable(Actor.new(id: 8, name: 'Bob'), handle: 'ada')
    assert_equal :bad_handle, @store.enable(Actor.new(id: 8, name: 'Bob'), handle: '!!!!' * 10)
    assert_equal({ handle: 'ada_l' }, @store.enable(@ada, handle: 'Ada L'))
    person = @store.me(@ada)[:person]
    assert_equal({ handle: 'ada_l', followers: 0, enabled: true, arcade: false }, person)
    assert_equal :ok, @store.disable(@ada)
    refute @store.me(@ada)[:person][:enabled]
  end

  def test_requests_wait_for_the_host_until_answered
    assert_equal :off, @store.ask(@ada, kind: 'post', text: 'hi')
    @store.enable(@ada)
    assert_equal :empty, @store.ask(@ada, kind: 'post', text: '  ')
    assert_equal :bad_target, @store.ask(@ada, kind: 'follow', target: 'nobody')
    post = @store.ask(@ada, kind: 'post', text: 'Hello fediverse', visibility: 'nonsense')[:id]
    follow = @store.ask(@ada, kind: 'follow', target: '@Bob@Mastodon.Social')[:id]
    pending = @store.pending
    assert_equal([{ account_id: 7, name: 'Ada', handle: 'ada', enabled: true }], pending[:people].map { |p|
      p.except(:updated_at)
    })
    assert_equal([%w[post public], ['follow', nil]], pending[:requests].map { |r| [r[:kind], r[:visibility]] })
    assert_equal 'bob@mastodon.social', pending[:requests].last[:target]
    @store.answer(post, result: 'ok')
    assert_equal([follow], @store.pending[:requests].map { |r| r[:id] })
    assert_equal([follow], @store.pending(after: post)[:requests].map { |r| r[:id] })
  end

  def test_posts_reach_an_account_once_and_are_answered
    assert_equal :unknown, @store.deliver(account_id: 7, object_uri: 'https://x/1', text: 'hi', author: 'bob@x')
    @store.enable(@ada)
    id = @store.deliver(account_id: 7, object_uri: 'https://x/1', text: 'hi', author: 'bob@x', kind: 'direct')[:id]
    assert_equal({ id: id }, @store.deliver(account_id: 7, object_uri: 'https://x/1', text: 'hi', author: 'bob@x'))
    assert_equal 1, @store.me(@ada)[:unread]
    assert_equal :ok, @store.read(@ada, id)
    assert_equal :unknown_post, @store.read(Actor.new(id: 8, name: 'Bob'), id)
    reply = @store.ask(@ada, kind: 'post', text: 'hi back', reply_to: id, visibility: 'direct')[:id]
    assert_equal 'https://x/1', @store.pending[:requests].find { |r| r[:id] == reply }[:target]
    assert_equal :unknown_post, @store.ask(@ada, kind: 'post', text: 'x', reply_to: 999)
    assert_equal({ count: 1 }, @store.withdraw('https://x/1'))
    assert_empty @store.inbox(@ada)[:posts]
  end

  def test_remote_text_reaches_the_account_without_control_characters
    @store.enable(@ada)
    remote = { author_name: "Bob\e[31m\nRed", url: "https://x/1\e[K" }
    @store.deliver(account_id: 7, object_uri: 'https://x/1', text: "hi\e[2J\e]0;owned\a", author: "bob@x\e[H", **remote)
    stored = { created_at: 'now', account_id: 7, kind: 'direct', author: "cy@y\e[2J", object_uri: 'https://y/2' }
    @db[:fedi_inbox].insert(stored.merge(text: "old\e[2J\u202Erow"))
    posts = @store.inbox(@ada)[:posts]
    posts.each do |post|
      post.values_at(:text, :author, :author_name, :url).each { |value| refute_match(/[\x00-\x09\x0B-\x1F\x7F\u202E]/, value) }
    end
    assert_equal(['old[2Jrow', 'hi[2J]0;owned'], posts.map { |post| post[:text] })
    assert_equal 'Bob[31m Red', @db[:fedi_inbox].where(object_uri: 'https://x/1').get(:author_name)
  end

  def test_the_host_keeps_follows_and_counts
    @store.enable(@ada)
    @store.follows(account_id: 7, follows: [{ 'handle' => 'bob@x', 'state' => 'accepted' }], followers: 3)
    assert_equal [{ handle: 'bob@x', state: 'accepted' }], @store.following(@ada)[:follows]
    assert_equal 3, @store.following(@ada)[:followers]
    @store.store_counts([{ 'path' => '/pixelia/art/1', 'likes' => 2, 'boosts' => 1, 'replies' => 0 }])
    assert_equal({ '/pixelia/art/1' => { likes: 2, boosts: 1, replies: 0 } }, @store.counts(['/pixelia/art/1', '/nope'])[:counts])
  end

  def test_events_are_told_only_of_accounts_that_said_yes
    badges = open_db('badges', Rubbs::Common::Badges::Service.database.last)
    events = TTG::Fediverse::Events.new(@db, { badges: badges })
    first = events.since(nil)
    assert_empty first[:events]
    badges[:badge_awards].insert(account_id: 7, badge: 'snowman', tier: '', name: 'Ada', board: 'ttg-gate', awarded_at: 100)
    badges[:badge_awards].insert(account_id: 8, badge: 'snowman', tier: '', name: 'Bob', board: 'ttg-gate', awarded_at: 101)
    assert_empty TTG::Fediverse::Events.new(@db, { badges: badges }).since(first[:after])[:events]
    @store.arcade(@ada, on: true)
    answer = TTG::Fediverse::Events.new(@db, { badges: badges }).since(first[:after])
    assert_equal(['Ada won the snowman badge on ttg-gate'], answer[:events].map { |e| "#{e[:name]} #{e[:text]}" })
    assert_equal [101, 2], answer[:after]['badges']
  end

  def test_a_backlog_of_events_comes_in_turns_and_none_is_lost
    badges = open_db('badges', Rubbs::Common::Badges::Service.database.last)
    hunt   = open_db('hunt', Rubbs::Common::Hunt::Service.database.last)
    @store.arcade(@ada, on: true)
    after = TTG::Fediverse::Events.new(@db, { badges: badges, hunt: hunt }).since(nil)[:after]
    40.times do |number|
      badges[:badge_awards].insert(account_id: 7, badge: "b#{number}", name: 'Ada', awarded_at: 100 + (number / 3))
    end
    20.times { |number| hunt[:hunt_finishes].insert(hunt_row(number, 105 + number)) }
    told = []
    3.times do
      answer = TTG::Fediverse::Events.new(@db, { badges: badges, hunt: hunt }).since(after)
      told.concat(answer[:events].map { |event| event[:key] })
      after = answer[:after].transform_keys(&:to_s)
    end
    assert_equal 60, told.size
    assert_equal 60, told.uniq.size
  end

  def hunt_row(number, at)
    { account_id: 7, name: 'Ada', hunt: "h#{number}", started_at: 1, finished_at: at, hints: 0, season: 1, ranked: 1 }
  end
end

class WallFediverseTest < Minitest::Test
  def setup
    @dir   = Dir.mktmpdir
    db     = Rubbs::Common::Storage::Database.open(File.join(@dir, 'wall.sqlite3'), TTG::Wall::MIGRATIONS)
    @store = TTG::Wall::Store.new(db)
  end

  def teardown = FileUtils.remove_entry(@dir)

  def test_a_fediverse_post_is_a_note_once_and_can_go
    ada = Rubbs::Common::Central::Actor.new(id: 7, name: 'Ada')
    own = @store.post(ada, board: 'teletype-bbs', text: 'hello')[:id]
    first = @store.fediverse(
      board:    'teletype-bbs',
      name:     '@bob@x.social',
      text:     'hi Ada',
      origin:   'https://x/1',
      reply_to: "wall:#{own}"
    )
    assert_equal first, @store.fediverse(board: 'teletype-bbs', name: '@bob@x.social', text: 'hi Ada', origin: 'https://x/1')
    second = @store.fediverse(board: 'teletype-bbs', name: '@cy@y', text: 'and me', origin: 'https://y/2', reply_to: 'https://x/1')
    notes = @store.recent(board: 'teletype-bbs')[:notes]
    assert_equal([nil, own, first[:id]], notes.map { |n| n[:reply_to] })
    assert_equal ['https://y/2', 'fediverse', 'https://x/1'], notes.last.values_at(:origin, :face, :reply_origin)
    assert_equal :ok, @store.fediverse_withdraw('https://x/1')
    assert_equal({ ids: [first[:id]] }, @store.hidden([own, first[:id], second[:id]]))
  end

  def test_notes_from_the_fediverse_leave_the_guests_hourly_quota_alone
    TTG::Wall::Store::GUESTS_HOURLY.times do |number|
      @store.fediverse(**note("https://x/#{number}", '2099-01-01T00:00:00Z'))
    end
    guest = Rubbs::Common::Central::Actor.guest('Joe', caller_key: 'line-1')
    assert_kind_of Integer, @store.post(guest, board: 'teletype-bbs', text: 'hello')[:id]
  end

  def test_a_note_from_the_fediverse_is_never_dated_in_the_future
    @store.fediverse(**note('https://x/1', '2099-01-01T00:00:00Z'))
    @store.fediverse(**note('https://x/2', 'yesterday-ish'))
    @store.fediverse(**note('https://x/3', '2026-01-02T03:04:05+02:00'))
    dates = @store.recent(board: 'teletype-bbs')[:notes].map { |note| note[:created_at] }
    assert(dates.first(2).all? { |date| date <= Time.now.utc.iso8601 })
    assert_equal '2026-01-02T01:04:05Z', dates.last
  end

  def note(origin, created_at) = { board: 'teletype-bbs', name: '@bob@x', text: 'hi', origin: origin, created_at: created_at }
end

class FediverseScreenTest < Minitest::Test
  def test_leaving_the_visibility_menu_sends_no_post
    ada     = Rubbs::Common::Auth::Identity.new(id: 7, name: 'Ada')
    session = Rubbs::Test::Session.new(keys: [*'Hi'.chars, :ctrl_s, :escape], identity: ada)
    screen  = TTG::Fediverse::Screen.new(session)
    asked   = []
    screen.define_singleton_method(:call) do |op, **fields|
      asked << [op, fields]
      nil
    end
    capture_io { screen.send(:write) }
    assert_empty asked
  end
end
