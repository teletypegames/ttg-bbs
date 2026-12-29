# frozen_string_literal: true

module UI
  class Petscii < Rubbs::Petscii::Face
    # The brochures: the list, a brochure turned page by page (BrochurePages), then a menu of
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
        read  = brochures.page(brochure) || fail_with(Wording::NO_SITE)
        pages = BrochurePages.new(screen, read, BrochureLook.of(read))
        turn(pages.chapters, pages) if turned?(pages.cover, 'return: open it  q: menu')
        each_pick(plain(read.title).upcase, brochure_menu(read, pages), label: :first) { |_label, action| action.call }
      end

      private

      # [label, what it does] pairs.
      def brochure_menu(read, pages)
        choices = read.sections.reject { |section| section.choices.empty? }
        [*choices.map { |section| [section.title, -> { open_choices(section, pages) }] },
         *brochures.offers(read).map { |offer| [Wording.offer(offer).downcase, -> { take(offer) }] }]
      end

      def open_choices(section, pages)
        each_pick(plain(section.title).upcase, section.choices, label: :label) do |choice|
          turn(pages.pages(choice.label, [choice.with(label: '')]), pages)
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

      # Shows +sheets+ (pages of lines) one after the other under the bar of +pages+; q leaves.
      def turn(sheets, pages)
        sheets.each_with_index do |lines, index|
          last = index == sheets.size - 1
          right = sheets.size > 1 ? "#{index + 1}/#{sheets.size}" : ''
          break unless turned?([pages.bar(right), *lines], last ? 'return: menu' : 'return: more  q: menu')
        end
      end

      # Shows a screen of +lines+ and waits; whether the caller goes on.
      def turned?(lines, hint)
        cls
        lines.each { |line| puts(line) }
        write(" #{GR}#{hint}#{LG} ")
        pressed = key
        puts
        pressed != :escape && pressed.to_s.downcase != 'q'
      end
    end
  end
end
