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
      op(:enable) { |actor, handle: nil, **| account(actor) { store.enable(actor, handle: handle) } }
      op(:disable) { |actor, **| account(actor) { store.disable(actor) } }
      op(:arcade) { |actor, on: false, **| account(actor) { store.arcade(actor, on: on == true) } }
      op(:ask) do |actor, kind: '', text: nil, target: nil, visibility: 'public', reply_to: nil, **|
        account(actor) { store.ask(actor, kind: kind, text: text, target: target, visibility: visibility, reply_to: reply_to) }
      end
      op(:inbox) { |actor, before: nil, limit: 20, **| account(actor) { store.inbox(actor, before: before, limit: limit) } }
      op(:read) { |actor, id: 0, **| account(actor) { store.read(actor, id) } }
      op(:following) { |actor, **| account(actor) { store.following(actor) } }
      op(:counts, actor: false) { |_, paths: [], **| store.counts(paths) }

      op(:pending, actor: false) { |_, after: 0, **| host { store.pending(after: after) } }
      op(:answer, actor: false) { |_, id: 0, result: 'ok', detail: nil, **|
        host {
          store.answer(id, result: result, detail: detail)
        }
      }
      op(:deliver, actor: false) do |_, **fields|
        host { store.deliver(**fields.slice(:account_id, :object_uri, :text, :author, :kind, :author_name, :url, :visibility)) }
      end
      op(:withdraw, actor: false) { |_, object_uri: '', **| host { store.withdraw(object_uri) } }
      op(:follows, actor: false) do |_, account_id: 0, follows: [], followers: 0, **|
        host { store.follows(account_id: account_id, follows: follows, followers: followers) }
      end
      op(:store_counts, actor: false) { |_, rows: [], **| host { store.store_counts(rows) } }
      op(:events, actor: false) { |_, after: nil, **| host { Events.new(database, context.databases).since(after) } }

      # A service on the Central's +context+.
      def initialize(context)
        super
        @store = Store.new(database)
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
    def self.counts(paths) = central.call(:counts, nil, paths: Array(paths))['counts'] || {}
  end
end
