# frozen_string_literal: true

require_relative 'warp_junction/store'

module TTG
  # The leaderboard of Warp Junction, the Teletype Games hyperspace traffic
  # game for the Commodore 64: the scores of its endless shift and daily
  # challenge, the tokens the games keep, and the codes that link a game to
  # an account. It lives on the Central (TTG Gate BBS) as a
  # Rubbs::Common::Central::Service; only Warp Junction BBS writes to it,
  # after it played the game's replay through again (its +wj verify+).
  module WarpJunction
    # The board that writes scores, tokens and codes.
    BOARD = 'warp-junction-bbs'

    # The leaderboard's tables on the Central.
    MIGRATIONS = [
      <<~SQL
        CREATE TABLE wj_tokens (
          token_hash TEXT PRIMARY KEY,
          created_at TEXT NOT NULL,
          caller_key TEXT,
          account_id INTEGER,
          account    TEXT,
          code       TEXT,
          code_until TEXT
        );
        CREATE INDEX wj_tokens_caller ON wj_tokens (caller_key, created_at);
        CREATE INDEX wj_tokens_code ON wj_tokens (code);
        CREATE TABLE wj_scores (
          id         INTEGER PRIMARY KEY,
          created_at TEXT NOT NULL,
          mode       TEXT NOT NULL,
          map        INTEGER NOT NULL,
          initials   TEXT NOT NULL,
          token_hash TEXT NOT NULL,
          score      INTEGER NOT NULL,
          delivered  INTEGER NOT NULL,
          frame      INTEGER NOT NULL,
          caller_key TEXT
        );
        CREATE INDEX wj_scores_board ON wj_scores (mode, map, score);
        CREATE INDEX wj_scores_token ON wj_scores (token_hash, created_at);
        CREATE INDEX wj_scores_caller ON wj_scores (caller_key, created_at);
      SQL
    ].freeze

    # The leaderboard as a service of the Central, on <tt>/warp_junction</tt>.
    # Ops (the board's own, from Warp Junction BBS, unless marked):
    #
    # [mint]   +caller_key+: a new token for a game, <tt>{ token: }</tt>
    # [hello]  +token+: <tt>{ name: }</tt>, the linked account's name or nil
    # [record] +token+, +mode+, +map+, +initials+, +score+, +delivered+,
    #          +frame+, +caller_key+: <tt>{ rank: }</tt>
    # [top]    (anyone) +mode+, +map+, +limit+: <tt>{ rows: }</tt>
    # [pair]   +token+: a code to link the game, <tt>{ code: }</tt>
    # [redeem] (an account) +code+: links the game to the caller's account
    class Service < Rubbs::Common::Central::Service
      path     '/warp_junction'
      database :warp_junction, MIGRATIONS

      op(:mint, actor: false) do |_, caller_key: nil, **|
        # @type var caller_key: _ToS?
        own { store.mint(caller_key) }
      end
      op(:hello, actor: false) do |_, token: '', **|
        # @type var token: _ToS
        own { store.hello(token) }
      end
      op(:record, actor: false) do |_, **fields|
        # @type var fields: Hash[Symbol, Rubbs::Common::json]
        own { store.record(**fields.slice(*Store::RECORD)) } # steep:ignore InsufficientKeywordArguments
      end
      op(:top, actor: false) do |_, mode: 'endless', map: nil, limit: 10, **|
        # @type var mode: _ToS
        # @type var map: Store::map
        # @type var limit: _ToI
        store.top(mode, map, limit)
      end
      op(:pair, actor: false) do |_, token: '', **|
        # @type var token: _ToS
        own { store.pair(token) }
      end
      op(:redeem) do |actor, code: '', **|
        # @type var code: _ToS
        store.redeem(actor, code)
      end

      # A service on the Central's +context+.
      def initialize(context)
        super
        db     = database #: Sequel::Database
        @store = Store.new(db, context.accounts)
      end

      # The Store.
      attr_reader :store

      private

      # The answer of the block when Warp Junction BBS asks, +:forbidden+ else.
      def own = asker == BOARD ? yield : :forbidden
    end

    # The leaderboard on this board (a Rubbs::Common::Central::Proxy of Service).
    def self.board = Rubbs.central(Service)
  end
end
