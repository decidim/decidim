# frozen_string_literal: true

module SearchHelper
  # `strip_tags` sanitizes and HTML-escapes the content that is stored in the
  # search index, so the expectation has to apply the same transformation.
  def searchable_content(value, locale)
    I18n.transliterate(strip_tags(translated(value, locale:)))
  end
end

RSpec.configure do |config|
  config.include SearchHelper
end
