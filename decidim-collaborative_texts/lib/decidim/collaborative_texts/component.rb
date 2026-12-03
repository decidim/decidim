# frozen_string_literal: true

Decidim.register_component(:collaborative_texts) do |component|
  component.engine = Decidim::CollaborativeTexts::Engine
  component.admin_engine = Decidim::CollaborativeTexts::AdminEngine
  component.icon = "media/images/decidim_collaborative_texts.svg"
  component.icon_key = "draft-line"
  component.permissions_class_name = "Decidim::CollaborativeTexts::Permissions"

  component.query_type = "Decidim::CollaborativeTexts::DocumentsType"

  component.on(:publish) do |instance|
    Decidim::CollaborativeTexts::Document.where(component: instance).find_in_batches(batch_size: 100) do |batch|
      Decidim::UpdateSearchIndexesJob.perform_later(batch)
    end
  end

  component.on(:unpublish) do |instance|
    Decidim::CollaborativeTexts::Document.where(component: instance).find_in_batches(batch_size: 100) do |batch|
      Decidim::RemoveSearchIndexesJob.perform_later(batch)
    end
  end

  component.register_stat :collaborative_texts_count,
                          primary: true,
                          priority: Decidim::StatsRegistry::MEDIUM_PRIORITY,
                          icon_name: "draft-line",
                          tooltip_key: "collaborative_texts_count_tooltip" do |components, start_at, end_at|
    collaborative_texts = Decidim::CollaborativeTexts::Document.where(component: components).published
    collaborative_texts = collaborative_texts.where(created_at: start_at..) if start_at.present?
    collaborative_texts = collaborative_texts.where(created_at: ..end_at) if end_at.present?
    collaborative_texts.count
  end

  # For the admin sidebar (primary: true)
  component.register_stat :all_collaborative_texts_count, primary: true, priority: Decidim::StatsRegistry::LOW_PRIORITY do |components, start_at, end_at|
    collaborative_texts = Decidim::CollaborativeTexts::Document.where(component: components)
    collaborative_texts = collaborative_texts.where(created_at: start_at..) if start_at.present?
    collaborative_texts = collaborative_texts.where(created_at: ..end_at) if end_at.present?
    collaborative_texts.count
  end

  component.actions = %w(create update destroy)

  component.settings(:global) do |settings|
    settings.attribute :announcement, type: :text, translated: true, editor: true
  end

  component.settings(:phase) do |settings|
    settings.attribute :announcement, type: :text, translated: true, editor: true
  end

  component.register_resource(:collaborative_text) do |resource|
    resource.model_class_name = "Decidim::CollaborativeTexts::Document"
    resource.card = "decidim/collaborative_texts/document"
    resource.searchable = true
  end

  component.register_resource(:suggestion) do |resource|
    resource.model_class_name = "Decidim::CollaborativeTexts::Suggestion"
  end

  component.exports :document_suggestions do |exports|
    exports.collection do |component, _user, resource_id|
      documents_constraint = { decidim_component_id: component.id }
      documents_constraint[:id] = resource_id if resource_id.present?

      Decidim::CollaborativeTexts::Suggestion
        .suggestions_only
        .joins(:document)
        .where(decidim_collaborative_texts_documents: documents_constraint)
        .includes(:document_version, document: [:component])
    end

    exports.serializer Decidim::CollaborativeTexts::SuggestionSerializer
  end

  component.seeds do |participatory_space|
    require "decidim/collaborative_texts/seeds"

    Decidim::CollaborativeTexts::Seeds.new(participatory_space:).call
  end
end
