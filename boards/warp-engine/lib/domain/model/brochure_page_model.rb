# frozen_string_literal: true

# A brochure read: its sections, each from a heading to the next one, and
# what the caller can take from it (the offers). The site sends its blocks
# with the texts filled in (<tt>/api/v1/brochures/NAME/bbs</tt>); a block of
# a type the board does not know is left out.
BrochurePageModel = Data.define(:software, :title, :version, :url, :sections, :offers, :look) do
  def initialize(look: nil, **rest) = super

  # The page of the +answer+ of the site; raises KeyError.
  def self.from_answer(answer)
    blocks = answer.fetch('blocks')
    new(
      software: answer.fetch('software'),
      title:    answer.fetch('title'),
      version:  answer['version'].to_s,
      url:      answer.fetch('url'),
      sections: sections_of(answer.fetch('title'), blocks),
      offers:   offers_of(answer.fetch('url'), blocks),
      look:     look_of(blocks)
    )
  end

  def self.sections_of(title, blocks)
    blocks = blocks.drop(1) if blocks.first&.fetch('type') == 'title'
    blocks.slice_before { |block| block.fetch('type') == 'heading' }.map do |part|
      heading = part.first.fetch('type') == 'heading' ? part.first.fetch('text') : title
      BrochurePageModel::Section.new(title: heading, passages: passages_of(part), choices: items_of(part, 'choice'))
    end.freeze
  end

  def self.passages_of(blocks)
    blocks.flat_map do |block|
      case block.fetch('type')
      when 'text', 'quote' then [BrochurePageModel::Passage.new(kind: block['type'].to_sym, label: '', text: block.fetch('text'))]
      when 'list' then items_of([block], 'list')
      else []
      end
    end.freeze
  end

  # The items of the blocks of +type+ among +blocks+.
  def self.items_of(blocks, type)
    blocks.select { |block| block['type'] == type }.flat_map do |block|
      block.fetch('items').map { |item| BrochurePageModel::Passage.new(kind: :item, label: item.fetch('label'), text: item.fetch('text')) }
    end.freeze
  end

  # The files on the archive, the versions that run in a browser, then the
  # brochure itself on the web.
  def self.offers_of(url, blocks)
    builds = blocks.select { |block| block['type'] == 'get' }.flat_map { |block| block.fetch('builds') }
    plays  = builds.select { |build| build['playUrl'] }
    offer  = BrochurePageModel::Offer
    [*builds.flat_map { |build| files_of(build) },
     *plays.map { |build| offer.new(kind: :play, label: build.fetch('platform'), target: build['playUrl']) },
     offer.new(kind: :page, label: '', target: url)].freeze
  end

  # The colours and drawings the site gives, or nil when there are none or they are of another shape.
  def self.look_of(blocks)
    block = blocks.find { |candidate| candidate['type'] == 'look' } or return nil
    look  = BrochurePageModel::Look.new(**BrochurePageModel::Look.members.to_h { |name| [name, block[name.to_s]] })
    look if look.whole?
  end

  # The file offers of +build+, the machine beside the name: two versions may have one file name.
  def self.files_of(build)
    BrochureModel.paths_of(build).map do |path|
      label = "#{File.basename(path)} (#{build.fetch('platform')})"
      BrochurePageModel::Offer.new(kind: :file, label: label, target: path)
    end
  end

  # The section before the first heading, or nil.
  def intro = sections.find { |section| section.title == title }

  # The sections under a heading.
  def chapters = sections - [intro]

  private_class_method :sections_of, :passages_of, :items_of, :offers_of, :look_of, :files_of
end

# A part of the page: its title, its passages in order, and the items the
# caller picks one of to read.
BrochurePageModel::Section = Data.define(:title, :passages, :choices)

# A text: +kind+ :text, :quote or :item (which has a +label+; its text may be
# empty).
BrochurePageModel::Passage = Data.define(:kind, :label, :text)

# What the caller can take: +kind+ :file (+target+ is a path on the archive),
# :play or :page (+target+ is an address on the web).
BrochurePageModel::Offer = Data.define(:kind, :label, :target)

# How it looks, as the site has it: +logo+, the words of the title in block letters; +gradient+,
# their colours from top to bottom, a letter a row; +band+ and +accent+, a letter each; +cover+ and
# +strip+, two drawings, a String of colour letters a row.
BrochurePageModel::Look = Data.define(:logo, :gradient, :band, :accent, :cover, :strip) do
  # Whether every part is there in its own shape.
  def whole?
    [[gradient, 5], [band, 1], [accent, 1]].all? { |letters, size| letters.is_a?(String) && letters.size == size } &&
      [logo, cover, strip].all? { |rows| rows.is_a?(Array) && rows.all?(String) } && logo.any?
  end
end
