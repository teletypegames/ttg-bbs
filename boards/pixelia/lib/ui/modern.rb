# frozen_string_literal: true

require_relative 'logo'
require_relative 'wording'
require_relative 'modern/art_lines'
require_relative 'modern/viewer'
require_relative 'modern/canvas_widget'
require_relative 'modern/helpers'
require_relative 'modern/years_window'
require_relative 'modern/packs_window'
require_relative 'modern/files_window'
require_relative 'modern/exhibition_window'
require_relative 'modern/save_window'
require_relative 'modern/upload_window'

module UI
  # The board on a modern terminal (ANSI colours, UTF-8, a mouse): a desktop
  # under a menubar; the 16colo.rs gallery as years, packs and files in
  # two-pane windows and a piece on the whole screen; the shared canvas in a
  # window of its own; the Exhibition with a preview of every work.
  module Modern
    ABOUT = 'Pixelia BBS — the PETSCII & ANSI art gallery of Teletype Games, powered by rubbs. The gallery is ' \
            'the 16colo.rs archive of the ANSI scene, read live from its public API. The canvas is one 40×25 ' \
            'C64 screen that every caller paints on, from a Commodore 64 or from here, with all 256 characters. ' \
            'Saved pictures go on the Exhibition, and so do the PETSCII pictures of TTG Canvas 64, uploaded by ' \
            'XMODEM (Exhibition → Upload).'
    CANVAS_KEYS = 'The canvas is a C64 screen: all 256 characters, any ink on the background. Arrows move · type to ' \
                  'paint · Enter uses the tool: Draw paints the brush, Line and Box take two Enters (the corners), ' \
                  'Fill floods, Pick takes a cell · Ctrl-D/L/B/F/P choose Draw, Line, Box, Fill, Pick · Backspace/' \
                  'Delete rub out · F7/F8 ink · F9 or Ctrl-R reverse · Insert or Ctrl-G glyph mode (q w e / a s d / ' \
                  'z x c are box corners) · Ctrl-K/Ctrl-E background/border to the ink, Ctrl-T the other character ' \
                  'set · Ctrl-S save · Ctrl-Z undo, Ctrl-Y redo · mouse: the left button uses the tool (drag a line ' \
                  'or a box), the right one picks; click a character, an ink, a tool in the panel. 20 cells a ' \
                  'second; a line, box or fill every 2 seconds (a fill 400 cells at most).'
    TAGLINE = 'The PETSCII & ANSI art gallery'

    # PIXELIA in half blocks, each letter in its colour on black.
    LOGO = Logo.half_blocks.map do |runs|
      runs.map { |text, color| "\e[0;38;5;#{ColorModel[color || 0].xterm};40m#{text}" }.join
    end.freeze

    APP = Rubbs::Modern::Application.define do
      theme :synchronet
      helpers { include Helpers }

      command(:gallery, '&16colo.rs years', key: 'F2', hint: 'Gallery') { open_years }
      command(:canvas, '&Open the canvas', key: 'F3', hint: 'Canvas') { open_canvas }
      command(:save, '&Save to the Exhibition', key: 'Ctrl-S', hint: false) { save_to_exhibition }
      command(:exhibition, 'Show the &Exhibition', key: 'F4', hint: 'Exhibition') { open_exhibition }
      command(:upload, '&Upload a picture…', hint: false) { upload_to_exhibition }
      menu 'Gallery', :gallery, :separator, :log_off
      menu 'Canvas', :canvas, :save
      command(:wall, 'The &wall…', hint: 'Wall') { wall }
      command(:feedback, 'Write to the &sysops…') { feedback }
      menu 'Exhibition', :exhibition, :upload, :separator, :wall, :feedback
      help about: ABOUT, canvas_keys: CANVAS_KEYS

      status { "#{canvas.painters} painting" }

      desktop do
        art  LOGO, top: 2
        line TAGLINE, top: 6, style: :text_bright
        line 'F2  the ANSI gallery of 16colo.rs', top: 9, style: :text
        line 'F3  the canvas everyone paints on ', top: 10, style: :text
        line 'F4  the Exhibition of saved pictures   ', top: 11, style: :text
        line '─── classic 8-bit art and a canvas for your terminal or Commodore 64 ───', bottom: 0
      end

      parts YearsWindow, PacksWindow, FilesWindow, ExhibitionWindow, SaveWindow, UploadWindow
    end
  end
end
