# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    class DocumentsController < Decidim::CollaborativeTexts::ApplicationController
      include Decidim::Paginable
      include Decidim::FormFactory
      include Decidim::AjaxPermissionHandler
      include Decidim::FilterResource

      helper_method :documents, :document, :paginate_documents

      def index
        enforce_permission_to :read, :collaborative_text
      end

      def show
        enforce_permission_to(:read, :collaborative_text, document:)

        raise ActionController::RoutingError, "Not Found" unless document
      end

      # roll out a new version of the document (only admins)
      def update
        enforce_permission_to(:rollout, :collaborative_text, document:)

        @form = form(RolloutForm).from_params(params, document:)
        Rollout.call(@form) do
          on(:ok) do
            render json: { redirect: @form.draft? ? presenter.edit : presenter.path }
          end

          on(:invalid) do
            render json: { message: I18n.t("document.rollout.invalid", scope: "decidim.collaborative_texts", errors: @form.errors.full_messages) }, status: :unprocessable_content
          end
        end
      end

      private

      def document
        @document ||= document_collection.find_by(id: params[:id])
      end

      # Returns the component documents with the associations the views render
      # eager loaded, so each card and author cell does not query them per record.
      # The avatar URL resolves the blob's attachments and the record they belong to,
      # so they are preloaded together with the avatar.
      def document_collection
        collection = Document.includes(
          :component,
          :document_versions,
          {
            coauthorships: {
              author: [
                :organization,
                { avatar_attachment: { blob: { attachments: :record } } }
              ]
            }
          }
        ).where(component: current_component)
        current_user&.admin? ? collection : collection.published
      end

      def search_collection
        document_collection.published
      end

      def presenter
        @presenter ||= Decidim::ResourceLocatorPresenter.new(document)
      end

      def documents
        @documents ||= search.result
      end

      def default_filter_params
        { with_any_state: "all" }
      end

      def paginate_documents
        @paginate_documents ||= paginate(documents.enabled_desc)
      end

      def add_breadcrumb_item
        return {} if document.blank?

        {
          label: translated_attribute(document.title),
          url: Decidim::EngineRouter.main_proxy(current_component).document_path(document),
          active: false
        }
      end
    end
  end
end
