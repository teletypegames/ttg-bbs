# frozen_string_literal: true

module TTG
  module Fediverse
    # The caller's fediverse on either face (a TTG::Screen), accounts only:
    # without an address, what it is and a yes; with one, the address, the
    # newest posts that reached it, and a menu — read, write, follow,
    # unfollow, block, whom it follows, the arcade, the address off.
    class Screen
      # The domain of the network's fediverse addresses.
      DOMAIN = ENV.fetch('TTG_FEDIVERSE_DOMAIN', 'bbs.teletypegames.org')

      # Posts on a screen: a C64 has fewer rows.
      PAGE = { modern: 6, petscii: 3 }.freeze

      # What the screen says.
      TEXTS = {
        title:        'Fediverse',
        intro:        'Your account on the fediverse (Mastodon and the others): an address of your own, ' \
                      'posts from the BBS, mentions and messages here.',
        about:        'With an address, people on Mastodon and the rest of the fediverse can follow you as ' \
                      '%<example>s, and what you post here goes to them. Mentions and messages to you wait here. ' \
                      'You can switch it off any time.',
        enable:       'Get my address',
        handle:       'Your name on the fediverse (a-z, 0-9, _)',
        address:      'You are %<address>s · %<followers>d followers',
        unread:       '%<count>d new',
        nothing:      'Nothing reached you yet.',
        read:         'Read',
        write:        'Write a post',
        reply:        'Reply',
        older:        'Older',
        follow:       'Follow someone',
        unfollow:     'Unfollow someone',
        block:        'Block someone',
        following:    'Whom I follow',
        arcade_on:    'Arcade: tell my badges, hunts and records (now: no)',
        arcade_off:   'Arcade: keep my badges, hunts and records (now: yes)',
        disable:      'Switch my address off',
        back:         'Back',
        post_number:  'Post number',
        target:       'Who (user@server)',
        text:         'Your post (500 characters)',
        visibility:   'Who sees it',
        public:       'Everyone',
        followers:    'My followers only',
        direct:       'Only the ones I mention',
        queued:       'On its way: the fediverse gets it within a minute.',
        enabled:      'Your address is %<address>s.',
        disabled:     'Your address is off. Your posts stay where they are.',
        arcade_yes:   'From now on the arcade (@arcade@teletypegames.org) tells your badges, hunts and records.',
        arcade_no:    'The arcade tells nothing of yours from now on.',
        no_follows:   'You follow no one yet.',
        guest:        'The fediverse is for the accounts of the network: log in or make an account (your profile).',
        bad_handle:   'A name of a-z, 0-9 and _ only, at most 30 characters.',
        handle_taken: 'That name is taken. Try another.',
        bad_target:   'Write it as user@server, e.g. someone@mastodon.social.',
        empty:        'Nothing to send.',
        unknown_post: 'There is no such post here.',
        limited:      'That is all for this hour.',
        off:          'Get your address first.',
        unavailable:  'The fediverse cannot be reached now. Please try again later.'
      }.freeze #: texts

      # The screen of the caller on +session+.
      def initialize(session)
        @screen  = TTG::Screen.new(session)
        @session = session
        @before  = nil
      end

      # Runs it until the caller goes back. Returns +nil+.
      def run
        return @screen.tell(TEXTS[:guest], :bad) && nil unless @session.identity.signed_in?

        loop do
          me = call(:me) or return nil
          person = me['person'] #: person?
          unread = me['unread'] #: Integer?
          choice = person && person['enabled'] ? home(person, unread.to_i) : welcome(person)
          return nil unless act(choice, person)
        end
      end

      # Asks yes or no to the arcade and keeps it. Returns +nil+.
      def arcade
        return @screen.tell(TEXTS[:guest], :bad) && nil unless @session.identity.signed_in?

        person = call(:me)&.dig('person') or return nil
        toggle_arcade(person)
        nil
      end

      private

      def actor = Rubbs::Common::Central::Actor.of(@session)

      def call(op, **fields)
        answer = Fediverse.central.call(op, actor, **fields)
        return answer if answer['result'].nil? || answer['result'] == 'ok'

        tell_result(answer['result'])
        nil
      end

      def tell_result(result)
        key = result.to_s.to_sym
        @screen.tell(TEXTS.fetch(key, TEXTS[:unavailable]), :bad)
      end

      def welcome(person)
        @screen.head(TEXTS[:title], TEXTS[:intro])
        @screen.paragraph(format(TEXTS[:about], example: address(@session.identity.name.to_s.downcase)), :text)
        @screen.blank
        items = [[TEXTS[:enable], :enable], arcade_item(person), [TEXTS[:back], :back]] #: Array[TTG::Screen::item[Symbol]]
        @screen.menu(items)
      end

      def home(person, unread)
        followers = person['followers'] #: Integer?
        intro = format(TEXTS[:address], address: address(person['handle']), followers: followers.to_i)
        @screen.head(TEXTS[:title], intro)
        @screen.line(format(TEXTS[:unread], count: unread), :meta) if unread.positive?
        @posts = call(:inbox, before: @before, limit: page)&.fetch('posts', []) || [] #: Array[post]
        @posts.empty? ? @screen.paragraph(TEXTS[:nothing], :meta) : @posts.each { |post| draw(post) }
        @screen.blank
        @screen.menu(home_items(person))
      end

      def home_items(person)
        reading = @posts.empty? ? [] : [[TEXTS[:read], :read], [TEXTS[:reply], :reply, 'p']] #: Array[TTG::Screen::item[Symbol]]
        reading << [TEXTS[:older], :older] if @posts.size >= page
        [*reading, [TEXTS[:write], :write], [TEXTS[:follow], :follow], [TEXTS[:unfollow], :unfollow, 'u'],
         [TEXTS[:block], :block, 'k'], [TEXTS[:following], :following, 'm'], arcade_item(person),
         [TEXTS[:disable], :disable, 's'], [TEXTS[:back], :back]]
      end

      def arcade_item(person) = [person && person['arcade'] ? TEXTS[:arcade_off] : TEXTS[:arcade_on], :arcade]

      def act(choice, person) # rubocop:disable Naming/PredicateMethod
        return false if choice.nil? || choice == :back

        case choice
        when :older then @before = @posts.last&.fetch('id')
        when :reply then write(reply: true)
        when :follow, :unfollow, :block then target(choice)
        when :arcade then toggle_arcade(person)
        else send(choice)
        end
        true
      end

      def enable
        handle = @screen.ask(TEXTS[:handle]) || @session.identity.name.to_s
        answer = call(:enable, handle: handle) or return
        @screen.tell(format(TEXTS[:enabled], address: address(answer['handle'])))
      end

      def disable
        call(:disable) and @screen.tell(TEXTS[:disabled])
      end

      def toggle_arcade(person)
        on = !(person && person['arcade'])
        call(:arcade, on: on) and @screen.tell(on ? TEXTS[:arcade_yes] : TEXTS[:arcade_no])
      end

      def read
        post = pick or return
        @screen.head(post['author_name'].to_s.empty? ? post['author'] : "#{post['author_name']} (#{post['author']})", post['url'])
        @screen.paragraph(post['text'], :text)
        @screen.blank
        call(:read, id: post['id'])
        @screen.pause
      end

      def write(reply: false)
        post = reply ? pick : nil
        return if reply && post.nil?

        text = @screen.edit(TEXTS[:text], text: post ? "@#{post['author']} " : '', max: 500) or return
        choices = [[TEXTS[:public], 'public'], [TEXTS[:followers], 'followers'], [TEXTS[:direct], 'direct']] #: Array[TTG::Screen::item[String]]
        visibility = @screen.menu(choices)
        return unless visibility.is_a?(String)

        queued(call(:ask, kind: 'post', text: text, visibility: visibility, reply_to: post&.fetch('id')))
      end

      def target(kind)
        who = @screen.ask(TEXTS[:target]) or return
        queued(call(:ask, kind: kind.to_s, target: who))
      end

      def queued(answer) = answer && @screen.tell(TEXTS[:queued])

      def following
        answer = call(:following) or return
        @screen.head(TEXTS[:following])
        follows = answer['follows'] || [] #: Array[Hash[String, Rubbs::Common::json]]
        if follows.empty?
          @screen.paragraph(TEXTS[:no_follows], :meta)
        else
          follows.each { |f|
            @screen.line("#{f['handle']} · #{f['state']}", :name)
          }
        end
        @screen.blank
        requests = answer['requests'] || [] #: Array[Hash[String, Rubbs::Common::json]]
        requests.each { |r| @screen.line("#{r['kind']} #{r['target']} · #{r['result'] || '…'}", :meta) }
        @screen.pause
      end

      def pick
        number = @screen.ask(TEXTS[:post_number])&.delete('#') or return nil
        found = @posts.find { |post| post['id'].to_s == number }
        return found if found

        tell_result(:unknown_post)
        nil
      end

      def draw(post)
        mark = post['read'] ? '' : ' *'
        meta = ["##{post['id']}#{mark}", post['author'], post['kind'], ago(post['created_at'])]
        @screen.line(meta.join(' · '), post['read'] ? :name : :title)
        @screen.paragraph(post['text'].to_s[0, @screen.petscii? ? 120 : 280], :text, indent: 1)
      end

      def ago(time) = Wall.ago(Time.parse(time.to_s))

      def page = PAGE.fetch(@screen.petscii? ? :petscii : :modern)

      def address(handle) = "@#{handle}@#{DOMAIN}"
    end
  end
end
