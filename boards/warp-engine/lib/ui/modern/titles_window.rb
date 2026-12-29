# frozen_string_literal: true

module UI
  module Modern
    # A directory's titles, the one picked on the right, and the buttons of the
    # three protocols.
    module TitlesWindow
      extend Rubbs::Modern::Part

      PROTOCOLS = { 'ZMODEM' => :zmodem, 'XMODEM-1&K' => :xmodem_1k, 'X&MODEM' => :xmodem }.freeze

      window :titles, :master_detail do
        title      { directory.name }
        list_width { [30, cols / 3].max }
        items      { titles }
        label      :title
        empty      'This directory is empty right now.'
        detail     { |title| title_card(title) }
        meta       { |title| "CRC-32 #{format('%08x', title.crc32)}" }
        on_pick    { |title| download(title, :zmodem) }
        height(-8)
        PROTOCOLS.each { |label, protocol| action(label) { |title| download(title, protocol) } }
        action('&Brochure') { |title| brochure_of(title) }
        action('Reload') { reload_directory(window, directory) }
      end
    end
  end
end
