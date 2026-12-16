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
          verify_user_confirmed(@user)
          reset_stale_admin_password!(@user)

          trigger_omniauth_event("decidim.user.omniauth_login")
          return broadcast(:ok, @user)
        end
        return broadcast(:invalid) if form.invalid?

        initialize_user
        transaction do
          @identity = existing_identity || create_identity
          reset_stale_admin_password!(@user)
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
        # If user has left the account unconfirmed and later on decides to sign
        # in with omniauth with an already verified account, the account needs
        # to be marked confirmed.
        if !@user.confirmed? && @user.email == verified_email
          @user.skip_confirmation!
          @user.after_confirmation
        end
        @user.tos_agreement = "1"
        @user.save!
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

    # When an admin whose password has expired authenticates through omniauth, we do not want to force
    # them to change a password. Instead we reset their password
    # to a random value and clear `password_updated_at`. Because an omniauth user
    # always has an identity, a nil `password_updated_at` makes
    # `needs_password_update?` return false, so the "change your password" flow
    # does not kick in.
    def reset_stale_admin_password!(user)
      return unless user.needs_password_update?

      user.with_lock do
        user.reload
        # Re-check inside the lock in case a concurrent change already refreshed
        # the password while we were waiting to acquire it.
        break if user.password_updated_at.nil? && user.previous_passwords.present?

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
      return false if user.email != verified_email

      user.skip_confirmation!
      user.save!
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
