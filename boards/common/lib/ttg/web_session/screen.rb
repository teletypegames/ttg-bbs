# frozen_string_literal: true

module TTG
  module WebSession
    # The web sessions of the caller on either face (a TTG::Screen),
    # accounts only: how many browsers are signed in on the web as them, and
    # one item that signs them all out.
    class Screen
      # What the screen says.
      TEXTS = {
        title:       'Web sessions',
        intro:       'Where you are signed in on the web (bbsweb.teletypegames.org).',
        about:       'A browser signed in there dials our boards as you. It stays signed in for 30 days ' \
                     'after its last use, or until it signs out.',
        none:        'No browser is signed in as you.',
        some:        'Browsers signed in as you: %<count>d',
        close:       'Sign out everywhere',
        back:        'Back',
        closed:      'Signed out everywhere (%<count>d).',
        guest:       'Web sessions are for the accounts of the network: log in or make an account (your profile).',
        unavailable: 'The web sessions cannot be reached now. Please try again later.'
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
          count = number(:mine, 'count') or return nil
          return nil unless show(count) == :close

          closed = number(:close_all, 'closed') or return nil
          @screen.tell(format(TEXTS[:closed], count: closed))
        end
      end

      private

      def show(count)
        @screen.head(TEXTS[:title], TEXTS[:intro])
        @screen.paragraph(TEXTS[:about])
        @screen.blank
        @screen.paragraph(count.zero? ? TEXTS[:none] : format(TEXTS[:some], count: count), count.zero? ? :meta : :good)
        @screen.blank
        items = [[TEXTS[:back], :back]] #: Array[TTG::Screen::item[Symbol]]
        items.unshift([TEXTS[:close], :close, 's']) unless count.zero?
        @screen.menu(items)
      end

      def number(op, field)
        actor  = Rubbs::Common::Central::Actor.of(@session)
        answer = WebSession.central.call(op, actor)
        value  = answer[field]
        return value if value.is_a?(Integer) && (answer['result'].nil? || answer['result'] == 'ok')

        @screen.tell(TEXTS[:unavailable], :bad)
        nil
      end
    end
  end
end
