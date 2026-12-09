# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe Search do
    it_behaves_like "global search of participatory spaces" do
      let(:participatory_process) do
        create(
          :participatory_process,
          :unpublished,
          organization:,
          scope: scope1,
          title: Decidim::Faker::Localized.name,
          subtitle: Decidim::Faker::Localized.name,
          short_description: Decidim::Faker::Localized.sentence,
          description: description1,
          users: [author]
        )
      end
      let(:participatory_space) { participatory_process }
      let(:participatory_process2) do
        create(
          :participatory_process,
          organization:,
          scope: scope1,
          title: Decidim::Faker::Localized.name,
          subtitle: Decidim::Faker::Localized.name,
          short_description: Decidim::Faker::Localized.sentence,
          description: description2,
          users: [author]
        )
      end
      let(:participatory_space2) { participatory_process2 }
      let(:searchable_resource_attrs_mapper) do
        lambda { |space, locale|
          {
            "content_a" => searchable_content(space.title, locale),
            "content_b" => searchable_content(space.subtitle, locale),
            "content_c" => searchable_content(space.short_description, locale),
            "content_d" => searchable_content(space.description, locale)
          }
        }
      end
    end
  end
end
