# frozen_string_literal: true

module UI
  # What both faces tell the caller about a download that cannot go.
  module Wording
    NO_ANSWER = 'The archive did not answer. Try again later.'

    NO_SITE = 'teletypegames.org did not answer. Try again later.'
    NO_BROCHURE = 'This title has no brochure.'
    DISK_1K = 'XMODEM-1K would make the disk image longer, and it might not mount. Take it by ZMODEM or plain XMODEM.'

    # The name of an offer of a brochure (BrochurePageModel::Offer).
    def self.offer(offer)
      case offer.kind
      when :file then "Download #{offer.label}"
      when :play then "Play it in a browser: #{offer.label}"
      else 'This brochure on the web'
      end
    end

    # What to tell the caller after the transfer of +title+: a disk image goes over by XMODEM
    # with nothing added.
    def self.result(result, protocol, title)
      return "#{title.file} went over, byte for byte." if result == :ok && title.disk?

      Rubbs::Common::Files::Transfer.result(result, protocol, title.file)
    end

    # How +title+ is started on a Commodore.
    def self.load_line(title)
      title.disk? ? 'mount the disk, LOAD"*",8,1, RUN' : "LOAD\"#{title.disk_name}\",8,1, RUN"
    end

    # Why a fetch gave no bytes (CatalogService#fetch).
    def self.refusal(reason, title)
      case reason
      when :too_big then "#{title.file} is too big for a download on this line."
      when :changed then "#{title.file} has just been updated on the archive. Read the directory again and pick it anew."
      else NO_ANSWER
      end
    end
  end
end
