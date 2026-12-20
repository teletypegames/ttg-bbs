# frozen_string_literal: true

module TTG
  # What a caller hears on every TTG board when they sign in
  # (Rubbs::Common::Auth::Logins): the day of the network once a day
  # (TTG::Bulletin), and the letters that came since they were last told
  # (TTG::PrivateMessage.news), in one notice over the first screen. The
  # Central is asked in a thread of its own for at most WAIT seconds; when it
  # is slow or away, there is no notice, and only a notice left tells the
  # Central that the caller saw the bulletin and heard of the letters.
  module Logon
    # Seconds a sign-in waits for the Central.
    WAIT = 2
    bulletin = { lines: [], day: nil } #: Bulletin::today
    news     = { count: 0, newest: nil } #: news
    # What ::ask answers when the Central does not.
    NOTHING = [bulletin.freeze, news.freeze].freeze #: answer

    class << self
      # A line under the bulletin on this board (the gate points at its Today tab), or +nil+.
      attr_accessor :hint
    end

    # Registers the notice for every sign-in of the process. Returns the block.
    def self.offer = Rubbs::Common::Auth::Logins.on_login { |session| greet(session) }

    # Leaves the caller on +session+ the notice of their sign-in, when there
    # is something to say. Returns the notice's text, or +nil+.
    def self.greet(session)
      return nil if Rubbs.config.central.nil?

      Feedback::Outbox.resume
      bulletin, news = ask(session)
      text = words(bulletin[:lines], news[:count]) or return nil
      session.notice(text, title: bulletin[:lines].empty? ? 'Mail' : 'Today on the network')
      seen(session, bulletin, news)
      text
    end

    # The notice of +lines+ (the bulletin) and +letters+ (a count), or +nil+ when both are empty.
    def self.words(lines, letters)
      parts = lines.dup
      note  = hint
      parts << note if note && !lines.empty?
      parts << letter_words(letters) if letters.positive?
      parts.empty? ? nil : parts.join("\n")
    end

    # The line of +count+ new letters.
    def self.letter_words(count) = "#{count} unread #{count == 1 ? 'letter' : 'letters'}: M in your profile reads them."

    # [the bulletin (TTG::Bulletin.today), the new letters (TTG::PrivateMessage.news)]
    # from the Central, or nothing when it does not answer in time.
    def self.ask(session)
      within { [Bulletin.today(session), PrivateMessage.news(session)] } || NOTHING
    end

    # Tells the Central that the caller on +session+ saw +bulletin+ and heard
    # of +news+ (what ::ask answered), for at most WAIT seconds. Returns +nil+.
    def self.seen(session, bulletin, news)
      within do
        Bulletin.seen(session, bulletin[:day]) unless bulletin[:lines].empty?
        PrivateMessage.told(session, news[:newest]) if news[:count].positive?
      end
      nil
    end

    # The value of the block, run in a thread of its own, or +nil+ when it
    # takes more than WAIT seconds or fails.
    def self.within(&)
      worker = Thread.new(&)
      worker.report_on_exception = false
      worker.join(WAIT)&.value
    rescue StandardError => e
      Rubbs.log('logon', e, level: :warn)
      nil
    end
  end
end
