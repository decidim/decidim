# frozen_string_literal: true

require "decidim/core"

module Decidim
  module Surveys
    # This is the engine that runs on the public interface of `decidim-surveys`.
    class Engine < ::Rails::Engine
      isolate_namespace Decidim::Surveys

      routes do
        resources :surveys, only: [:index, :show, :edit] do
          member do
            post :respond
          end
        end
        root to: "surveys#index"
      end

      initializer "decidim_surveys.settings_changes" do
        config.to_prepare do
          Decidim::SettingsChange.subscribe "surveys" do |changes|
            Decidim::Surveys::SettingsChangeJob.perform_later(
              changes[:component_id],
              changes[:previous_settings],
              changes[:current_settings]
            )
          end
        end
      end

      initializer "decidim_surveys.shakapacker.assets_path" do
        Decidim.register_assets_path File.expand_path("app/packs", root)
      end

      initializer "decidim_surveys.data_migrate", after: "decidim_core.data_migrate" do
        DataMigrate.configure do |config|
          config.data_migrations_path << root.join("db/data").to_s
        end
      end

      initializer "decidim_surveys.responses_email" do
        config.to_prepare do
          ActiveSupport::Notifications.subscribe("decidim.forms.response_questionnaire:after") do |_event_name, data|
            survey = data[:resource].questionnaire_for
            next unless survey.instance_of?(::Decidim::Surveys::Survey) && survey.component.manifest_name == "surveys"

            extra_data = data[:extra]
            submission = data[:resource].submissions.find_by(id: extra_data[:submission_id])
            next unless submission

            Decidim::Surveys::SurveyConfirmationMailer.confirmation(extra_data[:event_author], extra_data[:questionnaire], [submission]).deliver_later
          end
        end
      end
    end
  end
end
