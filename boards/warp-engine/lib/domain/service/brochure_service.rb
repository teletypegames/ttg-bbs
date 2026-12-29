# frozen_string_literal: true

# The brochures of the titles: the list, a page to read, and the brochure of
# a title of the directories. A site that does not answer is logged.
class BrochureService
  def initialize(brochure_repository:, catalog_service:)
    @brochure_repository = brochure_repository
    @catalog_service     = catalog_service
  end

  # Every brochure; nil when the site does not answer.
  def all = answer { @brochure_repository.all }

  # The page of +brochure+; nil when the site does not answer.
  def page(brochure) = answer { @brochure_repository.page(brochure.software) }

  # The brochure of the TitleModel +title+; nil when it has none.
  def of(title) = all&.find { |brochure| brochure.about?(title.address) }

  # The TitleModel a :file +offer+ is about; nil when the board does not have
  # it.
  def title(offer) = @catalog_service.title_at(offer.target)

  # The offers of +page+ the board can keep: a file only when a directory has
  # it.
  def offers(page) = page.offers.select { |offer| offer.kind != :file || title(offer) }

  private

  def answer
    yield
  rescue Rubbs::Common::Web::HTTP::Error => e
    Rubbs.log('brochures', e.message)
    nil
  end
end
