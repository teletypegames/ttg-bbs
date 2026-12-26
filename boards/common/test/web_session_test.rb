# frozen_string_literal: true

require_relative 'test_helper'
require 'rubbs/test'
require 'tmpdir'

# The web sessions: opened with the account's password, a key for one board
# at a time, closed one by one or all at once, and gone with a banned
# account.
class WebSessionTest < Minitest::Test
  def setup
    Rubbs::Test.auth_secret
    @data     = Dir.mktmpdir('ttg-web-session')
    @accounts = Rubbs::Test.accounts
    @ada      = @accounts.register('Ada Lovelace', 'secret1')
    capture_io { central }
  end

  def teardown
    @server&.stop
    Rubbs.config.central = nil
    FileUtils.rm_rf(@data)
    Rubbs.config.auth_secrets = []
  end

  def central
    @server = Rubbs::Common::Central::Server.new(services: [TTG::WebSession::Service], accounts: @accounts, data: @data)
    Rubbs.config.central = Rubbs::Common::Central::Link.new(server: @server)
  end

  def ada = Rubbs::Common::Central::Actor.new(id: @ada.id, name: 'Ada Lovelace', caller_key: 'line:1')

  def call(op, actor = nil, **fields)
    capture_io { @answer = Rubbs.central(TTG::WebSession::Service).call(op, actor, **fields) }
    @answer
  end

  def open(password = 'secret1') = call(:open, name: 'ada lovelace', password: password, caller_key: 'web:1.2.3.4', agent: 'Test')

  def test_a_session_opens_with_the_password_and_names_the_account
    assert_equal 'wrong', open('nope')['result']
    opened = open
    assert_equal 'ok', opened['result']
    assert_equal 'Ada Lovelace', opened['name']
    assert_operator opened['token'].length, :>=, 40
    assert_equal 'Ada Lovelace', call(:check, token: opened['token'])['name']
    assert_equal 'not_found', call(:check, token: 'forged')['result']
  end

  def test_a_key_is_for_one_board_and_signs_the_caller_in_there
    token = open['token']
    key = call(:key, token: token, board: 'ttg-blog-bbs')['key']
    identity = Rubbs::Common::Auth::Token.verify(key, aud: 'ttg-blog-bbs')
    assert_equal 'Ada Lovelace', identity.name
    assert_raises(Rubbs::Common::Auth::Token::WrongAudience) do
      Rubbs::Common::Auth::Token.verify(call(:key, token: token, board: 'ttg-blog-bbs')['key'], aud: 'kinema-bbs')
    end
    assert_equal 'unknown_board', call(:key, token: token, board: '../x')['result']
    assert_equal 'not_found', call(:key, token: 'forged', board: 'ttg-blog-bbs')['result']
  end

  def test_a_session_closes_alone_or_with_all_the_others
    first = open['token']
    second = open['token']
    assert_equal 2, call(:mine, ada)['count']
    assert call(:close, token: first)['closed']
    assert_equal 'not_found', call(:check, token: first)['result']
    assert_equal 1, call(:close_all, ada)['closed']
    assert_equal 'not_found', call(:check, token: second)['result']
    assert_equal 0, call(:mine, ada)['count']
  end

  def test_an_account_keeps_its_preferences_whichever_browser_asks
    first = open['token']
    second = open['token']
    fresh = { 'favourites' => [], 'recent' => [], 'text' => 'normal', 'contrast' => false, 'scanlines' => true }
    assert_equal fresh, call(:preferences, token: first)['preferences']
    kept = call(:prefer, token: first, changes: { favourites: %w[kinema-bbs kinema-bbs wiki-bbs], contrast: true })['preferences']
    assert_equal fresh.merge('favourites' => %w[kinema-bbs wiki-bbs], 'contrast' => true), kept
    assert_equal kept, call(:preferences, token: second)['preferences']
    assert_equal 'not_found', call(:preferences, token: 'forged')['result']
    assert_equal 'not_found', call(:prefer, token: 'forged', changes: { contrast: true })['result']
  end

  def test_a_wrong_preference_changes_nothing
    token = open['token']
    [{ text: 'huge' }, { contrast: 'yes' }, { favourites: ['../x'] }, { favourites: 'wiki-bbs' }, { recent: ['wiki-bbs'] },
     { favourites: Array.new(51) { |i| "b#{i}" } }, { unknown: 1 }, {}, { contrast: true, text: 3 }].each do |changes|
      assert_equal 'invalid', call(:prefer, token: token, changes: changes)['result'], changes.inspect
    end
    assert_equal 'invalid', call(:prefer, token: token, changes: 'x')['result']
    refute call(:preferences, token: token)['preferences']['contrast']
  end

  def test_the_last_dialled_boards_are_kept_newest_first_and_can_be_cleared
    token = open['token']
    call(:key, token: token, board: 'pixelia-bbs')
    (1..7).each { |i| call(:key, token: token, board: "b#{i}", dialed: true) }
    call(:key, token: token, board: 'b5', dialed: true)
    assert_equal %w[b5 b7 b6 b4 b3 b2], call(:preferences, token: token)['preferences']['recent']
    assert_empty call(:prefer, token: token, changes: { recent: [] })['preferences']['recent']
  end

  def test_a_banned_account_loses_its_sessions
    token = open['token']
    Rubbs::Common::Auth::AccountModel.where(id: @ada.id).update(banned_at: Time.now.utc.iso8601)
    assert_equal 'not_found', call(:key, token: token, board: 'ttg-blog-bbs')['result']
    assert_equal 0, @server.services.fetch('/web_session').session_store.count(@ada.id)
  end

  def test_a_guest_has_no_sessions_to_see
    guest = Rubbs::Common::Central::Actor.guest('Joe', caller_key: 'line:2')
    assert_equal 'accounts_only', call(:mine, guest)['result']
  end

  def test_a_session_ends_a_month_after_its_last_use_and_the_oldest_go_over_the_limit
    now = Time.at(1_000_000)
    store = TTG::WebSession::Store.new(@server.services.fetch('/web_session').database, clock: -> { now })
    token = store.open(7)[:token]
    now += TTG::WebSession::Store::TTL - 1
    assert_equal 7, store.find(token)
    now += TTG::WebSession::Store::TTL - 1
    assert_equal 7, store.find(token)
    now += TTG::WebSession::Store::TTL
    assert_nil store.find(token)
    assert_equal 1, store.sweep
    (TTG::WebSession::Store::LIMIT + 2).times { |i| now += i + 1; store.open(8) }
    assert_equal TTG::WebSession::Store::LIMIT, store.count(8)
  end
end
