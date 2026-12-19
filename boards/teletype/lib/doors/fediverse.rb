# frozen_string_literal: true

require 'rubbs'

# Fediverse: a reader of the public posts of Mastodon, one server's worth
# (MastodonRepository), 40 columns wide so a C64 reads it too. TTG shows
# the studio's posts, #NAME a hashtag, @USER an account; a number opens a
# post whole (its content warning too), MORE goes further back.
module Fediverse
  HELP = ['TTG: our posts. #C64: a hashtag. @USER or @USER@HOST: an account.',
          'A number reads a post whole. MORE: older posts. EXIT: back.'].freeze
  PAGE   = 5
  NARROW = 4
  LINES  = 3
  ASCII  = { '—' => '-', '–' => '-', '‘' => "'", '’' => "'", '“' => '"', '”' => '"', '…' => '...', "\u00A0" => ' ' }.freeze

  def self.os(mastodon:)
    Rubbs::Common::FakeOS.define do
      name   'FEDIVERSE'
      prompt 'FEDI> '
      colors text:   :white,
             bright: { fg: :cyan, bold: true },
             accent: { fg: :magenta, bold: true },
             dim:    :green,
             error:  :red,
             prompt: { fg: :magenta, bold: true }

      boot { Fediverse.boot(self, mastodon) }
      Fediverse.commands(self, mastodon)
    end
  end

  def self.boot(os, mastodon)
    os.cls
    os.big_banner 'Fedi', font: 'small'
    say(os, "The public posts of #{mastodon.host}, read here.", :dim)
    os.newline
    HELP.each { |line| Fediverse.say(os, line, :dim) }
    os.newline
  end

  def self.commands(os, mastodon)
    os.command('ttg') { |_args, io|
      Fediverse.show(io) { |limit, max_id|
        mastodon.account(mastodon.studio, limit: limit, max_id: max_id)
      }
    }
    os.command('more') { |_args, io| Fediverse.more(io) }
    os.command('help') { |_args, io| HELP.each { |line| Fediverse.say(io, line, :dim) } }
    os.command('exit', 'quit', 'bye') { |_args, io| io.halt }
    os.on_unknown { |input, io| Fediverse.unknown(io, input, mastodon) }
  end

  def self.unknown(io, input, mastodon)
    case input
    when /\A#(\S+)\z/ then show(io) { |limit, max_id| mastodon.tag(Regexp.last_match(1), limit: limit, max_id: max_id) }
    when /\A@(\S+)\z/ then show(io) { |limit, max_id| mastodon.account(Regexp.last_match(1), limit: limit, max_id: max_id) }
    when /\A\d+\z/    then read(io, input.to_i)
    else say(io, 'TTG, #TAG, @USER, a number, MORE or EXIT.', :error)
    end
  end

  # Lists the first page of what +fetch+ gives (<tt>fetch.call(limit,
  # max_id)</tt>) and keeps it for MORE and the numbers.
  def self.show(io, &fetch)
    io.ctx[:fedi_fetch] = fetch
    io.ctx[:fedi_toots] = []
    page(io, nil)
  end

  def self.more(io)
    return say(io, 'Nothing listed yet: TTG, #TAG or @USER.', :error) unless io.ctx[:fedi_fetch]

    page(io, io.ctx[:fedi_toots].last&.id)
  end

  def self.page(io, max_id)
    toots = io.ctx[:fedi_fetch].call(narrow?(io) ? NARROW : PAGE, max_id)
    return say(io, 'No more posts.', :dim) if toots.empty?

    first = io.ctx[:fedi_toots].size + 1
    io.ctx[:fedi_toots].concat(toots)
    io.newline
    toots.each_with_index { |toot, i| summary(io, toot, first + i) }
    say(io, 'A number reads one whole; MORE: older.', :dim)
  rescue MastodonRepository::BadName => e
    say(io, "No such thing here: #{e.message}", :error)
  rescue Rubbs::Common::Web::HTTP::Error, Timeout::Error, SystemCallError, URI::Error, JSON::ParserError, KeyError, ArgumentError
    say(io, 'The fediverse does not answer now. Try again later.', :error)
  end

  def self.summary(io, toot, number)
    head(io, toot, "#{number}. ")
    if toot.spoiler.empty?
      lines = wrap(body(toot), io)
      lines.first(LINES).each { |line| io.puts line }
      io.puts '...', style: :dim if lines.size > LINES
    else
      say(io, "CW: #{toot.spoiler}", :error)
    end
    io.newline
  end

  # Shows the post +number+ of the list whole.
  def self.read(io, number)
    toot = io.ctx.fetch(:fedi_toots, [])[number - 1] if number.positive?
    return say(io, 'No such post in the list.', :error) unless toot

    io.newline
    head(io, toot)
    say(io, "CW: #{toot.spoiler}", :error) unless toot.spoiler.empty?
    wrap(body(toot), io).each { |line| io.puts line }
    say(io, "#{toot.replies} replies, #{toot.boosts} boosts, #{toot.likes} likes", :dim)
    say(io, toot.url, :dim)
    io.newline
  end

  # The text of +toot+, and what it carries besides.
  def self.body(toot)
    return toot.text if toot.media.zero?

    "#{toot.text}\n[#{toot.media} #{toot.media == 1 ? 'picture' : 'pictures'}]".strip
  end

  def self.head(io, toot, number = '')
    io.puts fit("#{number}#{toot.author} #{ago(toot.at)}", io), style: :bright
    io.puts fit("@#{toot.acct}", io), style: :accent
  end

  # Writes +text+ in +style+, wrapped to the screen.
  def self.say(io, text, style) = wrap(text, io).each { |line| io.puts line, style: style }

  def self.narrow?(io) = io.cols <= 40

  # +text+ as the screen can show it: on 40 columns ASCII only, accents
  # dropped and emoji left out.
  def self.screen_text(text, io)
    return text unless narrow?(io)

    text = text.gsub(/[#{ASCII.keys.join}]/, ASCII).unicode_normalize(:nfkd)
    text.gsub(/\p{Mn}/, '').gsub(/[^\x20-\x7E\n]/, '').gsub(/ {2,}/, ' ')
  end

  def self.fit(text, io) = screen_text(text.to_s, io)[0, io.cols - 1]

  def self.wrap(text, io)
    width = io.cols - 1
    screen_text(text, io).split("\n").flat_map do |line|
      next [''] if line.strip.empty?

      Rubbs::Modern::FrameBuffer.wrap_ansi(line.strip, width).flat_map { |part| part.scan(/.{1,#{width}}/) }
    end
  end

  def self.ago(time, now = Time.now)
    seconds = (now - time).to_i
    return "#{[seconds / 60, 1].max}m" if seconds < 3600
    return "#{seconds / 3600}h" if seconds < 86_400
    return "#{seconds / 86_400}d" if seconds < 7 * 86_400

    time.strftime('%Y-%m-%d')
  end
end
