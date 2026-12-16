# frozen_string_literal: true

module TTG
  module Fediverse
    # What happened on the network worth telling on the arcade: badges won,
    # hunts finished, Warp Junction records — read from the Central's own
    # databases (+badges+, +hunt+, +warp_junction+), only of the accounts
    # that said yes (Store#arcade).
    class Events
      # Events in one answer.
      LIMIT = 50

      # The events of the Central's databases +databases+ (a Hash by name)
      # and +people+ (the Sequel::Database of the Store).
      def initialize(people, databases)
        @people    = people
        @databases = databases
      end

      # The events after +after+ (a Hash of +badges+, +hunt+ and +records+
      # cursors), oldest first: +{ events:, after: }+, +after+ the cursors
      # for the next call. A first call (no cursors) answers none and the
      # cursors of now.
      def since(after = {})
        after  = (after || {}).transform_keys(&:to_s)
        cursor = { 'badges' => after['badges'], 'hunt' => after['hunt'], 'records' => after['records'] }
        return { events: [], after: latest } if cursor.values.all?(&:nil?)

        events = badges(cursor) + hunts(cursor) + records(cursor)
        { events: events.sort_by { |event| event[:at] }.first(LIMIT), after: cursor }
      end

      private

      def yes = @yes ||= @people[:fedi_people].where(events: 1).to_hash(:account_id, :name)

      def badges(cursor)
        fresh(cursor, 'badges', :badges, :badge_awards, :awarded_at).map do |row|
          badge = [row[:badge], row[:tier]].reject { |part| part.to_s.empty? }.join(' ').tr('_', ' ')
          event(
            "badge:#{row[:account_id]}:#{row[:badge]}:#{row[:tier]}",
            row[:awarded_at],
            row[:account_id],
            "won the #{badge} badge on #{row[:board]}"
          )
        end
      end

      def hunts(cursor)
        fresh(cursor, 'hunt', :hunt, :hunt_finishes, :finished_at).map do |row|
          count = row[:hints].to_i
          hints = count.zero? ? 'without a hint' : "with #{count} hint#{'s' unless count == 1}"
          event(
            "hunt:#{row[:account_id]}:#{row[:hunt]}",
            row[:finished_at],
            row[:account_id],
            "finished The Hunt (#{row[:hunt]}) #{hints}"
          )
        end
      end

      def records(cursor)
        db = @databases[:warp_junction] or return []
        fresh(cursor, 'records', :warp_junction, :wj_scores, :id, all: true).filter_map { |row| record(db, row) }
      end

      def record(db, row)
        account = db[:wj_tokens].where(token_hash: row[:token_hash]).get(:account_id)
        return nil unless yes.key?(account) && best?(db, row)

        event(
          "record:#{row[:id]}",
          Time.parse(row[:created_at]).to_i,
          account,
          "set the Warp Junction record of #{row[:mode]} map #{row[:map]}: #{row[:score]} points"
        )
      end

      def best?(db, row)
        db[:wj_scores].where(
          mode: row[:mode],
          map:  row[:map]
        ).where(Sequel[:id] < row[:id]).where(Sequel[:score] >= row[:score]).none?
      end

      def fresh(cursor, key, database, table, column, all: false)
        db = @databases[database] or return []
        rows = db[table].where(Sequel[column] > cursor[key].to_i).order(column).limit(LIMIT).all
        cursor[key] = rows.last[column] unless rows.empty?
        all ? rows : rows.select { |row| yes.key?(row[:account_id]) }
      end

      def event(key, at, account, text) = { key: key, at: at, kind: key[/\A[a-z]+/], name: yes[account], text: text }

      def latest
        {
          badges:  @databases[:badges]&.[](:badge_awards)&.max(:awarded_at).to_i,
          hunt:    @databases[:hunt]&.[](:hunt_finishes)&.max(:finished_at).to_i,
          records: @databases[:warp_junction]&.[](:wj_scores)&.max(:id).to_i
        }
      end
    end
  end
end
