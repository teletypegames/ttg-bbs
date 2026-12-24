# frozen_string_literal: true

require_relative 'test_helper'
require 'rubbs/test'
require 'tmpdir'

# The public page of an account: only for those who said yes, the same
# answer for an unknown, a hidden and a banned account, and no role but the
# public ones.
class PublicProfileTest < Minitest::Test
  NETWORK = File.expand_path('../lib/ttg/badges/network.rb', __dir__)

  def setup
    Rubbs::Common::Badges.reset
    load NETWORK
    Rubbs::Common::Badges.catalog.boards = TTG::Badges.boards
    Rubbs::Test.auth_secret
    @data     = Dir.mktmpdir('ttg-profile')
    @accounts = Rubbs::Test.accounts
    @ada      = @accounts.register('Ada Lovelace', 'secret1')
    @accounts.grant('Ada Lovelace', 'sysop')
    @accounts.grant('Ada Lovelace', 'blogger')
    capture_io { central }
  end

  def teardown
    @server&.stop
    Rubbs.config.central = nil
    Rubbs::Common::Badges.reset
    FileUtils.rm_rf(@data)
    Rubbs.config.auth_secrets = []
  end

  def central
    @server = Rubbs::Common::Central::Server.new(
      services: [TTG::Badges::Service, TTG::Fediverse::Service, TTG::PublicProfile::Service], accounts: @accounts, data: @data
    )
    Rubbs.config.central = Rubbs::Common::Central::Link.new(server: @server)
  end

  def ada = Rubbs::Common::Central::Actor.new(id: @ada.id, name: 'Ada Lovelace', caller_key: 'line:1')

  def profile = Rubbs.central(TTG::PublicProfile::Service)

  def show(name) = capture_io { @answer = profile.call(:show, nil, name: name) } && @answer

  def test_a_page_is_off_until_its_account_says_yes
    hidden = show('ada lovelace')
    assert_equal show('Nobody'), hidden
    assert_equal 'not_found', hidden['result']
    capture_io { profile.call(:set, ada, on: true) }
    page = show('ada lovelace')['profile']
    assert_equal 'Ada Lovelace', page['name']
    assert_equal ['blogger'], page['roles']
    assert_kind_of Array, page['badges']
    assert_nil page['fediverse']
  end

  def test_a_page_goes_when_switched_off_or_banned
    capture_io { profile.call(:set, ada, on: true) }
    capture_io { profile.call(:set, ada, on: false) }
    assert_equal 'not_found', show('Ada Lovelace')['result']
    capture_io { profile.call(:set, ada, on: true) }
    Rubbs::Common::Auth::AccountModel.where(id: @ada.id).update(banned_at: Time.now.utc.iso8601)
    assert_equal 'not_found', show('Ada Lovelace')['result']
  end

  def test_a_guest_has_no_page
    guest = Rubbs::Common::Central::Actor.guest('Joe', caller_key: 'line:2')
    answer = capture_io { @answer = profile.call(:set, guest, on: true) } && @answer
    assert_equal 'accounts_only', answer['result']
  end

  def test_the_page_shows_the_badges_and_the_address
    capture_io { Rubbs.central(TTG::Fediverse::Service).call(:enable, ada, handle: 'ada') }
    capture_io { profile.call(:set, ada, on: true) }
    badges = @server.services.fetch('/badges')
    badges.engine.grant(@ada.id, 'Ada Lovelace', Rubbs::Common::Badges.catalog['pioneer'], board: 'network')
    page = show('Ada Lovelace')['profile']
    assert_equal 'ada@bbs.teletypegames.org', page['fediverse']
    assert_equal(['pioneer'], page['badges'].map { |badge| badge['key'] })
  end

  def test_the_address_of_a_page
    assert_equal 'https://bbsweb.teletypegames.org/u/Ada%20Lovelace', TTG::PublicProfile.url('Ada Lovelace')
  end

  def test_the_switch_on_a_board
    identity = Rubbs::Common::Auth::Identity.new(id: @ada.id, name: 'Ada Lovelace', source: :login)
    line = Rubbs::Test::Session.new(keys: ['p', ' ', 'b'], identity: identity)
    capture_io { TTG::PublicProfile::Screen.new(line).run }
    assert_includes line.output, 'Your page is on: https://bbsweb.teletypegames.org/u/Ada%20Lovelace'
    refute_equal 'not_found', show('Ada Lovelace')['result']
  end
end
