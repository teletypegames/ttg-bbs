# frozen_string_literal: true

module UI
  # What the board says, on both faces.
  module Wording
    # The board in a few lines.
    ABOUT = [
      'Warp Junction is the hyperspace traffic game of Teletype Games for the Commodore 64:',
      'flip the jump gates, keep the queues short, let no gate jam.',
      '',
      'A Commodore 64 Ultimate with its network on sends the scores of the endless shift',
      'and the daily challenge here; the board plays every game through again before it',
      'counts. The game shows a code under Leaderboard: type it in here, logged in, and',
      'your account\'s name stands on the lists for your game.'
    ].freeze

    # The answers of a link.
    LINK = {
      ok:           'Linked: your account\'s name now stands for your game.',
      login_needed: 'Log in, or make an account in your profile: your game is linked to it.',
      unknown_code: 'No game shows that code (a code lasts 30 minutes).',
      unavailable:  'The lists cannot be reached now. Please try again later.'
    }.freeze

    # A list that is empty.
    EMPTY = 'No games on this list yet.'

    # The heading of the endless shift's list.
    ENDLESS = 'Endless shift: the best of all time'

    # A row of a list on one line: place, name, score.
    def self.row(row) = format('%<rank>2d. %<name>-16s %<score>6d', rank: row.rank, name: row.name[0, 16], score: row.score)

    # What a guest is told on the lists.
    GUEST = 'Your game here? With an account, Link my game puts your name on it.'

    # What a row says in full; a +guest+ also hears how a name gets there.
    def self.detail(row, guest: false)
      lines = ["Score: #{row.score}", "Ships cleared: #{row.delivered}",
               row.account ? 'An account of the network' : 'Initials typed in the game']
      guest ? lines + ['', GUEST] : lines
    end

    # The heading of the daily challenge's list of day +number+.
    def self.daily(number) = "Daily challenge of #{Day.date(number).strftime('%Y-%m-%d')}"
  end
end
