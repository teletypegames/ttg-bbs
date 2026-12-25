# frozen_string_literal: true

require_relative 'logo'
require_relative 'wording'

module UI
  # The board on a Commodore 64: PETSCII on a 40×25 screen, a cursor menu,
  # the two lists and the link of a game.
  class Petscii < Rubbs::Petscii::Face
    # The colours of the logo's rows.
    LOGO_COLORS = [LB, LB, CY, CY, WH].freeze

    title 'WARP JUNCTION BBS'

    masthead do
      gap
      art Logo.petscii(LOGO_COLORS)
      gap
    end

    main_menu do
      item('d', 'daily challenge', -> { Day.date(Day.number).strftime('%m-%d') }) { list(:daily) }
      item('e', 'endless shift') { list(:endless) }
      item('l', 'link my game') { link_game }
      item('a', 'about the game') { page('ABOUT THE GAME', Wording::ABOUT.flat_map { |l| l.empty? ? [''] : wrap(l).map { |w| " #{w}" } }) }
      log_off
    end

    private

    def list(mode)
      rows    = mode == :daily ? leaderboard.top('daily', Day.number, limit: 20) : leaderboard.top('endless', limit: 20)
      heading = mode == :daily ? "DAILY #{Day.date(Day.number).strftime('%Y-%m-%d')}" : 'ENDLESS SHIFT'
      lines   = rows.map { |r| " #{r.account ? CY : LG}#{Wording.row(r)}#{LG}" }
      lines   = [" #{GR}#{Wording::EMPTY.downcase}#{LG}"] if lines.empty?
      lines  += ['', *wrap(Wording::GUEST).map { |l| " #{GR}#{l}#{LG}" }] unless signed_in?
      page(heading, lines)
    end

    def link_game
      return alert(Wording::LINK[:login_needed]) unless signed_in?

      code = prompt('code', hint: 'The six letters the game shows.', max: 6).to_s
      return if code.strip.empty?

      report(leaderboard.redeem(Rubbs::Common::Central::Actor.of(session), code), Wording::LINK)
    end
  end
end
