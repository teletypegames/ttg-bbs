# frozen_string_literal: true

require_relative 'fediverse/store'
require_relative 'fediverse/events'
require_relative 'fediverse/screen'

module TTG
  # The network on the fediverse. teletypegames.org is the one fediverse
  # server of Teletype Games: it gives each wall a group, an account that
  # says yes an address (<tt>name@bbs.teletypegames.org</tt>), and tells the
  # arcade's followers what the callers who said yes did. What the boards
  # need of it lives on the Central (TTG Gate BBS) as Service; the host
  # asks it every minute.
  #
  #   TTG::Fediverse.open(session)                         # the account's fediverse, on either face (TTG Mail BBS)
  #   TTG::Fediverse.arcade(session)                       # yes or no to the arcade (the gate)
  #   TTG::Fediverse.counts(['/pixelia/art/…'])            # likes, boosts, replies of the site's pages
  module Fediverse
    # The tables on the Central.
    MIGRATIONS = [
      <<~SQL
        CREATE TABLE fedi_people (
          account_id INTEGER PRIMARY KEY,
          name       TEXT NOT NULL,
          handle     TEXT UNIQUE,
          enabled    INTEGER NOT NULL DEFAULT 0,
          events     INTEGER NOT NULL DEFAULT 0,
          followers  INTEGER NOT NULL DEFAULT 0,
          updated_at TEXT NOT NULL
        );
        CREATE TABLE fedi_requests (
          id         INTEGER PRIMARY KEY,
          created_at TEXT NOT NULL,
          account_id INTEGER NOT NULL,
          kind       TEXT NOT NULL,
          target     TEXT,
          text       TEXT,
          visibility TEXT,
          reply_to   INTEGER,
          done_at    TEXT,
          result     TEXT,
          detail     TEXT
        );
        CREATE INDEX fedi_requests_open ON fedi_requests (done_at, id);
        CREATE INDEX fedi_requests_account ON fedi_requests (account_id, created_at);
        CREATE TABLE fedi_inbox (
          id          INTEGER PRIMARY KEY,
          created_at  TEXT NOT NULL,
          account_id  INTEGER NOT NULL,
          kind        TEXT NOT NULL,
          author      TEXT NOT NULL,
          author_name TEXT,
          url         TEXT,
          object_uri  TEXT NOT NULL,
          text        TEXT NOT NULL,
          visibility  TEXT,
          read_at     TEXT,
          deleted_at  TEXT,
          UNIQUE (account_id, object_uri)
        );
        CREATE INDEX fedi_inbox_object ON fedi_inbox (object_uri);
        CREATE TABLE fedi_follows (
          account_id INTEGER NOT NULL,
          handle     TEXT NOT NULL,
          state      TEXT NOT NULL,
          PRIMARY KEY (account_id, handle)
        );
        CREATE TABLE fedi_counts (
          path       TEXT PRIMARY KEY,
          likes      INTEGER NOT NULL DEFAULT 0,
          boosts     INTEGER NOT NULL DEFAULT 0,
          replies    INTEGER NOT NULL DEFAULT 0,
          updated_at TEXT NOT NULL
        );
      SQL
    ].freeze

    # Who the host is: the +aud+ of teletypegames.org's requests.
    HOST = 'teletypegames-org'

    # The fediverse as a service of the Central, on <tt>/fediverse</tt>.
    # The accounts' ops (accounts only): +me+, +enable+ (+handle+),
    # +disable+, +arcade+ (+on+), +ask+ (+kind+, +text+, +target+,
    # +visibility+, +reply_to+), +inbox+ (+before+), +read+ (+id+),
    # +following+; any board's: +counts+ (+paths+). The host's (HOST only):
    # +pending+ (+after+), +answer+ (+id+, +result+, +detail+), +deliver+,
    # +withdraw+ (+object_uri+), +follows+, +store_counts+ (+rows+), +events+ (+after+).
    class Service < Rubbs::Common::Central::Service
      path     '/fediverse'
      database :fediverse, MIGRATIONS

      op(:me) { |actor, **| account(actor) { store.me(actor) } }
      op(:enable) do |actor, handle: nil, **|
        # @type var handle: _ToS?
        account(actor) { store.enable(actor, handle: handle) }
      end
      op(:disable) { |actor, **| account(actor) { store.disable(actor) } }
      op(:arcade) do |actor, on: false, **|
        # @type var on: Rubbs::Common::json
        account(actor) { store.arcade(actor, on: on == true) }
      end
      op(:ask) do |actor, kind: '', text: nil, target: nil, visibility: 'public', reply_to: nil, **|
        # @type var kind: _ToS
        # @type var text: _ToS?
        # @type var target: _ToS?
        # @type var visibility: _ToS?
        # @type var reply_to: Store::post_id
        account(actor) { store.ask(actor, kind: kind, text: text, target: target, visibility: visibility, reply_to: reply_to) }
      end
      op(:inbox) do |actor, before: nil, limit: 20, **|
        # @type var before: _ToI?
        # @type var limit: _ToI
        account(actor) { store.inbox(actor, before: before, limit: limit) }
      end
      op(:read) do |actor, id: 0, **|
        # @type var id: _ToI
        account(actor) { store.read(actor, id) }
      end
      op(:following) { |actor, **| account(actor) { store.following(actor) } }
      op(:counts, actor: false) do |_, paths: [], **|
        # @type var paths: Array[_ToS] | _ToS | nil
        store.counts(paths)
      end

      op(:pending, actor: false) do |_, after: 0, **|
        # @type var after: _ToI
        host { store.pending(after: after) }
      end
      op(:answer, actor: false) do |_, id: 0, result: 'ok', detail: nil, **|
        # @type var id: _ToI
        # @type var result: _ToS
        # @type var detail: _ToS?
        host {
          store.answer(id, result: result, detail: detail)
        }
      end
      op(:deliver, actor: false) do |_, **fields|
        # @type var fields: Hash[Symbol, Rubbs::Common::json]
        delivered = fields.slice(:account_id, :object_uri, :text, :author, :kind, :author_name, :url, :visibility)
        host { store.deliver(**delivered) } # steep:ignore InsufficientKeywordArguments
      end
      op(:withdraw, actor: false) do |_, object_uri: '', **|
        # @type var object_uri: _ToS
        host { store.withdraw(object_uri) }
      end
      op(:follows, actor: false) do |_, account_id: 0, follows: [], followers: 0, **|
        # @type var account_id: _ToI
        # @type var follows: Array[Store::follow]?
        # @type var followers: _ToI
        host { store.follows(account_id: account_id, follows: follows, followers: followers) }
      end
      op(:store_counts, actor: false) do |_, rows: [], **|
        # @type var rows: Array[Store::count_row]?
        host { store.store_counts(rows) }
      end
      op(:events, actor: false) do |_, after: nil, **|
        # @type var after: Hash[String | Symbol, Events::cursor_value]?
        db = database #: Sequel::Database
        host { Events.new(db, context.databases).since(after) }
      end

      # A service on the Central's +context+.
      def initialize(context)
        super
        db = database #: Sequel::Database
        @store = Store.new(db)
      end

      # The Store.
      attr_reader :store

      private

      def account(actor) = actor.account? ? yield : :accounts_only

      def host = asker == HOST ? yield : :forbidden
    end

    # The fediverse service on this board (a Rubbs::Common::Central::Proxy of Service).
    def self.central = Rubbs.central(Service)

    # Shows the fediverse of the caller on +session+ (Screen). Returns +nil+.
    def self.open(session) = Screen.new(session).run

    # Asks the caller on +session+ whether their badges, hunts and records
    # go on the arcade, and keeps the answer. Returns +nil+.
    def self.arcade(session) = Screen.new(session).arcade

    # The likes, boosts and replies of the site's pages at +paths+: a Hash by
    # path of Hashes with <tt>'likes'</tt>, <tt>'boosts'</tt>, <tt>'replies'</tt>
    # (empty when the Central does not answer).
    def self.counts(paths)
      counts = central.call(:counts, nil, paths: Array(paths))['counts'] #: Hash[String, Hash[String, Rubbs::Common::json]]?
      counts || {}
    end
  end
end
