# frozen_string_literal: true

module UI
  module Modern
    # The brochures of the bigger titles: what the caller does with them.
    module Brochures
      # A row of a brochure's window: its label, its lines (of a passage each)
      # the offer it takes on Enter, if it is one, and the drawing it shows (:cover or :strip).
      Row = Data.define(:label, :title, :passages, :offer, :drawing) do
        def initialize(label:, title:, passages: [], offer: nil, drawing: nil) = super
      end

      def open_brochures
        list = loading('Asking teletypegames.org…', failed: Wording::NO_SITE) { brochures.all }
        show(:brochures, brochure_list: list) if list
      end

      def open_brochure(brochure)
        read = loading('Opening the brochure…', failed: Wording::NO_SITE) { brochures.page(brochure) } or return nil
        show(:brochure, read: read, look: BrochureLook.of(read), entries: brochure_rows(read))
      end

      def brochure_of(title)
        brochure = loading('Asking teletypegames.org…') { brochures.of(title) }
        brochure ? open_brochure(brochure) : message(Wording::NO_BROCHURE, title: 'Brochure')
      end

      # The cover, the sections, the items to pick from in one indented under it, then the offers.
      def brochure_rows(read)
        cover = Row.new(label: read.title, title: read.title, passages: read.intro&.passages.to_a, drawing: :cover)
        rows  = read.chapters.flat_map do |section|
          [Row.new(label: section.title, title: section.title, passages: section.passages, drawing: :strip),
           *choice_rows(section)]
        end
        [cover, *rows, *offer_rows(read)]
      end

      # What the right side shows of +row+ in +look+ (BrochureLook), +width+ columns wide.
      def brochure_card(row, look, width)
        return cover_lines(row, look, width) if row.drawing == :cover

        texts = if row.offer
                  offer_lines(row.offer, width)
                else
                  row.passages.flat_map { |passage|
                    ['', *passage_lines(passage, look, width)]
                  }
                end
        strip = row.drawing ? ['', *PixelArt.modern_lines(look.strip)] : []
        [*heading_lines(row.title, look, width), *texts, *strip]
      end

      def take(offer)
        return if offer.nil?
        return qr(offer.target, title: Wording.offer(offer)) unless offer.kind == :file

        title = brochures.title(offer)
        title ? download(title, :zmodem) : tell(Wording::NO_ANSWER)
      end

      private

      def choice_rows(section)
        section.choices.map do |choice|
          Row.new(label: "  · #{choice.label}", title: choice.label, passages: [choice.with(label: '')], drawing: :strip)
        end
      end

      def offer_rows(read)
        brochures.offers(read).map { |offer|
          Row.new(label: "► #{Wording.offer(offer)}", title: Wording.offer(offer), offer: offer)
        }
      end

      def cover_lines(row, look, width)
        logo = if BrochureLook.block?(look.logo, width)
                 look.logo.flat_map { |word|
                   block_lines(word, look)
                 }
               else
                 heading_lines(row.title, look, width)
               end
        text = row.passages.flat_map { |passage| wrapped(passage.text, width) }.map { |line| bright(line) }
        [*logo, *PixelArt.modern_lines(look.cover), '', *text]
      end

      # A heading in block letters when it fits, on a band of colour when not.
      def heading_lines(title, look, width)
        big, small = BrochureLook.heading(title, width)
        band = if small
                 wrapped(small, width - 2).map { |line|
                   "#{PixelArt.modern(look.band)}\e[7m #{line.ljust(width - 2)} #{PixelArt::RESET}"
                 }
               else
                 []
               end
        [*(block_lines(big, look) if big), *band]
      end

      def block_lines(word, look)
        Rubbs::Common::Text::BlockFont.half_blocks(word, colors: look.gradient.values_at(0, 2, 4).map { |letter|
          PixelArt.modern(letter)
        })
      end

      def passage_lines(passage, look, width)
        color = PixelArt.modern(look.accent)
        label = passage.label.empty? ? [] : wrapped("■ #{passage.label}", width).map { |line| "#{color}#{line}#{PixelArt::RESET}" }
        text  = passage.text.empty? ? [] : wrapped(passage.text, width - 2)
        return [*label, *text] unless passage.kind == :quote

        text.map { |line| "#{color}▌ #{line}#{PixelArt::RESET}" }
      end

      def offer_lines(offer, width)
        hint = offer.kind == :file ? 'Enter sends it by ZMODEM; its directory has XMODEM too.' : 'Enter shows it as a QR code.'
        ['', *wrapped(offer.kind == :file ? "On this board: #{offer.target}" : offer.target, width), '', dim(hint)]
      end

      def wrapped(text, width) = Rubbs::Modern::FrameBuffer.wrap_ansi(text, width - 1)
    end

    # The list of the brochures; Enter opens one.
    module BrochuresWindow
      extend Rubbs::Modern::Part

      window :brochures, :master_detail do
        title 'Brochures'
        empty 'No brochures right now.'
        list_width { [30, cols / 3].max }
        items      { brochure_list }
        label      :title
        detail     { |brochure| [bright(brochure.title), '', dim(brochure.url), '', 'Enter opens the brochure.'] }
        on_pick    { |brochure| open_brochure(brochure) }
        height(-8)
        action('&Open') { |brochure| open_brochure(brochure) }
      end
    end

    # A brochure: its sections on the left, the one picked on the right; Enter
    # on an offer takes it.
    module BrochureWindow
      extend Rubbs::Modern::Part

      window :brochure, :master_detail do
        title      { read.title }
        list_width { [30, cols / 3].max }
        items      { entries }
        label      :label
        detail     { |row, width| brochure_card(row, look, width) }
        meta       { read.url }
        on_pick    { |row| take(row.offer) }
        height(-4)
        action('&QR code') { qr(read.url, title: read.title) }
      end
    end
  end
end
