# frozen_string_literal: true

module Decidim
  # A command with all the business logic for when a user starts following a resource.
  class CreateFollow < Decidim::Command
    delegate :current_user, to: :form

    # Public: Initializes the command.
    #
    # form         - A form object with the params.
    def initialize(form)
      @form = form
    end

    # Executes the command. Broadcasts these events:
    #
    # - :ok when everything is valid, together with the follow.
    # - :invalid if the form was not valid and we could not proceed.
    #
    # Returns nothing.
    def call
      return broadcast(:invalid) if form.invalid?
      return broadcast(:invalid) unless current_user.is_a?(Decidim::User)

      create_follow!
      sync_followers_badge_score

      broadcast(:ok, follow)
    end

    private

    attr_reader :follow, :form

    def create_follow!
      @follow = current_user.following_follows.where(
        followable: form.followable
      ).first_or_create!
    end

    def sync_followers_badge_score
      return unless follow.previously_new_record?

      Decidim::Gamification::FollowersBadgeSynchronizer.call(follow.followable)
    end
  end
end
