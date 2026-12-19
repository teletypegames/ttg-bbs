# frozen_string_literal: true

require_relative 'test_helper'
require 'rubbs/test'
require 'tmpdir'

# The network's services on a Central in the test's process: the accounts,
# Feedback, the Wall and the letters.
module CentralHelper
  def setup
    Rubbs::Test.auth_secret
    @data     = Dir.mktmpdir('ttg-central')
    @accounts = Rubbs::Test.accounts(roles: ['member'])
    @ada      = @accounts.register('Ada', 'secret1')
    @bob      = @accounts.register('Bob', 'secret2')
    @server   = Rubbs::Common::Central::Server.new(
      services: [Rubbs::Common::Auth::Service, TTG::Feedback::Service, TTG::Wall::Service, TTG::PrivateMessage::Service],
      accounts: @accounts,
      data:     @data
    )
    Rubbs.config.central = Rubbs::Common::Central::Link.new(server: @server)
    Rubbs.config.log_tag = 'test-bbs'
  end

  def teardown
    Rubbs.config.central = nil
    @server.stop
    FileUtils.rm_rf(@data)
    Rubbs.config.auth_secrets = []
  end

  def ada = actor(@ada)

  def actor(identity, key: 'line:1') = Rubbs::Common::Central::Actor.new(id: identity.id, name: identity.name, caller_key: key)

  def guest(name, key: 'line:9') = Rubbs::Common::Central::Actor.guest(name, caller_key: key)

  def quietly(&) = capture_io(&)
end

class NarrativeTest < Minitest::Test
  def test_a_board_overrides_what_it_wants
    narrative = TTG::Narrative.new(TTG::Feedback::DEFAULTS, {
      title:   'Write to the editors',
      petscii: { title: 'EDITORS' },
      kinds:   {
        feed:     {
          label: 'Suggest a feed',
          link:  { label: 'Feed URL', required: true }
        },
        feedback: { label: 'Something else' }
      }
    })
    assert_equal ['Write to the editors', 'EDITORS'], [narrative.text(:title), narrative.text(:title, petscii: true)]
    assert_equal TTG::Feedback::DEFAULTS[:thanks], narrative.text(:thanks)
    assert_equal %i[feed feedback], narrative.kinds.keys
    assert_equal 'Feed URL', narrative.kind(:feed).field(:link)[:label]
    assert_nil narrative.kind(:feedback).field(:link)
  end

  def test_a_misspelt_key_is_an_error_at_boot
    assert_raises(TTG::Narrative::UnknownKey) { TTG::Narrative.new(TTG::Wall::DEFAULTS, { titel: 'x' }) }
    assert_raises(TTG::Narrative::UnknownKey) { TTG::Narrative.new(TTG::Feedback::DEFAULTS, { body: { lable: 'x' } }) }
  end
end

