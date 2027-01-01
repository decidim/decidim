# frozen_string_literal: true

module Decidim
  # A command with all the business logic to create a user from omniauth
  class CreateOmniauthRegistration < Decidim::Command
    # Public: Initializes the command.
    #
    # form - A form object with the params.
    def initialize(form, verified_email = nil)
      @form = form
      @verified_email = verified_email
    end

    # Executes the command. Broadcasts these events:
    #
    # - :ok when everything is valid.
    # - :invalid if the form was not valid and we could not proceed.
    #
    # Returns nothing.
    def call
      verify_oauth_signature!

      begin
        if (@identity = existing_identity)
          @user = existing_identity.user
          return broadcast(:invalid) unless verify_user_confirmed(@user)

          reset_stale_admin_password!(@user)

          trigger_omniauth_event("decidim.user.omniauth_login")
          return broadcast(:ok, @user)
        end
        return broadcast(:invalid) if form.invalid?

        initialize_user
        transaction do
          @identity = existing_identity || create_identity
        end
        trigger_omniauth_event

        broadcast(:ok, @user)
      rescue NeedTosAcceptance
        broadcast(:add_tos_errors, @user)
      rescue ActiveRecord::RecordInvalid => e
        broadcast(:error, e.record)
      end
    end

    private

    attr_reader :form, :verified_email

    REGEXP_SANITIZER = /[<>?%&\^*#@()\[\]=+:;"{}\\|]/

    def initialize_user
      create_or_find_user
    rescue ActiveRecord::RecordNotUnique
      @create_retries ||= 0

      # This may happen if the callback endpoint is called several times in a
      # row which some Omniauth providers may allow (e.g. through a double
      # click). This should ensure that the user will not get an error even if
      # the authentication service sent the callback request several times.
      raise if @create_retries >= 2

      @create_retries += 1
      retry
    end

    def create_or_find_user
      @user = organization.users.find_or_initialize_by(email: verified_email)

      if @user.persisted?
        was_unconfirmed = false

        @user.with_lock do
          unless @user.confirmed?
            rotate_credentials!(@user)
            @user.skip_confirmation!
            @user.unconfirmed_email = nil
            was_unconfirmed = true
          end

          @user.tos_agreement = "1"
          @user.save!
        end

        @user.after_confirmation if was_unconfirmed
        reset_stale_admin_password!(@user)
      else
        @user.email = (verified_email || form.email)
        @user.name = form.name.gsub(REGEXP_SANITIZER, "")
        @user.nickname = form.normalized_nickname
        @user.newsletter_notifications_at = form.newsletter_at
        @user.password = SecureRandom.hex
        attach_avatar(form.avatar_url) if form.avatar_url.present?
        @user.tos_agreement = form.tos_agreement
        @user.accepted_tos_version = Time.current
        raise NeedTosAcceptance if @user.tos_agreement.blank?

        @user.skip_confirmation! if verified_email
        @user.save!
        @user.after_confirmation if verified_email
      end
    end

    def attach_avatar(avatar_url)
      url = URI.parse(avatar_url)
      filename = File.basename(url.path)
      file = url.open
      @user.avatar.attach(io: file, filename:)
    rescue OpenURI::HTTPError, Errno::ECONNREFUSED
      # Do not attach the avatar, as it fails to fetch it.
    end

    # Invalidates an admin's expired password on omniauth sign-in instead of forcing the
    # "change your password" flow. Replaces it with an unusable random secure hex and clears
    # `password_updated_at` (so `needs_password_update?` returns false). Mirrors
    # `save_password_change` to keep password history, and clears pending reset/invitation tokens.
    def reset_stale_admin_password!(user)
      return unless user.needs_password_update?

      user.with_lock do
        # Re-check inside the lock in case a concurrent change already refreshed
        # the password while we were waiting to acquire it.
        break unless user.needs_password_update?

        user.invalidate_all_sessions!

        previous_passwords = [
          user.encrypted_password,
          *user.previous_passwords
        ].first(Decidim.config.admin_password_repetition_times)

        # rubocop:disable-next Rails/SkipsModelValidations
        user.update_columns(
          encrypted_password: user.send(:password_digest, SecureRandom.hex(32)),
          password_updated_at: nil,
          previous_passwords:,
          reset_password_token: nil,
          reset_password_sent_at: nil,
          invitation_token: nil
        )
      end
    end

    def create_identity
      @user.identities.create!(
        provider: form.provider,
        uid: form.uid,
        organization:
      )
    end

    def organization
      @form.current_organization
    end

    def existing_identity
      # rubocop:disable-next Decidim/OrganizationScopedFinder -- user: organization.users scopes the lookup to the current organization
      @existing_identity ||= Identity.find_by(
        user: organization.users,
        provider: form.provider,
        uid: form.uid
      )
    end

    def verify_user_confirmed(user)
      return true if user.confirmed?
      return false unless verified_email.present? && user.email == verified_email

      user.with_lock do
        unless user.confirmed?
          rotate_credentials!(user)
          user.skip_confirmation!
          user.unconfirmed_email = nil
          user.save!
        end
      end

      true
    end

    # Invalidates the existing password and sessions before confirming
    # an unconfirmed account through OmniAuth to prevent account pre-hijacking.
    def rotate_credentials!(user)
      user.invalidate_all_sessions!

      previous_passwords = [
        user.encrypted_password,
        *user.previous_passwords
      ].first(Decidim.config.admin_password_repetition_times)

      # rubocop:disable-next Rails/SkipsModelValidations
      user.update_columns(
        encrypted_password: user.send(:password_digest, SecureRandom.hex(32)),
        password_updated_at: nil,
        previous_passwords:,
        reset_password_token: nil,
        reset_password_sent_at: nil,
        invitation_token: nil
      )
    end

    def verify_oauth_signature!
      raise InvalidOauthSignature, "Invalid oauth signature: #{form.oauth_signature}" unless signature_valid?
    end

    def signature_valid?
      signature = OmniauthRegistrationForm.create_signature(form.provider, form.uid)
      form.oauth_signature == signature
    end

    def trigger_omniauth_event(event_name = "decidim.user.omniauth_registration")
      ActiveSupport::Notifications.publish(
        event_name,
        user_id: @user.id,
        identity_id: @identity.id,
        provider: form.provider,
        uid: form.uid,
        email: form.email,
        name: form.name.gsub(REGEXP_SANITIZER, ""),
        nickname: form.normalized_nickname,
        avatar_url: form.avatar_url,
        raw_data: form.raw_data,
        tos_agreement: form.tos_agreement,
        newsletter_notifications_at: form.newsletter_at,
        accepted_tos_version: form.current_organization.tos_version
      )
    end
  end

  class NeedTosAcceptance < StandardError
  end

  class InvalidOauthSignature < StandardError
  end
end
