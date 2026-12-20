# frozen_string_literal: true

module TTG
  module PrivateMessage
    # The letters as a service of the Central, on <tt>/messages</tt>, for
    # accounts only. Ops: +write+ (+to+, +subject+, +body+, +reply_to+),
    # +inbox+ and +outbox+ (+before+, +limit+), +read+ and +delete+ (+id+),
    # +unread+, +notify+ (the unread letters when a new one came since the
    # account was last told, and the newest), +told+ (+last_id+, the newest
    # the account was told of), +block+ and +unblock+ (+name+).
    class Service < Rubbs::Common::Central::Service
      path     '/messages'
      database :messages, MIGRATIONS

      op(:write) do |actor, to: '', subject: '', body: '', reply_to: nil, **|
        # @type var to: _ToS
        # @type var subject: _ToS
        # @type var body: _ToS
        # @type var reply_to: _ToI?
        store.write(actor, board: asker, to: to, subject: subject, body: body, reply_to: reply_to)
      end
      op(:inbox) do |actor, before: nil, limit: 30, **|
        # @type var before: _ToI?
        # @type var limit: _ToI
        account(actor) { store.inbox(actor, before: before, limit: limit) }
      end
      op(:outbox) do |actor, before: nil, limit: 30, **|
        # @type var before: _ToI?
        # @type var limit: _ToI
        account(actor) { store.outbox(actor, before: before, limit: limit) }
      end
      op(:read) do |actor, id:, **|
        # @type var id: _ToI
        account(actor) { store.read(actor, id) }
      end
      op(:delete) do |actor, id:, **|
        # @type var id: _ToI
        account(actor) { store.delete(actor, id) }
      end
      op(:unread) { |actor, **| account(actor) { store.unread(actor) } }
      op(:notify) { |actor, **| account(actor) { store.notify(actor) } }
      op(:told) do |actor, last_id: 0, **|
        # @type var last_id: _ToI
        account(actor) { store.told(actor, last_id) }
      end
      op(:block) do |actor, name:, **|
        # @type var name: _ToS
        account(actor) { store.block(actor, name) }
      end
      op(:unblock) do |actor, name:, **|
        # @type var name: _ToS
        account(actor) { store.block(actor, name, on: false) }
      end

      # A service on the Central's +context+.
      def initialize(context)
        super
        db = database #: Sequel::Database
        @store = Store.new(db, context.accounts)
      end

      # The Store.
      attr_reader :store

      private

      def account(actor) = actor.guest? ? :guest : yield
    end
  end
end
