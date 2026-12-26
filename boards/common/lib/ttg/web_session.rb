# frozen_string_literal: true

require_relative 'web_session/store'
require_relative 'web_session/preferences'
require_relative 'web_session/screen'

module TTG
  # The sessions of the accounts signed in on the web (bbsweb), so that a
  # board dialled from there takes the caller signed in. It lives on the
  # Central (TTG Gate BBS) as Service: teletypegames.org opens a session
  # with the account's name and password and keeps nothing of it, the
  # browser keeps the token, and bbsweb asks for a key of the account for the
  # one board it dials (a Rubbs::Common::Auth::Token, handed on as
  # +RUBBS_AUTH_KEY+). The boards show and close an account's sessions in
  # its profile (Screen). Beside them it keeps what the account chose for the
  # web: Preferences.
  #
  #   TTG::WebSession.open(session)    # Web sessions, on either face
  module WebSession
    # The tables on the Central.
    MIGRATIONS = [
      <<~SQL,
        CREATE TABLE web_sessions (
          digest     TEXT PRIMARY KEY,
          account_id INTEGER NOT NULL,
          created_at INTEGER NOT NULL,
          used_at    INTEGER NOT NULL,
          expires_at INTEGER NOT NULL,
          agent      TEXT NOT NULL DEFAULT ''
        );
      SQL
      <<~SQL
        CREATE TABLE web_preferences (
          account_id INTEGER PRIMARY KEY,
          data       TEXT NOT NULL,
          updated_at INTEGER NOT NULL
        );
      SQL
    ].freeze

    # The technical name of a board a key may be for.
    BOARD = /\A[a-z0-9][a-z0-9-]{0,62}\z/

    # The web sessions as a service of the Central, on <tt>/web_session</tt>.
    # Asked by teletypegames.org (no actor): +open+ (+name+, +password+,
    # +caller_key+, +agent+) the token or why not (the answers of
    # Rubbs::Common::Auth::Directory#log_in); +check+ (+token+) the name;
    # +key+ (+token+, +board+) a key for the board, which counts as a call of
    # the account when +dialed+ is true; +preferences+ (+token+) and +prefer+
    # (+token+, +changes+) the Preferences; +close+ (+token+). Asked
    # by a signed-in caller of a board: +mine+ (how many) and +close_all+.
    # A session whose account is gone or banned is +not_found+ and closed.
    class Service < Rubbs::Common::Central::Service
      path     '/web_session'
      database :web_session, MIGRATIONS

      op(:open, actor: false) do |_, name: '', password: '', caller_key: '', agent: '', **|
        # @type var name: _ToS
        # @type var password: _ToS
        # @type var caller_key: _ToS
        # @type var agent: _ToS
        result = context.accounts&.log_in(name.to_s, password.to_s, caller_key: caller_key.to_s)
        next result if result.is_a?(Symbol)
        next :unavailable unless result.is_a?(Rubbs::Common::Auth::Identity)

        session_store.open(result.id, agent: agent.to_s).merge(result: 'ok', name: result.name.to_s)
      end

      op(:check, actor: false) do |_, token: '', **|
        # @type var token: _ToS
        signed_in(token.to_s) { |identity| { name: identity.name.to_s, expires: session_store.expires(token.to_s) } }
      end

      op(:key, actor: false) do |_, token: '', board: '', dialed: false, **|
        # @type var token: _ToS
        # @type var board: _ToS
        # @type var dialed: Rubbs::Common::json
        next :unknown_board unless BOARD.match?(board.to_s)

        signed_in(token.to_s) do |identity|
          preferences.dialled(identity.id, board.to_s) if dialed == true
          { key: Rubbs::Common::Auth::Token.issue(identity, aud: board.to_s) }
        end
      end

      op(:preferences, actor: false) do |_, token: '', **|
        # @type var token: _ToS
        signed_in(token.to_s) { |identity| { preferences: preferences.of(identity.id) } }
      end

      op(:prefer, actor: false) do |_, token: '', changes: {}, **|
        # @type var token: _ToS
        # @type var changes: Rubbs::Common::json
        next :invalid unless changes.is_a?(Hash)

        signed_in(token.to_s) do |identity|
          kept = preferences.change(identity.id, changes.transform_keys(&:to_sym))
          kept.is_a?(Hash) ? { preferences: kept } : kept
        end
      end

      op(:close, actor: false) do |_, token: '', **|
        # @type var token: _ToS
        { closed: session_store.close(token.to_s).positive? }
      end

      op(:mine) { |actor, **| account(actor) { { count: session_store.count(actor.id) } } }
      op(:close_all) { |actor, **| account(actor) { { closed: session_store.close_all(actor.id) } } }

      # A service on the Central's +context+.
      def initialize(context)
        super
        database = self.database #: Sequel::Database
        @session_store = Store.new(database)
        @preferences = Preferences.new(database)
      end

      # The Store.
      attr_reader :session_store

      # The Preferences.
      attr_reader :preferences

      private

      def account(actor) = actor.account? ? yield : :accounts_only

      def signed_in(token)
        id = session_store.find(token) or return :not_found
        identity = context.accounts&.resolve(id)
        return yield(identity) if identity.is_a?(Rubbs::Common::Auth::Identity)

        session_store.close(token)
        :not_found
      end
    end

    # The web session service on this board (a Rubbs::Common::Central::Proxy of Service).
    def self.central = Rubbs.central(Service)

    # Shows the web sessions of the caller on +session+ (Screen). Returns +nil+.
    def self.open(session) = Screen.new(session).run
  end
end
