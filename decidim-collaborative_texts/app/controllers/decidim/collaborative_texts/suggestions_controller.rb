# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    class SuggestionsController < Decidim::CollaborativeTexts::ApplicationController
      include Decidim::FormFactory
      include Decidim::AjaxPermissionHandler

      helper_method :documents, :document, :suggestion

      def index
        enforce_permission_to(:read, :collaborative_text, document:)
        version = document.consolidated_version

        render json: {
          suggestions: suggestions_for(version),
          commentThreads: comment_threads_for(version)
        }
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
        suggestions = version.suggestions.suggestions_only
        vote_counts = vote_counts_for(suggestions)
        user_vote_weights = user_vote_weights_for(suggestions)

        suggestions.includes(:document_version, author: [:organization, { avatar_attachment: :blob }]).map do |suggestion|
          suggestion_json = suggestion.presenter.safe_json(
            current_user,
            vote_counts: vote_counts[suggestion.id] || {},
            user_vote_weight: user_vote_weights.fetch(suggestion.id, 0)
          ).merge(
            profileHtml: cell("decidim/author", suggestion.author.presenter).to_s.strip,
            commentableGid: suggestion.to_signed_global_id.to_s,
            commentsUrl: router.comments_suggestion_path(suggestion),
            suggestionUrl: router.suggestion_path(suggestion),
            createdAtLabel: I18n.l(suggestion.created_at, format: :decidim_short)
          )
          suggestion_json[:votesUrl] = router.document_suggestion_votes_path(document, suggestion) if document.suggestions_enabled?
          suggestion_json
        end
      end

      # Comment-only threads are not replacement suggestions, but still need
      # to be reachable from links that point to their discussion.
      def comment_threads_for(version)
        router = Decidim::EngineRouter.main_proxy(current_component)

        version.suggestions.comment_only.map do |suggestion|
          {
            id: suggestion.id,
            suggestionUrl: router.suggestion_path(suggestion),
            commentsUrl: router.comments_suggestion_path(suggestion)
          }
        end
      end

      def suggestion
        @suggestion ||= document.suggestions.find(params.expect(:id))
      end

      # Fetch the vote totals for all the listed suggestions in a single query.
      def vote_counts_for(suggestions)
        counts = suggestions
                 .joins(:votes)
                 .group(
                   "decidim_collaborative_texts_suggestion_votes.suggestion_id",
                   "decidim_collaborative_texts_suggestion_votes.weight"
                 )
                 .count

        counts.each_with_object({}) do |(key, count), result|
          suggestion_id, weight = key
          result[suggestion_id] ||= {}
          result[suggestion_id][weight] = count
        end
      end

      # Fetch the current participant's votes for all the listed suggestions in a single query.
      def user_vote_weights_for(suggestions)
        return {} unless current_user

        suggestions
          .joins(:votes)
          .where(decidim_collaborative_texts_suggestion_votes: {
                   decidim_author_id: current_user.id,
                   decidim_author_type: current_user.class.base_class.name
                 })
          .pluck(
            "decidim_collaborative_texts_suggestion_votes.suggestion_id",
            "decidim_collaborative_texts_suggestion_votes.weight"
          )
          .to_h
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
