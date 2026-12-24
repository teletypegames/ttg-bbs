# frozen_string_literal: true

module TTG
  # The places every TTG board offers in the caller's profile
  # (Rubbs::Common::Auth::Profile.extra), the same on every board: Feedback
  # (TTG::Feedback), the Wall (TTG::Wall), the Mail (TTG::PrivateMessage),
  # The Hunt (TTG::Hunt) and, for an account, the Fediverse (TTG::Fediverse) and the
  # Web profile (TTG::PublicProfile) and the Web sessions (TTG::WebSession), on a board
  # tied to the Central,
  # and for a sysop the feedback desk (TTG::Feedback::Desk).
  # A board puts them in its own menus too; these are there even before it
  # does.
  module Places
    # Whether the board is tied to the Central (Rubbs.board's +central+).
    CENTRAL = ->(_session) { !Rubbs.config.central.nil? } #: condition
    # Whether the caller is a sysop on a board tied to the Central.
    SYSOP = ->(session) { CENTRAL.call(session) && session.identity.role?(:sysop) } #: condition
    # Whether the caller has an account on a board tied to the Central.
    ACCOUNT = ->(session) { CENTRAL.call(session) && session.identity.signed_in? } #: condition

    # Adds the places to the profile of every caller of this process.
    def self.offer
      Rubbs::Common::Auth::Profile.extra(:feedback, 'Feedback', hotkey: 'f', if: CENTRAL) { |session| Feedback.open(session) }
      Rubbs::Common::Auth::Profile.extra(:wall, 'The Wall', hotkey: 'w', if: CENTRAL) { |session| Wall.open(session) }
      Rubbs::Common::Auth::Profile.extra(:mail, 'Mail', hotkey: 'm', if: CENTRAL) { |session| PrivateMessage.open(session) }
      Rubbs::Common::Auth::Profile.extra(:hunt, 'The Hunt', hotkey: 'h', if: CENTRAL) { |session| Hunt.open(session) }
      Rubbs::Common::Auth::Profile.extra(:fediverse, 'Fediverse', hotkey: 'v', if: ACCOUNT) { |session| Fediverse.open(session) }
      Rubbs::Common::Auth::Profile.extra(:web_profile, 'Web profile', hotkey: 'p', if: ACCOUNT) { |session| PublicProfile.open(session) }
      Rubbs::Common::Auth::Profile.extra(:web_sessions, 'Web sessions', hotkey: 'o', if: ACCOUNT) { |session| WebSession.open(session) }
      Rubbs::Common::Auth::Profile.extra(:feedback_desk, 'Feedback desk', hotkey: 'd', if: SYSOP) { |session| Feedback.desk(session) }
    end
  end
end
