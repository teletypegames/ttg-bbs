# frozen_string_literal: true

require 'json'

# The answers of the site (recorded) and a board over them: the brochures
# from memory, an archive whose index has the files given.
module BrochureFixtures
  Board = Struct.new(:services)

  DISKS = DirectoryModel.new(id: 'c64disk', name: 'Commodore 64 disks', path: '/C64DISK', about: 'Disks.')

  # An archive with a disk and a program.
  class Archive
    def titles(directory, **)
      file, title = directory.id == 'c64disk' ? ['STILLLOADING.D64', 'Still Loading'] : ['IMPOSTOR.PRG', 'Impostor']
      [TitleModel.parse(BoardTest.line(file: file, title: title), directory)]
    end

    def url(path) = "http://archive.example#{path}"
  end

  # A site that answers from the recorded files, or not at all.
  class Site
    def initialize(silent: false) = @silent = silent

    def all = answer('brochures').map { |entry| BrochureModel.from_entry(entry) }

    def page(software) = BrochurePageModel.from_answer(answer("brochure-#{software}"))

    private

    def answer(name)
      raise Rubbs::Common::Web::HTTP::Error, 'GET /api/v1/brochures: the deadline passed' if @silent

      BrochureFixtures.answer(name)
    end
  end

  def self.answer(name) = JSON.parse(File.read(File.join(__dir__, 'fixtures', "#{name}.json")))

  def self.board(silent: false)
    directories = Struct.new(:all).new([BoardTest::DIRECTORY, DISKS])
    catalog     = CatalogService.new(directories: directories, archive: Archive.new, max_bytes: 1000)
    brochures   = BrochureService.new(brochure_repository: Site.new(silent: silent), catalog_service: catalog)
    Board.new({ catalog: catalog, brochures: brochures })
  end
end
