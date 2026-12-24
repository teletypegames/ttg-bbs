# frozen_string_literal: true

require 'time'
require 'uri'
require_relative 'public_profile/store'
require_relative 'public_profile/screen'

module TTG
  # The public page of an account on the web (bbsweb, <tt>/u/<name></tt>),
  # for the accounts that say yes. It lives on the Central (TTG Gate BBS) as
  # Service; the boards switch it in the caller's profile (Screen), and
  # teletypegames.org asks it for the page (+show+).
  #
  #   TTG::PublicProfile.open(session)    # the switch, on either face
  module PublicProfile
    # The table on the Central.
    MIGRATIONS = [
      <<~SQL
        CREATE TABLE public_profiles (
          account_id INTEGER PRIMARY KEY,
          enabled    INTEGER NOT NULL DEFAULT 0,
          updated_at TEXT NOT NULL
        );
      SQL
    ].freeze

    # The domain of the network's fediverse addresses (TTG::Fediverse).
    DOMAIN = ENV.fetch('TTG_FEDIVERSE_DOMAIN', 'bbs.teletypegames.org')

    # The address of a page; <tt>%<name>s</tt> is the account's name.
    URL = ENV.fetch('TTG_PUBLIC_PROFILE_URL', 'https://bbsweb.teletypegames.org/u/%<name>s')

    # The public profiles as a service of the Central, on <tt>/profile</tt>.
    # The accounts' ops: +me+, +set+ (+on+); anyone's: +show+ (+name+), the
    # page or +not_found+.
    class Service < Rubbs::Common::Central::Service
      path     '/profile'
      database :profile, MIGRATIONS

      op(:me) { |actor, **| account(actor) { profile_store.me(actor) } }
      op(:set) do |actor, on: false, **|
        # @type var on: Rubbs::Common::json
        account(actor) { profile_store.set(actor, on: on == true) }
      end
      op(:show, actor: false) do |_, name: '', **|
        # @type var name: _ToS
        next :not_found if context.accounts.nil?

        profile_store.show(Rubbs::Common::Auth::AccountModel.named(name.to_s))
      end

      # A service on the Central's +context+.
      def initialize(context)
        super
        database = self.database #: Sequel::Database
        @profile_store = Store.new(database, databases: context.databases)
      end

      # The Store.
      attr_reader :profile_store

      private

      def account(actor) = actor.account? ? yield : :accounts_only
    end

    # The public profile service on this board (a Rubbs::Common::Central::Proxy of Service).
    def self.central = Rubbs.central(Service)

    # The address of the page of the account +name+.
    def self.url(name) = format(URL, name: URI.encode_www_form_component(name.to_s).gsub('+', '%20'))

    # Shows the switch of the caller on +session+ (Screen). Returns +nil+.
    def self.open(session) = Screen.new(session).run
  end
end
