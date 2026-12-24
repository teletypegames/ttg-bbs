# frozen_string_literal: true

module TTG
  module PublicProfile
    # The switch of the caller's public page on either face (a TTG::Screen),
    # accounts only: what the page shows, its address while it is on, and
    # one item that puts it on or off.
    class Screen
      # What the screen says.
      TEXTS = {
        title:       'Web profile',
        intro:       'A page of your own on the web, for anyone with the link.',
        about:       'It shows your name, since when you are a member, your badges and your fediverse ' \
                     'address. Nothing else: no calls, no mail, no password.',
        on:          'Your page is on: %<url>s',
        off:         'Your page is off. Nobody sees it.',
        enable:      'Put my page on',
        disable:     'Take my page off',
        back:        'Back',
        enabled:     'Your page is on: %<url>s',
        disabled:    'Your page is off.',
        guest:       'The web profile is for the accounts of the network: log in or make an account (your profile).',
        unavailable: 'The web profile cannot be reached now. Please try again later.'
      }.freeze #: texts

      # The screen of the caller on +session+.
      def initialize(session)
        @screen  = TTG::Screen.new(session)
        @session = session
      end

      # Runs it until the caller goes back. Returns +nil+.
      def run
        return @screen.tell(TEXTS[:guest], :bad) && nil unless @session.identity.signed_in?

        loop do
          enabled = state(:me) or return nil
          return nil unless show(enabled.first) == :toggle

          now = state(:set, on: !enabled.first) or return nil
          @screen.tell(format(now.first ? TEXTS[:enabled] : TEXTS[:disabled], url: url))
        end
      end

      private

      def url = PublicProfile.url(@session.identity.name.to_s)

      def show(enabled)
        @screen.head(TEXTS[:title], TEXTS[:intro])
        @screen.paragraph(TEXTS[:about])
        @screen.blank
        @screen.paragraph(enabled ? format(TEXTS[:on], url: url) : TEXTS[:off], enabled ? :good : :meta)
        @screen.blank
        toggle = enabled ? [TEXTS[:disable], :toggle, 't'] : [TEXTS[:enable], :toggle, 'p'] #: TTG::Screen::item[Symbol]
        items  = [toggle, [TEXTS[:back], :back]] #: Array[TTG::Screen::item[Symbol]]
        @screen.menu(items)
      end

      def state(op, **fields)
        actor  = Rubbs::Common::Central::Actor.of(@session)
        answer = PublicProfile.central.call(op, actor, **fields)
        enabled = answer['enabled']
        return [enabled == true] if answer['result'].nil? || answer['result'] == 'ok'

        @screen.tell(TEXTS[:unavailable], :bad)
        nil
      end
    end
  end
end
