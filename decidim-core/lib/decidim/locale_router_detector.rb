# frozen_string_literal: true

# Handle the locale redirects in the route files
# It tries to detect a place where the locale is being present, either as a GET parameter,
# or a session, or if there is nothing it will return the default locale of the organization.
module Decidim
  class LocaleRouterDetector
    def initialize(request, params, user: request.env["warden"]&.user("user"), organization: request.env["decidim.current_organization"])
      @request = request
      @input_params = params
      @user = user
      @organization = organization
    end

    def locale
      detected_locale || default_locale
    end

    def detected_locale
      locale = extracted_locale
      return unless locale.is_a?(String) || locale.is_a?(Symbol)

      locale if locale.present? && available_locales.map(&:to_sym).include?(locale.to_sym)
    end

    def accept_language_locale
      header = request.env["HTTP_ACCEPT_LANGUAGE"]
      return if header.blank?

      languages = accept_languages(header)
      candidates = acceptable_locales(languages)

      languages.each do |name, quality|
        break if name == "*" || quality.zero?

        match = exact_accept_language(name, candidates) || prefix_accept_language(name, candidates)
        return match if match
      end

      nil
    end

    private

    attr_reader :request, :input_params, :user, :organization

    def extracted_locale
      input_params[:locale].presence ||
        request.parameters[:locale].presence ||
        current_user_locale ||
        request.session[:user_locale].presence ||
        accept_language_locale
    end

    def current_user_locale
      user&.locale.presence
    end

    def accept_languages(header)
      languages = header.gsub(/[^a-z0-9\-;,=.*]/i, "").split(",").each_with_index.map do |language, index|
        language += ";q=1.0" unless language =~ /;q=\d+(?:\.\d+)?$/
        name, quality = language.split(";q=")

        [name, quality.to_f, index]
      end

      languages.sort_by { |(_name, quality, index)| [-quality, index] }.map { |name, quality, _index| [name, quality] }
    end

    def acceptable_locales(languages)
      rejected = languages.filter_map { |name, quality| name if quality.zero? }

      available_locales.reject { |available| rejected.any? { |name| available.to_s.casecmp?(name) } }
    end

    def exact_accept_language(name, candidates)
      candidates.detect { |available| available.to_s.casecmp?(name) }
    end

    def prefix_accept_language(name, candidates)
      candidates.detect { |available| available.to_s[0..1].casecmp?(name[0..1]) }
    end

    def available_locales
      (organization || Decidim).available_locales
    end

    def default_locale
      (organization || Decidim).default_locale
    end
  end
end
