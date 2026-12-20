# frozen_string_literal: true

module TTG
  module Bulletin
    # The bulletin as a service of the Central, on <tt>/bulletin</tt>, for
    # accounts only. Ops: +today+, the lines of the day (TTG::Bulletin.lines)
    # and the day, no lines once the account saw them that day; +seen+
    # (+day+), the account saw the lines of +day+.
    class Service < Rubbs::Common::Central::Service
      path     '/bulletin'
      database :bulletin, MIGRATIONS

      op(:today) { |actor, **| actor.guest? ? :guest : today(actor) }
      op(:seen) do |actor, day: '', **|
        # @type var day: _ToS
        actor.guest? ? :guest : seen(actor, day)
      end

      # The lines of the day for +actor+ (an account) until it saw them that
      # day (#seen): +{ lines:, day: }+.
      def today(actor, at: Time.now)
        day = at.strftime('%Y-%m-%d')
        db  = database #: Sequel::Database
        return { lines: [], day: day } if db[:bulletin_seen].where(account_id: actor.id).get(:day) == day

        { lines: Bulletin.lines(at), day: day }
      end

      # +actor+ (an account) saw the lines of +day+ (<tt>YYYY-MM-DD</tt>): +:ok+ or +:bad_day+.
      def seen(actor, day)
        return :bad_day unless day.to_s.match?(/\A\d{4}-\d{2}-\d{2}\z/)

        db = database #: Sequel::Database
        db[:bulletin_seen].insert_conflict(:replace).insert(account_id: actor.id, day: day.to_s)
        :ok
      end
    end
  end
end
