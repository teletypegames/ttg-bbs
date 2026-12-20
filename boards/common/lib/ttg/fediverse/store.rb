# frozen_string_literal: true

require 'json'
require 'time'

module TTG
  module Fediverse
    # What the network keeps of the fediverse on the Central (TTG Gate BBS):
    # the accounts that said yes (a fediverse address, the arcade), what they
    # asked to send, what reached them, whom they follow, and the reactions
    # of the site's posts. The host (teletypegames.org) does the fediverse
    # side: it takes the requests, answers them and brings the posts in.
    # Its answers are the Symbols and Hashes of a Rubbs::Common::Central::Service op.
    class Store
      # A fediverse handle: lowercase letters, digits and <tt>_</tt>, not first.
      HANDLE = /\A[a-z0-9][a-z0-9_]{0,29}\z/
      # What an account may ask.
      KINDS = %w[post follow unfollow block].freeze
      # Who may see a post.
      VISIBILITIES = %w[public unlisted followers direct].freeze
      # The longest post.
      MAX = 500
      # Requests of one account in an hour.
      HOURLY = 20
      # Posts that reached one account and are kept.
      KEEP = 500

      # A store in the Sequel::Database +db+ (MIGRATIONS applied).
      def initialize(db)
        @db = db
      end

      # The account +actor+ on the fediverse: +{ person: }+ (+nil+ when it never said yes).
      def me(actor)
        person = @db[:fedi_people].where(account_id: actor.id).first
        { person: person && present_person(person), unread: unread(actor.id) }
      end

      # Gives +actor+'s account the fediverse address <tt>handle@bbs.teletypegames.org</tt>
      # (default: its name), or takes it back when it had one: +{ handle: }+,
      # +:bad_handle+ or +:handle_taken+.
      def enable(actor, handle: nil)
        handle = (handle.to_s.empty? ? actor.name.to_s : handle.to_s).downcase.gsub(/[^a-z0-9_]/, '_')[0, 30] #: String
        return :bad_handle unless HANDLE.match?(handle)
        return :handle_taken if @db[:fedi_people].where(handle: handle).exclude(account_id: actor.id).any?

        row = { name: actor.name.to_s, handle: handle, enabled: 1, updated_at: now }
        @db[:fedi_people].insert_conflict(target: :account_id, update: row).insert(row.merge(account_id: actor.id))
        { handle: handle }
      end

      # Takes +actor+'s fediverse address off: +:ok+ or +:unknown+.
      def disable(actor)
        changed = @db[:fedi_people].where(account_id: actor.id).update(enabled: 0, updated_at: now)
        changed.positive? ? :ok : :unknown
      end

      # Whether +actor+'s badges, hunts and records go on the arcade (+on+): +:ok+.
      def arcade(actor, on:)
        row = { name: actor.name.to_s, events: on ? 1 : 0, updated_at: now }
        @db[:fedi_people].insert_conflict(target: :account_id, update: row).insert(row.merge(account_id: actor.id, enabled: 0))
        :ok
      end

      # A request of +actor+ (+kind+ of KINDS): a post (+text+, +visibility+,
      # +reply_to+: an id of #inbox), or a follow, unfollow or block of
      # +target+ (<tt>user@domain</tt>). +{ id: }+, or +:off+ (no address),
      # +:empty+, +:bad_kind+, +:bad_target+, +:unknown_post+, +:limited+.
      def ask(actor, kind:, text: nil, target: nil, visibility: 'public', reply_to: nil)
        return :off unless enabled?(actor.id)
        return :bad_kind unless KINDS.include?(kind.to_s)
        return :limited if @db[:fedi_requests].where(account_id: actor.id).where(Sequel[:created_at] > ago(3600)).count >= HOURLY

        row = request_row(actor, kind.to_s, text, target, visibility, reply_to)
        return row if row.is_a?(Symbol)

        { id: @db[:fedi_requests].insert(row) }
      end

      # What reached +actor+, newest first, before the id +before+: +{ posts: }+.
      def inbox(actor, before: nil, limit: 20)
        rows = @db[:fedi_inbox].where(account_id: actor.id, deleted_at: nil).reverse(:id).limit(limit.to_i.clamp(1, 50))
        rows = rows.where(Sequel[:id] < before.to_i) if before
        { posts: rows.all.map { |row| present_post(row) } }
      end

      # Marks post +id+ of +actor+ read: +:ok+ or +:unknown_post+.
      def read(actor, id)
        @db[:fedi_inbox].where(id: id.to_i, account_id: actor.id).update(read_at: now).positive? ? :ok : :unknown_post
      end

      # Whom +actor+ follows (+handle+, +state+), its followers and its
      # requests of the last day: +{ follows:, followers:, requests: }+.
      def following(actor)
        {
          follows:   @db[:fedi_follows].where(account_id: actor.id).order(:handle).all.map { |row| row.slice(:handle, :state) },
          followers: @db[:fedi_people].where(account_id: actor.id).get(:followers).to_i,
          requests:  recent_requests(actor.id).map { |row| row.slice(:id, :kind, :target, :result, :detail, :created_at) }
        }
      end

      # The reactions of the site's pages at +paths+: +{ counts: { path => { likes:, boosts:, replies: } } }+.
      def counts(paths)
        rows = @db[:fedi_counts].where(path: Array(paths).map(&:to_s).first(100)).all
        counts = rows.to_h do |row|
          [row[:path], row.slice(:likes, :boosts, :replies)] #: [String, Sequel::row]
        end
        { counts: counts }
      end

      # For the host: the people (all of them, for their actors), the
      # requests after the id +after+ not done yet: +{ people:, requests: }+.
      def pending(after: 0)
        people = @db[:fedi_people].all.map { |row|
          row.slice(:account_id, :name, :handle, :updated_at).merge(enabled: row[:enabled] == 1)
        }
        requests = @db[:fedi_requests].where(done_at: nil).where(Sequel[:id] > after.to_i).order(:id).limit(100).all
        { people: people, requests: requests.map { |row| row.except(:done_at) } }
      end

      # For the host: request +id+ done with +result+ (+ok+ or a problem) and +detail+: +:ok+.
      def answer(id, result:, detail: nil)
        @db[:fedi_requests].where(id: id.to_i).update(done_at: now, result: result.to_s[0, 40], detail: detail.to_s[0, 300])
        :ok
      end

      # For the host: a post that reached account +account_id+ (+kind+,
      # +author+, +author_name+, +url+, +object_uri+, +text+, +visibility+,
      # +in_reply_to+ the id of the request it answers): +{ id: }+ (the same
      # post twice is one), or +:unknown+ when the account has no address.
      def deliver(account_id:, object_uri:, text:, author:, kind: 'mention', author_name: nil, url: nil, visibility: 'direct')
        return :unknown unless enabled?(account_id)

        row = { account_id: account_id.to_i, object_uri: object_uri.to_s }
        found = @db[:fedi_inbox].where(row).get(:id) and return { id: found }

        id = @db[:fedi_inbox].insert(row.merge(
                                       created_at:  now,
                                       kind:        kind.to_s,
                                       author:      Rubbs::Common::Text.line(author)[0, 200],
                                       author_name: Rubbs::Common::Text.line(author_name)[0, 100],
                                       url:         Rubbs::Common::Text.line(url)[0, 500],
                                       text:        Rubbs::Common::Text.clean(text).strip[0, 5000],
                                       visibility:  visibility.to_s
                                     ))
        forget_old(account_id.to_i)
        { id: id }
      end

      # For the host: the post +object_uri+ deleted by its author: +{ count: }+.
      def withdraw(object_uri)
        { count: @db[:fedi_inbox].where(object_uri: object_uri.to_s, deleted_at: nil).update(deleted_at: now) }
      end

      # For the host: whom account +account_id+ follows (+follows+: Hashes of
      # +handle+, +state+) and how many follow it: +:ok+.
      def follows(account_id:, follows: [], followers: 0)
        @db.transaction do
          @db[:fedi_follows].where(account_id: account_id.to_i).delete
          Array(follows).each do |follow|
            follow = follow.transform_keys(&:to_s)
            @db[:fedi_follows].insert(
              account_id: account_id.to_i,
              handle:     follow['handle'].to_s[0, 200],
              state:      follow['state'].to_s[0, 20]
            )
          end
          @db[:fedi_people].where(account_id: account_id.to_i).update(followers: followers.to_i)
        end
        :ok
      end

      # For the host: the reactions of the site's pages (Hashes of +path+,
      # +likes+, +boosts+, +replies+): +{ count: }+.
      def store_counts(rows)
        rows = Array(rows).map { |row| row.transform_keys(&:to_s) }
        rows.each do |row|
          values = { likes: row['likes'].to_i, boosts: row['boosts'].to_i, replies: row['replies'].to_i, updated_at: now }
          @db[:fedi_counts].insert_conflict(target: :path, update: values).insert(values.merge(path: row['path'].to_s[0, 300]))
        end
        { count: rows.size }
      end

      private

      def recent_requests(account_id)
        @db[:fedi_requests].where(account_id: account_id).where(Sequel[:created_at] > ago(86_400)).reverse(:id).limit(10).all
      end

      def enabled?(account_id) = @db[:fedi_people].where(account_id: account_id.to_i, enabled: 1).any?

      def request_row(actor, kind, text, target, visibility, reply_to)
        row = { created_at: now, account_id: actor.id, kind: kind }
        return post_row(row, actor, text, visibility, reply_to) if kind == 'post'

        target = target.to_s.strip.delete_prefix('@').downcase
        return :bad_target unless target.match?(/\A[^@\s]+@[^@\s]+\.[^@\s]+\z/)

        row.merge(target: target)
      end

      def post_row(row, actor, text, visibility, reply_to)
        text = Rubbs::Common::Text.clean(text.to_s).strip[0, MAX] #: String
        return :empty if text.empty?

        visibility = VISIBILITIES.include?(visibility.to_s) ? visibility.to_s : 'public'
        return row.merge(text: text, visibility: visibility) if reply_to.nil?

        post = @db[:fedi_inbox].where(id: reply_to.to_i, account_id: actor.id).first or return :unknown_post
        row.merge(text: text, visibility: visibility, reply_to: post[:id], target: post[:object_uri])
      end

      def unread(account_id) = @db[:fedi_inbox].where(account_id: account_id, read_at: nil, deleted_at: nil).count

      def present_person(row)
        row.slice(:handle, :followers).merge(enabled: row[:enabled] == 1, arcade: row[:events] == 1)
      end

      def present_post(row)
        clean = row.slice(:author, :author_name, :url).transform_values { |value| Rubbs::Common::Text.line(value) }
        row.slice(:id, :created_at, :kind, :text, :visibility)
          .merge(clean, text: Rubbs::Common::Text.clean(row[:text]).strip, read: !row[:read_at].nil?)
      end

      def forget_old(account_id)
        keep = @db[:fedi_inbox].where(account_id: account_id).reverse(:id).limit(1, KEEP).get(:id) or return
        @db[:fedi_inbox].where(account_id: account_id).where(Sequel[:id] <= keep).delete
      end

      def ago(seconds) = (Time.now.utc - seconds).iso8601

      def now = Time.now.utc.iso8601
    end
  end
end
