# frozen_string_literal: true

require_relative 'logo'
require_relative 'wording'

module UI
  # The board on a modern terminal (ANSI colours, UTF-8, a mouse): the lists
  # of Warp Junction and the form that links a game to an account.
  module Modern
    # The about box.
    ABOUT = 'Warp Junction BBS — the leaderboard of Warp Junction, a board of the Teletype Games BBS network, powered by rubbs.'

    # The application.
    APP = Rubbs::Modern::Application.define do
      theme :synchronet

      command(:daily, 'Daily challenge', key: 'F2') { show(:daily) }
      command(:endless, 'Endless shift', key: 'F3') { show(:endless) }
      command(:link, 'Link my game', key: 'F4') { show(:link) }
      command(:about_game, 'About the game', key: 'F5') { show(:about_game) }
      menu 'Board', :daily, :endless, :link, :about_game, :separator, :log_off
      help about: ABOUT

      status { Wording.daily(Day.number) }

      desktop do
        art Logo.half_blocks, top: 1
        on_show { show(:daily) }
      end

      window :daily, :master_detail do
        title { Wording.daily(Day.number) }
        height(-8)
        items { leaderboard.top('daily', Day.number, limit: 50) }
        label { |r| Wording.row(r) }
        empty Wording::EMPTY
        detail { |r| [bright(r.name), '', *Wording.detail(r, guest: !signed_in?)] }
      end

      window :endless, :master_detail do
        title Wording::ENDLESS
        height(-8)
        items { leaderboard.top('endless', limit: 50) }
        label { |r| Wording.row(r) }
        empty Wording::EMPTY
        detail { |r| [bright(r.name), '', *Wording.detail(r, guest: !signed_in?)] }
      end

      window :link, :form do
        title 'Link my game'
        width 64
        hint  'The six letters the game shows under Leaderboard. Log in first.'
        field :code, label: 'Code', max_length: 6
        submit_label '&Link'
        errors Wording::LINK.except(:ok)
        on_submit do |values|
          result = leaderboard.redeem(Rubbs::Common::Central::Actor.of(session), values[:code])
          message(Wording::LINK[:ok], title: 'Linked') if result == :ok
          result
        end
      end

      window :about_game, :info do
        title 'About the game'
        width 90
        body { Wording::ABOUT }
      end
    end
  end
end
