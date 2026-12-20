# frozen_string_literal: true

module UI
  # The line of TTG Canvas 64 itself: the editor on a Commodore 64 Ultimate
  # calls the board, names the protocol PX1 (Rubbs::Common::Call::Machine) and
  # logs in with the call (telnet NEW-ENVIRON USER and RUBBS_PASSWORD, the
  # account of the caller's GATE64.CFG; the board's auth has terminal_login).
  # It hangs a picture on the Exhibition the way the Upload menu does, with
  # the same judge (ExhibitionService#accept) and the same limits. Every
  # command is a line of ASCII words, every answer one line:
  #
  #                                     PX1 READY <account|->
  #   HANG <bytes> <title ...>          GO, or a refusal
  #   <hex digits, at most HEX a line>  ... until <bytes> came; then
  #                                     WORK <id>, or a refusal
  #   BYE                               BYE
  #
  # A refusal is <tt>ERR <reason></tt>: LOGIN (a guest), WAIT <seconds>,
  # SIZE, TITLE, DATA (not hex, or more than said), GAME_GRAPHICS, BLANK,
  # BROKEN <why>, FAILED, COMMAND.
  class Line
    # The protocol's name.
    PROTOCOL = 'PX1'
    # Seconds the editor may keep quiet between lines.
    WAIT = 30
    # Hex digits a data line carries at most (64 bytes).
    HEX = 128
    # The longest line taken.
    MAX = HEX + 64
    # Commands on one call at most.
    COMMANDS = 8

    # The line of +session+, with +bbs+ the board's domain object.
    def initialize(session, bbs)
      @session    = session
      @exhibition = bbs.exhibition
      @identity   = session.identity
    end

    # Answers the editor until it says BYE, keeps quiet too long or hangs up.
    # Returns +nil+.
    def run
      say PROTOCOL, 'READY', @identity.signed_in? ? @identity.name.to_s.tr(' ', '_') : '-'
      COMMANDS.times do
        line = @session.machine_line(timeout: WAIT, max: MAX)
        break unless line.is_a?(String)
        break if answer(line) == :bye
      end
      nil
    end

    private

    def answer(line)
      words = line.split
      case words.first&.upcase
      when 'HANG' then hang(words[1], line.split(' ', 3)[2].to_s)
      when 'BYE'
        say 'BYE'
        :bye
      else say 'ERR', 'COMMAND'
      end
    end

    def hang(size, title)
      return say('ERR', 'LOGIN') unless @identity.signed_in?

      wait = @exhibition.wait(@session.caller_key)
      return say('ERR', 'WAIT', wait) if wait.positive?

      bytes = size.to_s.match?(/\A\d{1,5}\z/) ? size.to_i : 0
      return say('ERR', 'SIZE') unless bytes.between?(1, ExhibitionService::MAX_UPLOAD)
      return say('ERR', 'TITLE') if @exhibition.clean(title, ExhibitionService::MAX_TITLE).empty?

      say 'GO'
      data = receive(bytes) or return :bye
      return say('ERR', 'DATA') if data == :bad

      hang_picture(@exhibition.accept(data), title)
    end

    # +bytes+ bytes as hex lines: a binary String, :bad, or +nil+ when the
    # line went quiet.
    def receive(bytes)
      data = +''.b
      while data.bytesize < bytes
        line = @session.machine_line(timeout: WAIT, max: MAX)
        return nil unless line.is_a?(String)

        hex = line.strip
        return :bad unless hex.match?(/\A(?:\h\h){1,#{HEX / 2}}\z/o)

        data << [hex].pack('H*')
      end
      data.bytesize == bytes ? data : :bad
    end

    def hang_picture(picture, title)
      return refuse(picture) unless picture.is_a?(PetsciiModel)

      work = @exhibition.hang(
        @session.caller_key,
        title:   title,
        handle:  @identity.name.to_s,
        picture: picture,
        actor:   Rubbs::Common::Central::Actor.of(@session)
      )
      case work
      when WorkModel then say('WORK', work.id)
      when :too_soon then say('ERR', 'WAIT', @exhibition.wait(@session.caller_key))
      when :no_title then say('ERR', 'TITLE')
      else say('ERR', 'FAILED')
      end
    end

    def refuse(refusal)
      return say('ERR', 'GAME_GRAPHICS') if refusal.reason == :game_graphics
      return say('ERR', 'BLANK') if refusal.reason == :blank

      say('ERR', 'BROKEN', refusal.detail.to_s.gsub(/[^ -~]/, '')[0, 60])
    end

    def say(*words)
      @session.write_raw("#{words.join(' ')}\r\n")
      nil
    end
  end
end
