# frozen_string_literal: true

module Decidim
  module Gamification
    # This class is responsible of updating scores given a model and a badge. Will
    # also trigger any side-effects such as notifications.
    class BadgeScorer
      # Public: Initializes the class.
      #
      # model  - The model for which to update scores.
      # badge - The `Badge` to update.
      #
      def initialize(model, badge)
        raise "Invalid badge for this UserBase type" unless badge.valid_for?(model)

        @model = model
        @badge = badge
      end

      # Public: Increments the score for the model and badge.
      #
      # amount - Amount to increment. Defaults to 1.
      #
      # Returns a `BadgeScore`.
      def increment(amount = 1)
        raise InvalidAmountException unless amount.positive?

        with_level_tracking do
          # A single atomic upsert avoids lost increments and duplicate rows when
          # concurrent requests update the same badge score.
          # rubocop:disable-next Rails/SkipsModelValidations
          BadgeScore.upsert(
            { user_id: @model.id, badge_name: @badge.name, value: amount },
            unique_by: [:user_id, :badge_name],
            on_duplicate: Arel.sql("value = #{BadgeScore.quoted_table_name}.value + EXCLUDED.value")
          )
        end
      end

      # Public: Decrements the score for the model and badge.
      #
      # amount - Amount to decrement. Defaults to 1.
      #
      # Returns a `BadgeScore`.
      def decrement(amount = 1)
        raise InvalidAmountException unless amount.positive?

        with_level_tracking do
          BadgeScore.where(user_id: @model.id, badge_name: @badge.name)
                    .update_all( # rubocop:disable Rails/SkipsModelValidations
                      ["value = CASE WHEN value > ? THEN value - ? ELSE 0 END", amount, amount]
                    )
        end
      end

      # Public: Sets the score for the model and badge.
      #
      # score - Score to set.
      #
      # Returns a `BadgeScore`.
      def set(score)
        raise NegativeScoreException if score.negative?

        with_level_tracking do
          # rubocop:disable-next Rails/SkipsModelValidations
          BadgeScore.upsert(
            { user_id: @model.id, badge_name: @badge.name, value: score },
            unique_by: [:user_id, :badge_name]
          )
        end
      end

      private

      class NegativeScoreException < StandardError; end

      class InvalidAmountException < StandardError; end

      def with_level_tracking
        previous_level = BadgeStatus.new(@model, @badge).level

        yield

        current_status = BadgeStatus.new(@model, @badge)
        current_level = current_status.level

        ActiveRecord.after_all_transactions_commit do
          send_notification(previous_level, current_level)
        end

        current_status
      end

      def send_notification(previous_level, current_level)
        return unless current_level > previous_level
        return unless badges_enabled?

        if previous_level.zero?
          publish_event(name: "decidim.events.gamification.badge_earned",
                        klass: BadgeEarnedEvent,
                        previous_level:,
                        current_level:)
        else
          publish_event(name: "decidim.events.gamification.level_up",
                        klass: LevelUpEvent,
                        previous_level:,
                        current_level:)
        end
      end

      def publish_event(name:, klass:, previous_level:, current_level:)
        Decidim::EventsManager.publish(
          event: name,
          event_class: klass,
          resource: @model,
          affected_users: recipients,
          extra: {
            badge_name: @badge.name.to_s,
            previous_level:,
            current_level:
          }
        )
      end

      def badges_enabled?
        @model.organization.badges_enabled?
      end

      def recipients
        case @model
        when User
          [@model]
        end
      end
    end
  end
end
