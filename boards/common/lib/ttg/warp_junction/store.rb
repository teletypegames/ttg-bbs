# frozen_string_literal: true

require 'digest'
require 'securerandom'
require 'time'

module TTG
  module WarpJunction
    # The leaderboard's data on the Central. A game is known by a token it
    # keeps on its disk (only its SHA-256 is stored); a code shown by the game
    # links the token to an account, and from then on the account's name
    # stands for the game's initials on the lists.
    class Store
      # The fields of a score (#record).
      RECORD = %i[token mode map initials score delivered frame caller_key].freeze
      # The modes of play with a list.
      MODES = %w[endless daily].freeze
      # Tokens one line may get in an hour.
      MINT_HOURLY = 5
      # Scores one game may send in an hour.
      TOKEN_HOURLY = 20
      # Scores one line may send in an hour.
      CALLER_HOURLY = 40
      # Minutes a code links.
      CODE_MINUTES = 30
      # The letters of a code: no 0/O or 1/I to mix up.
      CODE_LETTERS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'
      # The rows of a list at most.
      MAX_ROWS = 50

      # A store in the Sequel::Database +db+ (MIGRATIONS applied).
      def initialize(db, _accounts = nil)
        @db = db
      end

      # A new token for a game calling from +caller_key+: <tt>{ token: }</tt>,
      # or +:limited+.
      def mint(caller_key)
        return :limited if since(:wj_tokens, caller_key: caller_key.to_s) >= MINT_HOURLY

        token = SecureRandom.hex(8)
        @db[:wj_tokens].insert(token_hash: digest(token), created_at: now, caller_key: caller_key.to_s)
        { token: token }
      end

      # What the board knows of +token+: <tt>{ name: }</tt>, the name of the
      # account it is linked to or +nil+; +:unknown_token+.
      def hello(token)
        row = token_row(token) or return :unknown_token
        { name: row[:account] }
      end

      # A score the board has checked: <tt>{ rank: }</tt>, the place of the
      # game on its list; +:unknown_token+, +:bad_score+ or +:limited+.
      def record(token:, mode:, map:, initials:, score:, delivered:, frame:, caller_key: nil)
        row = token_row(token) or return :unknown_token
        return :bad_score unless MODES.include?(mode.to_s) && initials.to_s.match?(/\A[A-Z]{3}\z/)
        return :limited if limited?(row[:token_hash], caller_key)

        @db[:wj_scores].insert(
          created_at: now,
          mode:       mode.to_s,
          map:        map.to_i,
          initials:   initials.to_s,
          token_hash: row[:token_hash],
          score:      score.to_i,
          delivered:  delivered.to_i,
          frame:      frame.to_i,
          caller_key: caller_key.to_s
        )
        { rank: rank(mode.to_s, map, row[:token_hash]) }
      end

      # The best game of each player on the list of +mode+ (on +map+, all
      # maps of the endless shift when +nil+), best first:
      # <tt>{ rows: }</tt> of +rank+, +name+, +account+ (whether the name is
      # an account's), +initials+ (typed in the game), +score+ and
      # +delivered+.
      def top(mode, map = nil, limit = 10)
        rows = best(mode.to_s, map).limit(limit.to_i.clamp(1, MAX_ROWS)).all
        { rows: rows.each_with_index.map { |r, i| present(r, i + 1) } }
      end

      # A code that links the game of +token+ to the account that types it
      # in within CODE_MINUTES: <tt>{ code: }</tt>, or +:unknown_token+.
      def pair(token)
        row  = token_row(token) or return :unknown_token
        code = Array.new(6) { CODE_LETTERS[SecureRandom.random_number(CODE_LETTERS.size)] }.join
        @db[:wj_tokens].where(token_hash: row[:token_hash])
          .update(code: code, code_until: (Time.now.utc + (CODE_MINUTES * 60)).iso8601)
        { code: code }
      end

      # Links the game whose code is +code+ to +actor+'s account: +:ok+,
      # +:login_needed+ or +:unknown_code+.
      def redeem(actor, code)
        return :login_needed unless actor.account?

        code = code.to_s.upcase.delete('^A-Z0-9')
        rows = @db[:wj_tokens].where(code: code).where(Sequel[:code_until] > Time.now.utc.iso8601)
        return :unknown_code if code.empty? || rows.none?

        rows.update(account_id: actor.id, account: actor.name.to_s, code: nil, code_until: nil)
        :ok
      end

      private

      def best(mode, map)
        scope = @db[:wj_scores].where(mode: mode)
        scope = scope.where(map: map.to_i) unless map.nil? || map.to_s.empty?
        order = [Sequel.desc(:score), :id]
        place = Sequel.function(:row_number).over(partition: :token_hash, order: order)
        scope.select_append(place.as(:place)).from_self.where(place: 1).reverse(:score).order_append(:id)
      end

      def rank(mode, map, token_hash)
        list = best(mode, mode == 'daily' ? map : nil)
        mine = list.where(token_hash: token_hash).first or return nil
        list.where((Sequel[:score] > mine[:score]) | ((Sequel[:score] =~ mine[:score]) & (Sequel[:id] < mine[:id]))).count + 1
      end

      def present(row, rank)
        name = @db[:wj_tokens].where(token_hash: row[:token_hash]).get(:account)
        {
          rank:      rank,
          name:      name || row[:initials],
          account:   !name.nil?,
          initials:  row[:initials],
          score:     row[:score],
          delivered: row[:delivered]
        }
      end

      def token_row(token)
        return nil unless token.to_s.match?(/\A\h{16}\z/)

        @db[:wj_tokens].where(token_hash: digest(token.to_s.downcase)).first
      end

      def limited?(token_hash, caller_key)
        since(:wj_scores, token_hash: token_hash) >= TOKEN_HOURLY ||
          (caller_key && since(:wj_scores, caller_key: caller_key.to_s) >= CALLER_HOURLY)
      end

      def since(table, **where) = @db[table].where(**where).where(Sequel[:created_at] > (Time.now.utc - 3600).iso8601).count

      def digest(token) = Digest::SHA256.hexdigest(token)

      def now = Time.now.utc.iso8601
    end
  end
end
