# frozen_string_literal: true

module UI
  class Petscii < Rubbs::Petscii::Face
    # The brochures: the list, a brochure read page by page, then a menu of
    # what there is to pick from it (the choices of its sections) and to take
    # (its offers).
    module Brochures
      include Rubbs::Petscii::Colors

      def open_brochures
        say('asking teletypegames.org…', color: GR)
        list = brochures.all || fail_with(Wording::NO_SITE)
        each_pick('BROCHURES', list, label: :title, empty: 'no brochures right now.') { |brochure| show_brochure(brochure) }
      end

      def show_brochure(brochure)
        say('opening the brochure…', color: GR)
        read = brochures.page(brochure) || fail_with(Wording::NO_SITE)
        heading = plain(read.title).upcase
        page(heading, brochure_lines(read), numbers: true)
        each_pick(heading, brochure_menu(read), label: :first) { |_label, action| action.call }
      end

      private

      # [label, what it does] pairs.
      def brochure_menu(read)
        choices = read.sections.reject { |section| section.choices.empty? }
        [*choices.map { |section| [section.title, -> { open_choices(section) }] },
         *brochures.offers(read).map { |offer| [Wording.offer(offer).downcase, -> { take(offer) }] }]
      end

      def open_choices(section)
        each_pick(plain(section.title).upcase, section.choices, label: :label) do |choice|
          page(plain(choice.label).upcase, passage_lines(choice.with(label: '')))
        end
      end

      def take(offer)
        if offer.kind == :file
          title = brochures.title(offer) || fail_with(Wording::NO_ANSWER)
          return show_title(title.directory, title, brochure: nil)
        end

        title('SCAN ME')
        qr(offer.target)
        pause
      end

      # The sections that say something; one of choices alone is in the menu.
      def brochure_lines(read)
        read.sections.reject { |section| section.passages.empty? }.flat_map do |section|
          title = wrap(plain(section.title)).map { |line| " #{WH}#{line}#{LG}" }
          [*title, *section.passages.flat_map { |passage| passage_lines(passage) }, '']
        end
      end

      def passage_lines(passage)
        color = passage.kind == :quote ? YE : LG
        label = passage.label.empty? ? [] : wrap(plain(passage.label)).map { |line| " #{CY}#{line}#{LG}" }
        text  = passage.text.empty? ? [] : wrap(plain(passage.text)).map { |line| " #{color}#{line}#{LG}" }
        [*label, *text]
      end
    end
  end
end
