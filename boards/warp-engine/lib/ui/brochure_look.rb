# frozen_string_literal: true

require_relative 'pixel_art'

module UI
  # How a brochure looks on both faces: the words of its title in block letters, their colours from
  # top to bottom, the colour of its bands and of its accents, and two drawings (PixelArt), the
  # +cover+ and the +strip+ under its pages. The site has them with the texts; a brochure without
  # them, or with a colour the board does not know, gets plain colours and no drawings.
  BrochureLook = Data.define(:logo, :gradient, :band, :accent, :cover, :strip) do
    # The look of +read+, a BrochurePageModel.
    def self.of(read)
      look = read.look
      look && drawable?(look) ? new(**look.to_h, gradient: look.gradient.chars) : plain(read.title)
    end

    def self.drawable?(look)
      letters = [look.gradient, look.band, look.accent, *look.cover, *look.strip].join.chars.uniq
      (letters - [PixelArt::CLEAR, *PixelArt::COLORS.keys]).empty?
    end

    def self.plain(title)
      logo = title.split.each_slice(2).map { |words| words.join(' ') }
      new(logo: logo, gradient: 'wccBB'.chars, band: 'B', accent: 'y', cover: [], strip: [])
    end
    private_class_method :drawable?, :plain

    # Whether every line of +words+ can stand in block letters +width+ columns wide.
    def self.block?(words, width)
      font = Rubbs::Common::Text::BlockFont
      words.all? { |word| word.upcase.each_char.all? { |char| font::FONT.key?(char) } && font.width(word) <= width }
    end

    # The +text+ of a heading in two parts, for +width+ columns: what stands in block letters (or
    # nil) and what goes on a band under it (or nil). A year in front stands alone.
    def self.heading(text, width)
      return [text, nil] if block?([text], width)

      year, rest = text.match(/\A(\d{4}) (.+)\z/)&.captures
      year ? [year, rest] : [nil, text]
    end
  end
end
