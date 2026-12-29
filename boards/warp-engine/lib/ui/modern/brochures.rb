# frozen_string_literal: true

module UI
  module Modern
    # The brochures of the bigger titles: what the caller does with them.
    module Brochures
      # A row of a brochure's window: its label, its lines (of a passage each)
      # and the offer it takes on Enter, if it is one.
      Row = Data.define(:label, :title, :passages, :offer)

      def open_brochures
        list = loading('Asking teletypegames.org…', failed: Wording::NO_SITE) { brochures.all }
        show(:brochures, brochure_list: list) if list
      end

      def open_brochure(brochure)
        read = loading('Opening the brochure…', failed: Wording::NO_SITE) { brochures.page(brochure) } or return nil
        show(:brochure, read: read, entries: brochure_rows(read))
      end

      def brochure_of(title)
        brochure = loading('Asking teletypegames.org…') { brochures.of(title) }
        brochure ? open_brochure(brochure) : message(Wording::NO_BROCHURE, title: 'Brochure')
      end

      # A section, the items to pick from in it indented under it, then the
      # offers.
      def brochure_rows(read)
        sections = read.sections.flat_map do |section|
          [Row.new(label: section.title, title: section.title, passages: section.passages, offer: nil), *choice_rows(section)]
        end
        offers = brochures.offers(read).map do |offer|
          Row.new(label: "► #{Wording.offer(offer)}", title: Wording.offer(offer), passages: [], offer: offer)
        end
        sections + offers
      end

      def brochure_card(row, width)
        lines = row.passages.flat_map { |passage| ['', *passage_lines(passage, width)] }
        lines = ['', *offer_lines(row.offer, width)] if row.offer
        [bright(row.title), *lines]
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
          Row.new(label: "  · #{choice.label}", title: choice.label, passages: [choice.with(label: '')], offer: nil)
        end
      end

      def passage_lines(passage, width)
        label = passage.label.empty? ? [] : wrapped(passage.label, width).map { |line| paint(:label, line) }
        text  = passage.text.empty? ? [] : wrapped(passage.text, width)
        text  = text.map { |line| accent(line) } if passage.kind == :quote
        [*label, *text]
      end

      def offer_lines(offer, width)
        hint = offer.kind == :file ? 'Enter sends it by ZMODEM; its directory has XMODEM too.' : 'Enter shows it as a QR code.'
        [*wrapped(offer.kind == :file ? "On this board: #{offer.target}" : offer.target, width), '', dim(hint)]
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
        list_width { [34, cols * 2 / 5].max }
        items      { entries }
        label      :label
        detail     { |row, width| brochure_card(row, width) }
        meta       { read.url }
        on_pick    { |row| take(row.offer) }
        height(-6)
        action('&QR code') { qr(read.url, title: read.title) }
      end
    end
  end
end
