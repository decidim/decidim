# frozen_string_literal: true

module Decidim
  module CollaborativeTexts
    # Controller that manages the suggestion votes.
    class SuggestionVotesController < Decidim::CollaborativeTexts::ApplicationController
      include Decidim::AjaxPermissionHandler

      before_action :authenticate_user!

      def create
        enforce_permission_to(:vote, :collaborative_text, document:)

        weight = parsed_weight
        remove = parsed_remove
        return render_invalid_vote if weight.nil? || remove.nil?

        VoteSuggestion.call(suggestion, current_user, weight:, remove:) do
          on(:ok) do
            render json: suggestion.presenter.safe_json(current_user).slice(:upVotesCount, :downVotesCount, :voteWeight)
          end

          on(:invalid) { render_invalid_vote }
        end
      end

      private

      def parsed_weight
        value = params.expect(:weight)

        weight =
          case value
          when Integer
            value
          when String
            value.to_i if %w(-1 1).include?(value)
          end

        weight if VoteSuggestion::WEIGHTS.include?(weight)
      rescue ActionController::ParameterMissing
        nil
      end

      def parsed_remove
        case params[:remove]
        when nil, "", false, "false" then false
        when true, "true" then true
        end
      end

      def render_invalid_vote
        render json: { message: I18n.t("suggestion_votes.create.error", scope: "decidim.collaborative_texts") },
               status: :unprocessable_content
      end

      def document
        @document ||= Document.published.where(component: current_component).find(params.expect(:document_id))
      end

      def suggestion
        @suggestion ||= document.suggestions.find(params.expect(:suggestion_id))
      end
    end
  end
end
