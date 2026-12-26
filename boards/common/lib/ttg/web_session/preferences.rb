# frozen_string_literal: true

require 'json'

module TTG
  module WebSession
    # What an account keeps for the web (bbsweb's list of boards), one row an
    # account beside its sessions on the Central: its favourite boards, the
    # boards it dialled last from there, and how the pages show (the size of
    # the text, more contrast, the CRT's scanlines).
    class Preferences
      # The most favourites an account keeps.
      FAVOURITES = 50
      # How many of the last dialled boards are kept.
      RECENT = 6
      # The sizes of the text.
      TEXTS = %w[normal large larger].freeze
      # No boards.
      NONE = Array.new(0) { '' }.freeze
      # What an account that never chose has.
      DEFAULTS = { favourites: NONE, recent: NONE, text: 'normal', contrast: false, scanlines: true }.freeze

      # The preferences in the Sequel::Database +database+ (MIGRATIONS
      # applied), their time from +clock+ (a callable giving a Time).
      def initialize(database, clock: -> { Time.now })
        @database = database
        @clock    = clock
      end

      # The preferences of the account +id+: every key of DEFAULTS.
      def of(id)
        kept = rows.where(account_id: id).get(:data)
        kept ? DEFAULTS.merge(JSON.parse(kept.to_s, symbolize_names: true).slice(*DEFAULTS.keys)) : DEFAULTS
      end

      # Changes the preferences of the account +id+ by +changes+ (a Hash with
      # Symbol keys, any of DEFAULTS; +recent+ can only be emptied). Returns
      # them all, or +:invalid+ when one of them is not a value it may have;
      # nothing changes then.
      def change(id, changes)
        known = changes.slice(*DEFAULTS.keys)
        valid = known.keys.zip(known.map { |key, value| checked(key, value) }).to_h
        return :invalid if valid.empty? || valid.value?(nil)

        write(id) { |kept| kept.merge(valid) }
      end

      # Puts +board+ first among the last dialled of the account +id+.
      # Returns the preferences.
      def dialled(id, board)
        write(id) { |kept| kept.merge(recent: [board, *(kept[:recent] - [board])].first(RECENT)) }
      end

      private

      def rows = @database[:web_preferences]

      def write(id)
        @database.transaction do
          changed = yield(of(id))
          row = { data: JSON.generate(changed), updated_at: @clock.call.to_i }
          rows.insert(row.merge(account_id: id)) if rows.where(account_id: id).update(row).zero?
          changed
        end
      end

      def checked(key, value)
        case key
        when :favourites then boards(value)
        when :recent then value == NONE ? NONE : nil
        when :text then TEXTS.find { |text| text == value }
        else [true, false].find { |flag| flag == value }
        end
      end

      def boards(value)
        return nil unless value.is_a?(Array) && value.length <= FAVOURITES

        value.uniq if value.all? { |board| board.is_a?(String) && BOARD.match?(board) }
      end
    end
  end
end
