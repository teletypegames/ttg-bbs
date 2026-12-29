# frozen_string_literal: true

require 'yaml'
require_relative 'pixel_art'

module UI
  # How a brochure looks on both faces: the words of its title in block letters, their colours from
  # top to bottom, the colour of its bands and of its accents, and two drawings (PixelArt), the
  # +cover+ and the +strip+ under its pages. A file a brochure, config/brochures/SOFTWARE.yml; one
  # without a file gets plain colours and no drawings.
  BrochureLook = Data.define(:logo, :gradient, :band, :accent, :cover, :strip) do
    # The look of +read+, a BrochurePageModel.
    def self.of(read) = drawn[read.software] || plain(read.title)

    # The looks that have a file, by software.
    def self.drawn
      @drawn ||= Dir[File.expand_path('../../config/brochures/*.yml', __dir__)].to_h do |path|
        [File.basename(path, '.yml'), from_file(YAML.safe_load_file(path))]
      end
    end

    def self.from_file(data)
      new(
        logo:     data.fetch('logo'),
        gradient: data.fetch('gradient').chars,
        band:     data.fetch('band'),
        accent:   data.fetch('accent'),
        cover:    data.fetch('cover').lines(chomp: true),
        strip:    data.fetch('strip').lines(chomp: true)
      )
    end

    def self.plain(title)
      new(
        logo:     title.split.each_slice(2).map { |words|
          words.join(' ')
        },
        gradient: 'wccBB'.chars,
        band:     'B',
        accent:   'y',
        cover:    [],
        strip:    []
      )
    end
    private_class_method :from_file, :plain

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
