# frozen_string_literal: true

require_relative 'test_helper'
require_relative 'discovery/face_fixtures'

# The sysop's console on the modern face: only for the sysop role; the
# accounts (a ban), the calls (a hang-up) and the log.
class SysopTest < Minitest::Test
  Bbs = Struct.new(:directory, :browse, :dials, :accounts)
  Directory = Struct.new(:all) { def boards(**) = DirectoryService.new(self).boards(**) }
  Call = Struct.new(:session_id, :caller_name, :caller_ip, :call_via, :face, :started_at, :place, :hung) do
    def hang_up = self.hung = true
  end

  def setup
    @accounts = Rubbs::Test.accounts(roles: ['member'])
    UI::Sysop.offer(@accounts)
    @auth = Rubbs.config.auth
    Rubbs.config.auth = Rubbs::Common::Auth::Setup.new(directory: @accounts, login: :menu, guests: true)
    capture_io do
      @accounts.register('Tasi', 'secret1')
      @accounts.register('Spammer', 'secret1')
      @accounts.grant('tasi', 'sysop')
    end
  end

  def teardown
    Rubbs::Common::Auth::Profile.clear_extras
    Rubbs.config.auth = @auth
  end

  def gate(keys, roles: ['sysop'])
    identity = Rubbs::Common::Auth::Identity.new(id: 1, name: 'Tasi', roles: roles, source: :login)
    @line = Rubbs::Test::Session.new(keys: keys, identity: identity, cols: 100, rows: 30)
    UI::Modern::Gate.new(@line, Bbs.new(Directory.new(boards), nil, nil, @accounts))
  end

  def boards
    BoardRepository.new(File.expand_path('../config/boards.yml', __dir__), host: 'localhost', public_host: 'example.org').all
  end

  def shown = Discovery::FaceFixtures::Terminal.new(100, 30).feed(@line.output).to_s

  def test_a_member_has_no_console
    capture_io { assert_nil gate(%w[a s b q], roles: ['member']).run }
    refute_includes @line.output, 'SysOp'
    refute_includes @line.output, 'SYSOP ›'
  end

  def test_a_sysop_bans_an_account
    keys = ['a', 's', :tab, '/', *'spam'.chars, :enter, 'b', *'ads'.chars, :enter, 'y', 'q', 'b', 'q']
    capture_io { assert_nil gate(keys).run }
    entry = @accounts.entry('spammer')
    assert_equal [true, 'Tasi', 'ads'], [entry.banned?, entry.banned_by, entry.ban_reason]
    assert_includes @line.output, 'SYSOP › ACCOUNTS'
    capture_io { assert_equal :banned, @accounts.log_in('spammer', 'secret1', caller_key: 'line:1') }
  end

  def test_a_sysop_cannot_ban_themselves_or_drop_their_sysop_role
    g = gate(['a', 's', :tab, :down, 'b', 'r', *'sysop'.chars, :enter])
    capture_io { assert_raises(Rubbs::Common::Line::Hangup) { g.run } }
    assert_includes @line.output, 'You cannot ban yourself.'
    assert_includes shown, 'Your own sysop role stays.'
    assert_includes @accounts.entry('tasi').roles, 'sysop'
    refute @accounts.entry('tasi').banned?
  end

  def test_a_revoked_role_hangs_up_the_calls_of_the_account
    call = Call.new('x', 'Spammer', '203.0.113.7', 'telnet', :modern, Time.now - 60, nil)
    keys = ['a', 's', :tab, '/', *'spam'.chars, :enter, 'r', *'member'.chars, :enter, 'q', 'b', 'q']
    Rubbs.stub(:calls, [call]) { capture_io { assert_nil gate(keys).run } }
    refute_includes @accounts.entry('spammer').roles, 'member'
    assert call.hung
    assert_includes @line.output, 'Spammer: member revoked, 1 call(s) hung up.'
  end

  def test_a_grant_goes_to_the_account_on_the_screen
    capture_io { @accounts.register('Aaron', 'secret1') }
    directory = @accounts.method(:accounts)
    asked = 0
    drawn = lambda do |query|
      asked += 1
      list = directory.call(query)
      asked == 1 ? list.reject { |entry| entry.name == 'Aaron' } : list
    end
    keys = ['a', 's', :tab, 'g', *'blogger'.chars, :enter, 'q', 'b', 'q']
    @accounts.stub(:accounts, drawn) { capture_io { assert_nil gate(keys).run } }
    assert_includes @accounts.entry('spammer').roles, 'blogger'
    refute_includes @accounts.entry('aaron').roles, 'blogger'
    assert_includes @line.output, 'Grant Spammer the role:'
  end

  def test_the_calls_and_a_hang_up
    own   = Call.new('test', 'Tasi', '10.0.0.1', 'telnet', :modern, Time.now - 60, nil)
    other = Call.new('x', nil, '203.0.113.7', 'bbs-web', :petscii, Time.now - 600, '› Feedia BBS')
    Rubbs.stub(:calls, [own, other]) do
      capture_io { assert_nil gate(['a', 's', 'h', :down, 'h', 'y', 'q', 'b', 'q']).run }
    end
    assert other.hung
    refute own.hung
    assert_includes @line.output, 'That is your own call.'
    assert_includes @line.output, '› Feedia BBS'
    assert_includes @line.output, 'a guest hung up.'
  end

  def test_the_tabs_go_round_to_the_profile_and_on
    capture_io { assert_nil gate([:tab, :tab, :tab, :tab, :tab, :tab, 'q']).run }
    assert_includes @line.output, 'Change password'
    assert_includes @line.output, 'SysOp'
    assert_includes shown, 'RETURN or 1-16 dial'
  end

  def test_a_guest_logs_in_on_the_profile_tab
    identity = Rubbs::Common::Auth::Identity.guest
    keys = ['a', 'l', *'Tasi'.chars, :enter, *'secret1'.chars, :enter, 'q']
    @line = Rubbs::Test::Session.new(keys: keys, identity: identity, cols: 100, rows: 30)
    capture_io { UI::Modern::Gate.new(@line, Bbs.new(Directory.new(boards), nil, nil, @accounts)).run }
    assert_equal 'Tasi', @line.identity.name
    assert_includes @line.output, 'Name:'
    assert_includes @line.output, '*'
    refute_includes @line.output, 'secret1'
    assert_includes shown, 'Welcome, Tasi.'
  end

  def test_a_guest_makes_an_account_and_logs_out
    keys = ['a', 'n', *'Ada'.chars, :enter, *'secret9'.chars, :enter, *'secret9'.chars, :enter, 'l', 'q']
    @line = Rubbs::Test::Session.new(keys: keys, identity: Rubbs::Common::Auth::Identity.guest, cols: 100, rows: 30)
    capture_io { UI::Modern::Gate.new(@line, Bbs.new(Directory.new(boards), nil, nil, @accounts)).run }
    assert_includes @line.output, 'Your account is ready.'
    refute @line.identity.signed_in?
    assert_includes shown, 'You are logged out.'
    capture_io { assert_kind_of Rubbs::Common::Auth::Identity, @accounts.log_in('Ada', 'secret9', caller_key: 'line:2') }
  end

  def test_the_log
    capture_io { Rubbs.log('auth', 'login', name: 'Tasi') }
    g = gate(['a', 's', :left])
    capture_io { assert_raises(Rubbs::Common::Line::Hangup) { g.run } }
    assert_includes shown, 'SYSOP › LOG'
    assert_includes shown, 'auth: login name=Tasi'
  end
end
