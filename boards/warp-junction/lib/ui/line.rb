# frozen_string_literal: true

module UI
  # The line of the game itself: Warp Junction on a Commodore 64 Ultimate
  # calls the board and names the protocol WJ1 (Rubbs::Common::Call::Machine).
  # Every command is a line of ASCII words, every answer one line (a list a
  # line a row after its count):
  #
  #   HELLO <token|->                               OK <token> <account|->
  #   DAILY                                         DAILY <day> <56 hex digits: the map>
  #   SUBMIT ENDLESS|DAILY <map> <AAA> <end frame> <flips in hex|->
  #                                                 SCORE <score> <rank>
  #   TOP ENDLESS|DAILY [<day>]                     TOP <n>, then n lines <rank> <score> <name>
  #   PAIR                                          PAIR <code>
  #   BYE                                           BYE
  #
  # A refusal is <tt>ERR <reason></tt>. A token comes with the first HELLO
  # and the game keeps it on its disk.
  class Line
    # The protocol's name.
    PROTOCOL = 'WJ1'
    # Seconds the game may keep quiet between commands.
    WAIT = 30
    # The longest command line (a replay of MAX_FLIPS flips fits).
    MAX = 16 + (ReplayService::MAX_FLIPS * 6) + 64
    # Commands on one call at most.
    COMMANDS = 20
    # The rows of a list the game shows.
    ROWS = 10
    # The longest name on the game's screen.
    NAME = 16

    # The line of +session+, with +bbs+ the board's domain object.
    def initialize(session, bbs)
      @session     = session
      @leaderboard = bbs.leaderboard
      @replays     = bbs.replays
      @caller_key  = session.caller_key
      @token       = nil
    end

    # Answers the game's commands until it says BYE, keeps quiet too long or
    # hangs up. Returns +nil+.
    def run
      say PROTOCOL, 'READY'
      COMMANDS.times do
        line = @session.machine_line(timeout: WAIT, max: MAX)
        break unless line.is_a?(String)
        break if answer(line.split) == :bye
      end
      nil
    end

    private

    def answer(words)
      case words.first&.upcase
      when 'HELLO'  then hello(words[1])
      when 'DAILY'  then daily
      when 'SUBMIT' then submit(words[1..])
      when 'TOP'    then top(words[1], words[2])
      when 'PAIR'   then pair
      when 'BYE'    then bye
      else say('ERR', 'COMMAND')
      end
    end

    def hello(token)
      token = token.to_s.downcase
      name  = token.match?(/\A\h{16}\z/) ? @leaderboard.hello(token) : :unknown_token
      if name == :unknown_token
        token = @leaderboard.mint(@caller_key)
        name  = nil
      end
      return refuse(token) if token.is_a?(Symbol)
      return refuse(name) if name.is_a?(Symbol)

      @token = token
      say 'OK', token, name ? name.tr(' ', '_')[0, NAME] : '-'
    end

    def daily
      day   = Day.number
      level = @replays.level('daily', day) or return refuse(:unavailable)
      say 'DAILY', day, level
    end

    def submit(words)
      mode, map, initials, end_frame, flips = words
      return refuse(:hello_first) unless @token

      mode = mode.to_s.downcase
      return refuse(:closed) if mode == 'daily' && !Day.open?(map.to_i)
      return refuse(:bad_score) unless initials.to_s.match?(/\A[A-Za-z]{3}\z/)

      verdict = @replays.verify(mode, map, end_frame, (flips || '-').downcase)
      return refuse(:replay) unless verdict['ok']

      rank = record(mode, map, initials, verdict)
      rank.is_a?(Symbol) ? refuse(rank) : say('SCORE', verdict['score'], rank)
    end

    def record(mode, map, initials, verdict)
      @leaderboard.record(
        token:      @token,
        mode:       mode,
        map:        map.to_i,
        initials:   initials.upcase,
        score:      verdict['score'],
        delivered:  verdict['delivered'],
        frame:      verdict['frame'],
        caller_key: @caller_key
      )
    end

    def top(mode, day)
      mode = mode.to_s.downcase
      return refuse(:mode) unless ReplayService::MODES.include?(mode)

      rows = @leaderboard.top(mode, mode == 'daily' ? (day || Day.number).to_i : nil, limit: ROWS)
      say 'TOP', rows.size
      rows.each { |r| say r.rank, r.score, r.name.tr(' ', '_')[0, NAME] }
    end

    def pair
      return refuse(:hello_first) unless @token

      code = @leaderboard.pair(@token)
      code.is_a?(Symbol) ? refuse(code) : say('PAIR', code)
    end

    def refuse(reason) = say('ERR', reason.to_s.upcase)

    def bye
      say 'BYE'
      :bye
    end

    def say(*words)
      @session.write_raw("#{words.join(' ')}\r\n")
      nil
    end
  end
end
