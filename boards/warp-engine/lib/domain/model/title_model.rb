# frozen_string_literal: true

require 'uri'

# One title of a directory: a line of its INDEX.TXT,
# file|version|size|crc32|title|author|description, in version 2 of the
# index |category|preview after it, which the board does not show, and in
# version 3 |tags: the abbreviations of the title's named tags (ORIG AI/H),
# each 1-4 printable ASCII characters.
TitleModel = Data.define(:directory, :file, :version, :size, :crc32, :title, :author, :description, :tags) do
  # The title of +line+ on +directory+; nil for a comment, a blank or a broken line.
  def self.parse(line, directory)
    return nil if line.start_with?('#')

    file, version, size, crc32, title, author, description, _category, _preview, tags = line.chomp.split('|', -1)
    return nil if description.nil? || file.empty? || !size.match?(/\A\d+\z/) || !crc32.match?(/\A\h{8}\z/)

    new(
      directory:   directory,
      file:        file,
      version:     version,
      size:        size.to_i,
      crc32:       crc32.downcase.to_i(16),
      title:       title.empty? ? file : title,
      author:      author,
      description: description,
      tags:        tags.to_s.split.grep(/\A[!-~]{1,4}\z/).uniq.freeze
    )
  end

  # The file's address on the archive; the name is encoded, so a space,
  # a slash or a question mark in it stays part of the name.
  def path = "#{directory.path}/#{URI.encode_uri_component(file)}"

  # The directory and the file as the feeds name them, not encoded.
  def address = "#{directory.path}/#{file}"

  # Whether it is a disk image, not a program.
  def disk? = file.match?(/\.d64\z/i)

  # The protocols it can go by. A .d64 is a whole number of 128-byte blocks,
  # so XMODEM keeps its size; XMODEM-1K would pad it, and a disk image of
  # another size may not mount.
  def protocols = disk? ? %i[zmodem xmodem] : %i[zmodem xmodem_1k xmodem]

  # How it is started on a Commodore.
  def load_line = disk? ? 'mount the disk, LOAD"*",8,1, RUN' : "LOAD\"#{disk_name}\",8,1, RUN"

  # The description; the directory cuts it short, and then it ends in an ellipsis.
  def about = description.match?(/[.!?)]\z/) ? description : "#{description}…"

  # The name the file gets on a Commodore disk: the file name without .PRG.
  def disk_name = file.sub(/\.prg\z/i, '')

  # The named tags in one line (ORIG AI/H); empty when the title has none.
  def tag_line = tags.join(' ')

  def key = "#{directory.id}/#{file}"
end
