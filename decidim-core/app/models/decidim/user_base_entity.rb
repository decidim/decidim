# frozen_string_literal: true

module Decidim
  # This class serves as a base class for `Decidim::User`
  # so that we can set some shared logic.
  # This class is not supposed to be used directly.
  class UserBaseEntity < ApplicationRecord
    self.table_name = "decidim_users"

    include Nicknamizable
    include Resourceable
    include Decidim::Followable
    include Decidim::Loggable
    include Decidim::HasUploadValidations

    belongs_to :organization, foreign_key: "decidim_organization_id", class_name: "Decidim::Organization", inverse_of: :user_entities
    has_many :notifications, foreign_key: "decidim_user_id", class_name: "Decidim::Notification", inverse_of: :user, dependent: :destroy
    has_many :following_follows, foreign_key: "decidim_user_id", class_name: "Decidim::Follow", inverse_of: :user, dependent: :destroy

    # `blocking` has no `inverse_of`, and neither has the reciprocal `Decidim::UserBlock#user`, because the two
    # are keyed on different columns: this association joins `decidim_user_blocks.id` to `decidim_users.block_id`,
    # the reciprocal joins `decidim_user_id`. Declaring the inverse on either side makes the block the in-memory
    # target of this association, and autosave then propagates `block_id` onto the block's primary key, so nulling
    # `block_id` (the admin unblock commands) saves the block as an insert with a NULL id.
    has_one :blocking, class_name: "Decidim::UserBlock", foreign_key: :id, primary_key: :block_id, dependent: :destroy

    # Reciprocals of the models that point to a user entity. They are declared here and not on
    # `Decidim::User` because those models reference `Decidim::UserBaseEntity`, the STI base class,
    # so the reciprocal is only resolved for every kind of user entity when it lives here.
    # `Decidim::ActionLog` records are not cascaded: they are the audit trail and that model raises
    # `ActiveRecord::ReadOnlyRecord` on destroy. For the messaging models `inverse_of` is declared only
    # on this side, see the comment in `Decidim::Messaging::Message`.
    # rubocop:disable-next Rails/HasManyOrHasOneDependent
    has_many :action_logs, foreign_key: :user_id, class_name: "Decidim::ActionLog", inverse_of: :user
    has_many :badge_scores, foreign_key: :user_id, class_name: "Decidim::Gamification::BadgeScore", inverse_of: :user, dependent: :destroy
    has_many :messages, foreign_key: :decidim_sender_id, class_name: "Decidim::Messaging::Message", inverse_of: :sender, dependent: :destroy
    has_many :participations, foreign_key: :decidim_participant_id, class_name: "Decidim::Messaging::Participation", inverse_of: :participant, dependent: :destroy
    has_one :user_moderation, foreign_key: :decidim_user_id, class_name: "Decidim::UserModeration", inverse_of: :user, dependent: :destroy

    # Regex for name & nickname format validations
    REGEXP_NAME = /\A(?!.*[<>?%&\^*#@()\[\]=+:;"{}\\|\n\r]).*\z/m
    REGEXP_NICKNAME = /\A[a-z0-9_-]+\z/

    has_one_attached :avatar
    validates_avatar :avatar, uploader: Decidim::AvatarUploader

    validates :name, format: { with: REGEXP_NAME }
    validates :nickname, format: { with: REGEXP_NICKNAME }, unless: -> { deleted? || managed? }

    scope :confirmed, -> { where.not(confirmed_at: nil) }
    scope :not_confirmed, -> { where(confirmed_at: nil) }

    # Visible user entities are those that should appear publicly on the
    # platform, such as on their personal profile page, the GraphQL API or
    # other places where the user may appear.
    scope :visible, lambda {
      profile_published.not_blocked.merge(
        Decidim::User.tos_accepted.or(
          Decidim::UserBaseEntity.where.not(type: "Decidim::User")
        )
      )
    }

    # User entities that have their profile visible on the platform from the
    # user's own perspective. This includes also blocked users because the
    # decision to hide their profile has been made by someone else.
    scope :profile_published, -> { confirmed.not_deleted.where(managed: false) }

    scope :blocked, -> { where(blocked: true) }
    scope :not_blocked, -> { where(blocked: false) }
    scope :available, -> { where(deleted_at: nil, blocked: false, managed: false) }

    scope :not_deleted, -> { where(deleted_at: nil) }

    def visible?
      return false if blocked?

      profile_published?
    end

    # Note that the blocked users have the profile published on purpose for the
    # admin users to be able access those profiles e.g. for inspecting the
    # user's activity on the platform.
    def profile_published?
      return false if managed?
      return false if deleted_at.present?

      confirmed_at.present?
    end

    # This will hide the resource from the search index when the resource is not
    # public and when the resource is searchable (i.e. `Decidim::User`).
    def hidden?
      !visible?
    end

    # Public: Returns a collection with all the public entities this user is following.
    #
    # This cannot be done as with a `has_many :following, through: :following_follows`
    # since it is a polymorphic relation and Rails does not know how to load it. With
    # this implementation we only query the database once for each kind of following.
    #
    # Returns an Array of Decidim::Followable
    def public_followings
      @public_followings ||= following_follows.select("array_agg(decidim_followable_id)")
                                              .group(:decidim_followable_type)
                                              .pluck(:decidim_followable_type, "array_agg(decidim_followable_id)")
                                              .to_h
                                              .flat_map do |type, ids|
        only_public(type.constantize, ids)
      end
    end

    def public_users_followings
      # To include any base entity self.class is not valid because for a user
      # self.class.joins(:follows)... only return users
      @public_users_followings ||= users_followings.not_blocked.includes(avatar_attachment: :blob)
    end

    def users_followings
      @users_followings ||= Decidim::UserBaseEntity.joins(:follows).where(decidim_follows: { user: self }).order(decidim_follows: { created_at: :asc, id: :asc })
    end

    def followings_blocked?
      Decidim::UserBaseEntity.joins(:follows).where(decidim_follows: { user: self }).blocked.exists?
    end

    ransacker :role do
      Arel.sql(%{CASE WHEN "decidim_users"."admin" = true THEN 'admin' ELSE cast("decidim_users"."roles" as text) END})
    end

    ransacker :user_moderation_report_count do
      query = <<~SQL.squish
        (
            SELECT COALESCE(MAX(decidim_user_moderations.report_count), 0)
            FROM decidim_user_moderations
            WHERE decidim_user_moderations.decidim_user_id = decidim_users.id
        )
      SQL
      Arel.sql(query)
    end

    def self.ransackable_attributes(auth_object = nil)
      base = %w(name email nickname last_sign_in_at created_at)

      return base unless auth_object&.admin?

      base + %w(invitation_sent_at invitation_accepted_at officialized_at role user_moderation_report_count)
    end

    def self.ransackable_associations(_auth_object = nil)
      []
    end

    private

    def only_public(klass, ids)
      scope = klass.where(id: ids)
      scope = scope.public_spaces if klass.try(:participatory_space?)
      scope = scope.includes(:component) if klass.try(:has_component?)
      scope = scope.filter(&:visible?) if klass.method_defined?(:visible?)
      scope = scope.reject(&:blocked) if klass == Decidim::UserBaseEntity
      scope
    end
  end
end
