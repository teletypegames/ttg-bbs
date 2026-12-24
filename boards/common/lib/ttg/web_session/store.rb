# frozen_string_literal: true

require 'digest'
require 'securerandom'

module TTG
  module WebSession
    # What the Central (TTG Gate BBS) keeps of the web sessions: one row a
    # signed-in browser, found by the digest of its token (the token itself
    # is only ever in the browser's cookie), with the account, when it was
    # opened and last used, when it ends and the browser's name. A session
    # lives TTL seconds from its last use.
    class Store
      # Seconds a session lives after its last use (30 days).
      TTL = 30 * 24 * 3600
      # The most sessions an account keeps; opening one more drops the oldest.
      LIMIT = 20
      # The longest browser name kept.
      AGENT = 120

      # A store in the Sequel::Database +database+ (MIGRATIONS applied), its
      # time from +clock+ (a callable giving a Time).
      def initialize(database, clock: -> { Time.now })
        @database = database
        @clock    = clock
      end

      # Opens a session of the account +id+ for the browser +agent+: the
      # token (to keep in the browser) and when it ends,
      # <tt>{ token:, expires: }</tt>. Drops the account's oldest sessions
      # over LIMIT.
      def open(id, agent: '')
        token = SecureRandom.urlsafe_base64(32)
        now   = @clock.call.to_i
        row = { digest: digest(token), account_id: id, created_at: now, used_at: now, expires_at: now + TTL }
        sessions.insert(row.merge(agent: agent.to_s[0, AGENT].to_s))
        prune(id)
        { token: token, expires: now + TTL }
      end

      # The account id of the session of +token+, its life renewed, or +nil+
      # when there is none or it ended.
      def find(token)
        row = live(token).first or return nil
        now = @clock.call.to_i
        live(token).update(used_at: now, expires_at: now + TTL)
        row[:account_id]
      end

      # When the session of +token+ ends (epoch seconds), or +nil+.
      def expires(token) = live(token).get(:expires_at)

      # Closes the session of +token+. Returns how many there were (0 or 1).
      def close(token) = sessions.where(digest: digest(token)).delete

      # How many live sessions the account +id+ has.
      def count(id) = sessions.where(account_id: id).where(Sequel[:expires_at] > @clock.call.to_i).count

      # Closes every session of the account +id+. Returns how many there were.
      def close_all(id) = sessions.where(account_id: id).delete

      # Deletes the sessions that ended. Returns how many.
      def sweep = sessions.where(Sequel[:expires_at] <= @clock.call.to_i).delete

      private

      def sessions = @database[:web_sessions]

      def live(token)
        sessions.where(digest: digest(token)).where(Sequel[:expires_at] > @clock.call.to_i)
      end

      def digest(token) = Digest::SHA256.hexdigest(token.to_s)

      def prune(id)
        over = sessions.where(account_id: id).reverse(:used_at, :created_at).offset(LIMIT).select_map(:digest)
        sessions.where(digest: over).delete unless over.empty?
      end
    end
  end
end