class FeedbackTest < Minitest::Test
  include CentralHelper

  def test_feedback_goes_to_the_sysops
    quietly do
      assert_equal 'ok',
                   TTG::Feedback.box.call(:submit, ada, subject: 'Hi', body: 'A fine board', context: 'Book: Emma')['result']
      assert_equal 'forbidden', TTG::Feedback.box.call(:list, ada)['result']
      @accounts.grant('Ada', 'sysop')
      item = TTG::Feedback.box.call(:list, ada)['items'].first
      assert_equal ['test-bbs', 'feedback', 'A fine board', 'Book: Emma', 'new'],
                   item.values_at('board', 'kind', 'body', 'context', 'state')
      refute item.key?('caller_key')
      assert_equal 'read', TTG::Feedback.box.call(:read, ada, id: item['id'])['item']['state']
      assert_equal 'ok', TTG::Feedback.box.call(:mark, ada, id: item['id'], state: 'done', note: 'thanked')['result']
    end
  end

  def test_what_is_refused
    quietly do
      assert_equal 'empty', TTG::Feedback.box.call(:submit, ada, body: '  ')['result']
      assert_equal 'bad_link', TTG::Feedback.box.call(:submit, ada, body: 'x', link: 'ftp://x')['result']
      assert_equal 'name_taken', TTG::Feedback.box.call(:submit, guest('ada'), body: 'x')['result']
      3.times { assert_equal 'ok', TTG::Feedback.box.call(:submit, guest('Joe'), body: 'x')['result'] }
      assert_equal 'limited', TTG::Feedback.box.call(:submit, guest('Joe'), body: 'x')['result']
      assert_equal 'ok', TTG::Feedback.box.call(:submit, guest(nil, key: 'line:8'), body: 'x')['result']
    end
  end

  def test_discord_hears_only_that_something_came
    posts = []
    hook = Object.new
    hook.define_singleton_method(:post) { |text| posts << text }
    notifier = TTG::Feedback::Notifier.new(nil)
    notifier.instance_variable_set(:@hook, hook)
    notifier.call({ id: 7, board: 'feedia-bbs', kind: 'feed', name: 'Joe', account_id: nil, body: 'secret words' })
    assert_match(/feedia\\-bbs.*feed.*Joe \\\(guest\\\).*#7/, posts.first)
    refute_includes posts.first, 'secret words'
  end

  def test_the_box_in_numbers
    quietly do
      TTG::Feedback.box.call(:submit, ada, body: 'x', kind: 'bug')
      TTG::Feedback.box.call(:submit, guest('Joe'), body: 'y')
    end
    stats = @server.services['/feedback'].store.statistics
    assert_equal({ 'new' => 2 }, stats[:states])
    assert_equal({ %w[test-bbs bug] => 1, %w[test-bbs feedback] => 1 }, stats[:boards])
  end

  def test_a_held_back_feedback_does_not_hold_up_the_rest
    TTG::Feedback::Outbox.dir = File.join(@data, 'outbox')
    FileUtils.mkdir_p(TTG::Feedback::Outbox.dir)
    output = quietly do
      3.times { TTG::Feedback.box.call(:submit, guest('Joe'), body: 'x') }
      { '1' => guest('Joe'), '2' => guest('ada', key: 'line:7'), '3' => ada }.each { |name, sender| kept(name, sender) }
      assert_equal 1, TTG::Feedback::Outbox.deliver
    end
    assert_equal(['1.json'], TTG::Feedback::Outbox.pending.map { |path| File.basename(path) })
    assert_match(/dropped 2.json: refused: name_taken/, output.join)
  ensure
    TTG::Feedback::Outbox.dir = nil
  end

  def kept(name, sender)
    path = File.join(TTG::Feedback::Outbox.dir, "#{name}.json")
    File.write(path, JSON.generate('actor' => sender.to_h, 'fields' => { body: "kept #{name}" }, 'at' => Time.now.utc.iso8601))
  end

  def test_an_old_box_is_brought_in
    quietly do
      rows = [{ name: 'Joe', subject: 'Old', body: 'From before', created_at: '2026-10-01T10:00:00Z', kind: 'feed' }]
      assert_equal 1, TTG::Feedback.box.call(:import, nil, rows: rows)['count']
      @accounts.grant('Ada', 'sysop')
      assert_equal ['From before', 'read'], TTG::Feedback.box.call(:list, ada)['items'].first.values_at('body', 'state')
    end
  end
end

class WallTest < Minitest::Test
  include CentralHelper

  def test_how_long_ago
    now = Time.utc(2026, 11, 6, 12)
    assert_equal '5h 0m', TTG::Wall.ago(now - (5 * 3600), now: now)
    assert_equal '17 days', TTG::Wall.ago(now - (17 * 86_400), now: now)
    assert_match(/\A2025-/, TTG::Wall.ago(now - (400 * 86_400), now: now))
  end

  def test_a_conversation
    quietly do
      first = TTG::Wall.walls.call(:post, ada, text: 'Hello wall')['id']
      assert_equal 'ok', TTG::Wall.walls.call(:post, guest('Joe'), text: 'Hi Ada', reply_to: first)['result']
      notes = TTG::Wall.walls.call(:recent, nil)['notes']
      assert_equal([['Ada', false, nil], ['Joe', true, 'Ada']], notes.map { |n| n.values_at('name', 'guest', 'reply_name') })
      assert_equal(['Hello wall', 'Hi Ada'], TTG::Wall.lines(5).map { |n| n['text'] })
    end
  end

  def test_who_may_write
    quietly do
      assert_equal 'name_needed', TTG::Wall.walls.call(:post, guest(nil), text: 'x')['result']
      assert_equal 'name_taken', TTG::Wall.walls.call(:post, guest('BOB'), text: 'x')['result']
      assert_equal 'ok', TTG::Wall.walls.call(:post, ada, text: 'one')['result']
      assert_equal 'too_soon', TTG::Wall.walls.call(:post, ada, text: 'two')['result']
      assert_equal 'unknown_note', TTG::Wall.walls.call(:post, actor(@bob), text: 'x', reply_to: 999)['result']
    end
  end

  def test_the_sysop_hides_and_bars
    quietly do
      id = TTG::Wall.walls.call(:post, guest('Spammer'), text: 'buy now')['id']
      @accounts.grant('Ada', 'sysop')
      assert_equal 'ok', TTG::Wall.walls.call(:hide, ada, id: id, reason: 'spam')['result']
      assert_empty TTG::Wall.walls.call(:recent, nil)['notes']
      assert_equal 'spam', TTG::Wall.walls.call(:moderation, ada)['notes'].first['reason']
      assert_equal 'ok', TTG::Wall.walls.call(:bar, ada, id: id, hours: 1)['result']
      assert_equal 'barred', TTG::Wall.walls.call(:post, guest('Other'), text: 'again')['result']
    end
  end

  def test_the_walls_in_numbers
    quietly do
      TTG::Wall.walls.call(:post, ada, text: 'one')
      TTG::Wall.walls.call(:post, guest('Joe'), text: 'two')
    end
    stats = @server.services['/wall'].store.statistics
    assert_equal({ ['test-bbs', false] => 1, ['test-bbs', true] => 1 }, stats[:notes])
    assert_equal 0, stats[:hidden]
  end

  def test_every_board_on_the_gate
    quietly do
      TTG::Wall.walls.call(:post, ada, text: 'here')
      TTG::Wall.walls.call(:import, nil, rows: [{ board: 'feedia-bbs', name: 'Old', text: 'from before' },
                                                { board: 'feedia-bbs', name: 'ada', text: 'mine' }])
      assert_equal 1, TTG::Wall.lines(10).size
      every = TTG::Wall.lines(10, board: nil)
      assert_equal(%w[test-bbs feedia-bbs feedia-bbs], every.map { |n| n['board'] })
      assert_equal([['Old', true], ['Ada', false]], every.last(2).map { |n| n.values_at('name', 'guest') })
    end
  end
end

class PrivateMessageTest < Minitest::Test
  include CentralHelper

  def test_letters_between_accounts
    quietly do
      assert_equal 'ok', TTG::PrivateMessage.mail.call(:write, ada, to: 'bob', subject: 'Hi', body: 'Hello Bob')['result']
      assert_equal 1, TTG::PrivateMessage.mail.call(:unread, actor(@bob))['count']
      letter = TTG::PrivateMessage.mail.call(:inbox, actor(@bob))['letters'].first
      assert_equal 'Hello Bob', TTG::PrivateMessage.mail.call(:read, actor(@bob), id: letter['id'])['letter']['body']
      assert_equal 0, TTG::PrivateMessage.mail.call(:unread, actor(@bob))['count']
      assert_equal 'guest', TTG::PrivateMessage.mail.call(:write, guest('Joe'), to: 'bob', body: 'x')['result']
      assert_equal 'too_soon', TTG::PrivateMessage.mail.call(:write, ada, to: 'bob', body: 'again')['result']
      TTG::PrivateMessage.mail.call(:block, actor(@bob), name: 'Ada')
      assert_equal 'unknown_account', TTG::PrivateMessage.mail.call(:write, ada, to: 'bob', body: 'again')['result']
    end
  end

  def test_a_letter_to_oneself_goes_from_the_sent_letters
    quietly do
      assert_equal 'ok', TTG::PrivateMessage.mail.call(:write, ada, to: 'ada', subject: 'Note', body: 'Remember')['result']
      letter = TTG::PrivateMessage.mail.call(:outbox, ada)['letters'].first
      assert_equal 'ok', TTG::PrivateMessage.mail.call(:delete, ada, id: letter['id'])['result']
      assert_empty TTG::PrivateMessage.mail.call(:outbox, ada)['letters']
      assert_empty TTG::PrivateMessage.mail.call(:inbox, ada)['letters']
    end
  end
end

class MailboxTest < Minitest::Test
  include CentralHelper

  def session_of(identity, keys, petscii: false) = Rubbs::Test::Session.new(keys: keys, identity: identity, petscii: petscii)

  def account(found) = Rubbs::Common::Auth::Identity.new(id: found.id, name: found.name, roles: ['member'])

  def test_write_read_and_reply
    write = ['w', *'bob'.chars, :enter, *'Hi'.chars, :enter, *'Hello Bob'.chars, :ctrl_s, 'x', 'b']
    quietly { TTG::PrivateMessage.open(session_of(account(@ada), write)) }
    bob = session_of(account(@bob), ['1', 'r', :enter, *'Hi Ada'.chars, :ctrl_s, 'x', 'b'])
    quietly { TTG::PrivateMessage.open(bob) }
    assert_includes bob.output, 'Hello Bob'
    letters = @server.services['/messages'].store.inbox(actor(@ada))[:letters]
    assert_equal(['Re: Hi'], letters.map { |l| l[:subject] })
    assert_equal 1, TTG::PrivateMessage.unread(session_of(account(@ada), []))
  end

  def test_a_letter_on_its_sheet
    entry = {
      'from_name'  => 'Ada',
      'to_name'    => 'Bob',
      'created_at' => '2026-11-06T13:20:00Z',
      'board'      => 'ttg-mail-bbs',
      'subject'    => 'Hello',
      'body'       => "Hi Bob,\n\n#{'word ' * 30}"
    }
    [[80, false], [40, true]].each do |cols, petscii|
      lines = TTG::PrivateMessage::Stationery.sheet(entry, cols, petscii: petscii).map { |l| l.gsub(/\e\[[0-9;]*m/, '') }
      assert_equal [cols - 1], lines.map(&:length).uniq, "every line #{cols - 1} wide"
      assert_match(/TTG MAIL/, lines.last)
    end
    assert_includes TTG::PrivateMessage::Stationery.film(80).last, '▐█▌'
  end

  def test_a_guest_has_no_mailbox
    guest = Rubbs::Test::Session.new(keys: ['x'], petscii: true)
    quietly { TTG::PrivateMessage.open(guest) }
    assert_includes guest.output.downcase, 'mail is for the accounts'
    assert_equal 0, TTG::PrivateMessage.unread(guest)
  end
end

class ScreensTest < Minitest::Test
  include CentralHelper

  def test_no_two_items_of_a_menu_share_a_key
    session   = Rubbs::Test::Session.new(keys: [])
    mailbox   = TTG::PrivateMessage::Mailbox.new(session, TTG::PrivateMessage.narrative_of(nil))
    fediverse = TTG::Fediverse::Screen.new(session)
    fediverse.instance_variable_set(:@posts, [{}] * 20)
    menus = [fediverse.send(:home_items, { 'arcade' => false })]
    %i[inbox outbox].each do |box|
      mailbox.instance_variable_set(:@box, box)
      menus << mailbox.send(:list, []) << mailbox.send(:letter_items)
    end
    menus.each { |items| assert_equal keys(items).uniq, keys(items), items.map(&:first).inspect }
  end

  def keys(items) = items.filter_map { |label, _, key| key.nil? ? label[0]&.downcase : key || nil }

  def test_feedback_on_a_modern_terminal
    keys = [*'Joe'.chars, :enter, *'Hi'.chars, :enter, *'Hello'.chars, :ctrl_s, 'x']
    session = Rubbs::Test::Session.new(keys: keys)
    quietly { TTG::Feedback.open(session, narrative: { kinds: { feedback: { label: 'Feedback' } } }) }
    assert_includes session.output, 'Thank you'
  end

  def test_the_desk_reads_and_marks
    quietly { TTG::Feedback.box.call(:submit, guest('Joe'), subject: 'Broken', body: 'Chapter 3 is empty') }
    @accounts.grant('Ada', 'sysop')
    sysop = Rubbs::Common::Auth::Identity.new(id: @ada.id, name: 'Ada', roles: %w[member sysop])
    session = Rubbs::Test::Session.new(keys: %w[1 d b], identity: sysop)
    quietly { TTG::Feedback.desk(session) }
    assert_includes session.output, 'Chapter 3 is empty'
    assert_equal 'done', @server.services['/feedback'].store.list[:items].first[:state]
  end

  def test_the_desk_is_for_the_sysops
    session = Rubbs::Test::Session.new(keys: ['x'], identity: Rubbs::Common::Auth::Identity.new(id: @bob.id, name: 'Bob'))
    quietly { TTG::Feedback.desk(session) }
    assert_includes session.output, 'for the sysops'
  end

  def test_the_wall_on_a_c64
    quietly { TTG::Wall.walls.call(:post, ada, text: 'Hello from Ada') }
    session = Rubbs::Test::Session.new(keys: ['b'], petscii: true)
    quietly { TTG::Wall.open(session) }
    assert_includes session.output.downcase, 'hello from ada'
  end
end
