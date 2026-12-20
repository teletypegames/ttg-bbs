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
      # cursors), oldest first, at most LIMIT: +{ events:, after: }+, +after+
      # the cursors for the next call, past the events told and no further.
      # A first call (no cursors) answers none and the cursors of now.
      def since(after = {})
        after  = (after || {}).transform_keys(&:to_s)
        cursor = { 'badges' => after['badges'], 'hunt' => after['hunt'], 'records' => after['records'] }
        return { events: [], after: latest } if cursor.values.all?(&:nil?)

        streams = { 'badges' => badges(cursor), 'hunt' => hunts(cursor), 'records' => records(cursor) }
        { events: take(streams, cursor), after: cursor }
      end

      private

      def take(streams, cursor)
        events = [] #: Array[event]
        in_order(streams).each do |item|
          break if events.size >= LIMIT

          cursor[item[:stream]] = item[:position]
          events << item[:event] if item[:event]
        end
        events
      end

      def in_order(streams)
        bound = streams.values.select { |items| items.size >= LIMIT }.map { |items| items.last[:at] }.min
        items = streams.flat_map do |key, list|
          list.map do |item|
            item.merge(stream: key) #: stream_item
          end
        end
        items = items.sort_by.with_index { |item, index| [item[:at], index] }
        bound ? items.take_while { |item| item[:at] <= bound } : items
      end

      def yes = @yes ||= @people[:fedi_people].where(events: 1).to_hash(:account_id, :name)

      def badges(cursor)
        fresh(cursor, 'badges', :badges, :badge_awards, :awarded_at).map do |row|
          next item(row, row[:awarded_at]) unless yes.key?(row[:account_id])

          badge = [row[:badge], row[:tier]].reject { |part| part.to_s.empty? }.join(' ').tr('_', ' ')
          item(row, row[:awarded_at], event(
                                        "badge:#{row[:account_id]}:#{row[:badge]}:#{row[:tier]}",
                                        row[:awarded_at],
                                        row[:account_id],
                                        "won the #{badge} badge on #{row[:board]}"
                                      ))
        end
      end

      def hunts(cursor)
        fresh(cursor, 'hunt', :hunt, :hunt_finishes, :finished_at).map do |row|
          next item(row, row[:finished_at]) unless yes.key?(row[:account_id])

          count = row[:hints].to_i
          hints = count.zero? ? 'without a hint' : "with #{count} hint#{'s' unless count == 1}"
          item(row, row[:finished_at], event(
                                         "hunt:#{row[:account_id]}:#{row[:hunt]}",
                                         row[:finished_at],
                                         row[:account_id],
                                         "finished The Hunt (#{row[:hunt]}) #{hints}"
                                       ))
        end
      end

      def records(cursor)
        db = @databases[:warp_junction] or return []
        fresh(cursor, 'records', :warp_junction, :wj_scores, :id).map do |row|
          item(row, Time.parse(row[:created_at]).to_i, record(db, row))
        end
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

      def item(row, at, event = nil) = { at: at, position: [row[:column], row[:position]], event: event }

      def fresh(cursor, key, database, table, column)
        db = @databases[database] or return []
        value, position = cursor[key].is_a?(Array) ? cursor[key].map(&:to_i) : [cursor[key].to_i, nil] #: Array[Integer?]
        later = Sequel[column] > value
        later = Sequel.|(later, Sequel.&({ column => value }, Sequel[:rowid] > position)) if position # steep:ignore NoMethod
        rows = db[table].select_all(table).select_append(Sequel[column].as(:column), Sequel[:rowid].as(:position))
        rows.where(later).order(column, :rowid).limit(LIMIT).all
      end

      def event(key, at, account, text) = { key: key, at: at, kind: key[/\A[a-z]+/], name: yes[account], text: text }

      def latest
        {
          badges:  last(:badges, :badge_awards, :awarded_at),
          hunt:    last(:hunt, :hunt_finishes, :finished_at),
          records: last(:warp_junction, :wj_scores, :id)
        }
      end

      def last(database, table, column)
        db  = @databases[database] or return [0, 0]
        row = db[table].select(Sequel[column].as(:column), Sequel[:rowid].as(:position)).reverse(column, :rowid).first
        row ? [row[:column], row[:position]] : [0, 0]
      end
    end
  end
end
