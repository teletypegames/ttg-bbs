# frozen_string_literal: true

require 'time'

module TTG
  module PrivateMessage
    # The letters on the Central: who may write to whom, how often, and the
    # boxes. Accounts only; a letter to an account that blocked the writer,
    # or to a banned one, is refused as if there were no such account.
    class Store
      # Seconds between two letters of an account.
      GAP = 30
      # An account's letters in a day.
      DAILY = 50
      # The longest subject and body.
      MAX = { subject: 60, body: 4000 }.freeze #: limits

      # A store in the Sequel::Database +db+, with +accounts+ (the Central's
      # Rubbs::Common::Auth::Directory) to find a recipient by name.
      def initialize(db, accounts)
        @db       = db
        @accounts = accounts
      end

      # A letter of +actor+ (an account) to +to+ (a name) from +board+:
      # +{ id: }+, or +:guest+, +:unknown_account+, +:empty+, +:too_soon+,
      # +:limited+.
      def write(actor, board:, to:, subject: '', body: '', reply_to: nil)
        return :guest if actor.guest?

        body = Rubbs::Common::Text.clean(body).strip[0, MAX[:body]] #: String
        return :empty if body.empty?

        recipient = reachable(to, actor) or return :unknown_account
        problem = limit(actor) and return problem
        { id: @db[:messages].insert(letter(actor, board, recipient, subject, body, reply_to)) }
      end

      # The letters to +actor+, newest first: +{ letters: }+ (no body).
      def inbox(actor, before: nil, limit: 30) = box(:to_account_id, :deleted_by_recipient, actor, before, limit)

      # The letters of +actor+, newest first: +{ letters: }+ (no body).
      def outbox(actor, before: nil, limit: 30) = box(:from_account_id, :deleted_by_sender, actor, before, limit)

      # Letter +id+ of +actor+'s (to or from them), marked read when it is to
      # them: +{ letter: }+ or +:unknown+.
      def read(actor, id)
        row = mine(actor, id).first or return :unknown
        @db[:messages].where(id: row[:id]).update(read_at: now) if row[:to_account_id] == actor.id && row[:read_at].nil?
        { letter: row }
      end

      # Deletes letter +id+ from +actor+'s box (from both of them, when
      # +actor+ wrote it to themselves): +:ok+ or +:unknown+.
      def delete(actor, id)
        row = mine(actor, id).first or return :unknown
        flags = {} #: Hash[Symbol, Integer]
        flags[:deleted_by_recipient] = 1 if row[:to_account_id] == actor.id
        flags[:deleted_by_sender]    = 1 if row[:from_account_id] == actor.id
        @db[:messages].where(id: row[:id]).update(flags)
        :ok
      end

      # The unread letters to +actor+: +{ count: }+.
      def unread(actor) = { count: unread_letters(actor).count }

      # What to tell +actor+ of at a sign-in: +{ news:, newest: }+, the count
      # of the unread letters when the newest of them came after the last
      # one #told, else 0, and the id of that newest.
      def notify(actor)
        newest = unread_letters(actor).max(:id) or return { news: 0, newest: nil }
        told = @db[:message_notices].where(account_id: actor.id).get(:last_id).to_i
        return { news: 0, newest: newest } if newest <= told

        { news: unread_letters(actor).count, newest: newest }
      end

      # +actor+ was told of the letters up to the id +last_id+ (#notify): +:ok+.
      def told(actor, last_id)
        last_id = [last_id.to_i, @db[:message_notices].where(account_id: actor.id).get(:last_id).to_i].max
        @db[:message_notices].insert_conflict(:replace).insert(account_id: actor.id, last_id: last_id)
        :ok
      end

      # +actor+ takes no more letters from +name+ (+:ok+, +:unknown_account+),
      # or, with +on: false+, takes them again.
      def block(actor, name, on: true)
        other = @accounts&.find(name.to_s) or return :unknown_account
        rows = @db[:message_blocks]
        if on
          rows.insert_conflict.insert(account_id: actor.id, blocked_id: other.id)
        else
          rows.where(account_id: actor.id, blocked_id: other.id).delete
        end
        :ok
      end

      private

      def reachable(name, actor)
        accounts = @accounts or return nil
        found = accounts.find(name.to_s) or return nil
        return nil if accounts.resolve(found.id) == :banned
        return nil if @db[:message_blocks].where(account_id: found.id, blocked_id: actor.id).any?

        found
      end

      def letter(actor, board, recipient, subject, body, reply_to)
        {
          created_at:      now,
          board:           board.to_s,
          from_account_id: actor.id,
          from_name:       actor.name.to_s,
          to_account_id:   recipient.id,
          to_name:         recipient.name,
          subject:         Rubbs::Common::Text.line(subject)[0, MAX[:subject]], #: String
          body:            body,
          reply_to:        reply_to&.to_i
        }
      end

      def limit(actor)
        mine = @db[:messages].where(from_account_id: actor.id)
        return :too_soon if mine.where(Sequel[:created_at] > ago(GAP)).any?

        mine.where(Sequel[:created_at] > ago(86_400)).count >= DAILY ? :limited : nil
      end

      def box(column, deleted, actor, before, limit)
        rows = @db[:messages].where(column => actor.id, deleted => 0).reverse(:id).limit(limit.to_i.clamp(1, 100))
        rows = rows.where(Sequel[:id] < before.to_i) if before
        { letters: rows.select(:id, :created_at, :board, :from_name, :to_name, :subject, :read_at, :reply_to).all }
      end

      def mine(actor, id)
        @db[:messages].where(id: id.to_i).where(
          Sequel.|( # steep:ignore NoMethod
            { to_account_id: actor.id, deleted_by_recipient: 0 },
            { from_account_id: actor.id, deleted_by_sender: 0 }
          )
        )
      end

      def unread_letters(actor) = @db[:messages].where(to_account_id: actor.id, read_at: nil, deleted_by_recipient: 0)

      def ago(seconds) = (Time.now.utc - seconds).iso8601

      def now = Time.now.utc.iso8601
    end
  end
end
