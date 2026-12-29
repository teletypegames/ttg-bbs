# frozen_string_literal: true

# A brochure in the list of teletypegames.org: the software it is about, its
# title, its address on the web, and the archive paths of the files of the
# software and its versions for other machines (<tt>/C64/IMPOSTOR.PRG</tt>).
BrochureModel = Data.define(:software, :title, :url, :paths) do
  # The brochure of +entry+, an element of the list's JSON; raises KeyError.
  def self.from_entry(entry)
    new(software: entry.fetch('software'), title: entry.fetch('title'), url: entry.fetch('url'), paths: paths_of(entry))
  end

  # The archive paths of the files of +entry+.
  def self.paths_of(entry) = Array(entry['files']).map { |file| "#{file.fetch('directory')}/#{file.fetch('file')}" }.freeze

  # Whether it is the brochure of the file at +path+ on the archive.
  def about?(path) = paths.include?(path)
end
