# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    class SuggestionsController < Decidim::CollaborativeTexts::ApplicationController
      include Decidim::FormFactory
      include Decidim::AjaxPermissionHandler

      helper_method :documents, :document, :suggestion

      def index
        enforce_permission_to(:read, :collaborative_text, document:)

        render json: suggestions_for(document.consolidated_version)
      end

      def show
        enforce_permission_to(:read, :collaborative_text, document:)

        return redirect_to_document unless params[:full] || suggestion.comments_page?
      end

      def comments
        enforce_permission_to(:read, :collaborative_text, document:)

        render html: cell("decidim/comments/comments", suggestion).to_s
      end

      def create
        enforce_permission_to(:suggest, :collaborative_text, document:)
        @form = form(SuggestionForm).from_params(params)
        @form.document_id = document.id

        CreateSuggestion.call(@form) do
          on(:ok) do |created|
            render json: {
              message: I18n.t("suggestions.create.success", scope: "decidim.collaborative_texts"),
              url: Decidim::EngineRouter.main_proxy(current_component).suggestion_path(created)
            }
          end

          on(:invalid) do
            message = [I18n.t("suggestions.create.invalid", scope: "decidim.collaborative_texts")]
            message.push(@form.errors.full_messages.join(", ")) if @form.errors.any?
            render json: { message: message.join(" ") }, status: :unprocessable_content
          end
        end
      end

      private

      def redirect_to_document
        query = { suggestionId: suggestion.id, commentId: params[:commentId] }.compact
        redirect_to Decidim::ResourceLocatorPresenter.new(document).path(query)
      end

      def suggestions_for(version)
        router = Decidim::EngineRouter.main_proxy(current_component)

        version.suggestions.suggestions_only.includes(:document_version, author: [:organization, { avatar_attachment: :blob }]).map do |suggestion|
          suggestion.presenter.safe_json.merge(
            profileHtml: cell("decidim/author", suggestion.author.presenter).to_s.strip,
            commentableGid: suggestion.to_signed_global_id.to_s,
            commentsUrl: router.comments_suggestion_path(suggestion),
            suggestionUrl: router.suggestion_path(suggestion),
            createdAtLabel: I18n.l(suggestion.created_at, format: :decidim_short)
          )
        end
      end

      def suggestion
        @suggestion ||= document.suggestions.find(params.expect(:id))
      end

      def document
        @document ||= if params[:document_id]
                        documents.find(params.expect(:document_id))
                      else
                        documents.joins(document_versions: :suggestions).find_by!(decidim_collaborative_texts_suggestions: { id: params.expect(:id) })
                      end
      end

      def documents
        @documents ||= if current_user&.admin?
                         Document.where(component: current_component)
                       else
                         Document.published.where(component: current_component)
                       end
      end
    end
  end
end
