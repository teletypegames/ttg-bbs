# frozen_string_literal: true

module TTG
  module PublicProfile
    # What the Central (TTG Gate BBS) keeps of the public profiles: which
    # accounts said yes, and what their page shows. The page is built from
    # what the network already knows of the account: its name, since when it
    # is a member, its public roles, its badges and its fediverse address.
    class Store
      # The roles a page may show; any other (sysop, grafana…) stays off it.
      ROLES = %w[member blogger wiki-supervisor].freeze

      # A store in the Sequel::Database +database+ (MIGRATIONS applied); the badges
      # and the fediverse are read from +databases+ (by name, as the
      # Central's Rubbs::Common::Central::Service::Context gives them) with
      # the badges of +catalog+.
      def initialize(database, databases: {}, catalog: Rubbs::Common::Badges.catalog)
        @database  = database
        @databases = databases
        @catalog   = catalog
      end

      # Whether +actor+'s page is on: +{ enabled: }+.
      def me(actor) = { enabled: enabled?(actor.id) }

      # Puts +actor+'s page on or off (+on+): +{ enabled: }+.
      def set(actor, on:)
        row = { enabled: on ? 1 : 0, updated_at: Time.now.utc.iso8601 }
        @database[:public_profiles].insert_conflict(target: :account_id, update: row).insert(row.merge(account_id: actor.id))
        { enabled: on }
      end

      # Whether the account of +id+ has its page on.
      def enabled?(id) = @database[:public_profiles].where(account_id: id, enabled: 1).any?

      # The page of +account+ (an Auth::AccountModel, or +nil+): +{ profile: }+
      # with +name+, +since+, +roles+, +badges+ and +fediverse+; +:not_found+
      # when there is no such account, it is banned or its page is off, the
      # same answer for each, so the page tells no more than that.
      def show(account)
        return :not_found if account.nil? || account.banned? || !enabled?(account.id)

        {
          profile: {
            name:      account.name.to_s,
            since:     account.created_at.to_s,
            roles:     account.roles & ROLES,
            badges:    badges(account.id),
            fediverse: fediverse(account.id)
          }
        }
      end

      private

      def badges(id)
        database = @databases[:badges] or return []

        awards = database[:badge_awards].where(account_id: id).order(:awarded_at).select_map(%i[badge tier awarded_at])
        awards.filter_map do |key, tier, awarded_at|
          badge = @catalog[key] or next
          shown = tier.to_s.empty? ? nil : tier.to_s
          {
            key:    badge.key,
            title:  badge.title,
            emblem: badge.emblem.to_s,
            color:  badge.tier_color(shown).to_s,
            board:  badge.board.to_s,
            tier:   shown,
            at:     awarded_at.to_i
          }
        end
      end

      def fediverse(id)
        database = @databases[:fediverse] or return nil

        handle = database[:fedi_people].where(account_id: id, enabled: 1).get(:handle)
        handle && "#{handle}@#{DOMAIN}"
      end
    end
  end
end
