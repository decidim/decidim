# frozen_string_literal: true

require "spec_helper"

module Decidim
  describe ApplicationController do
    let(:default_locale) { "en" }
    let(:alt_locale) { "pt-BR" }
    let(:available_locales) { %w(en ca pt-BR de de-CH) }
    let(:organization) { create(:organization, default_locale:) }

    before do
      allow(Decidim).to receive(:default_locale).and_return default_locale
      allow(Decidim).to receive(:available_locales).and_return available_locales
      allow(I18n.config).to receive(:enforce_available_locales).and_return(false)
    end

    describe "no locale is passed" do
      it "detected locale is empty" do
        expect(controller.detect_locale.to_s).to be_empty
      end

      it "application uses default language" do
        controller.switch_locale do
          expect(I18n.locale.to_s).to eq(default_locale)
        end
      end

      context "with alternate default locale" do
        let(:default_locale) { alt_locale }

        it "application uses organization's default language" do
          controller.switch_locale do
            expect(I18n.locale.to_s).to eq(alt_locale)
          end
        end
      end
    end

    describe "request with unsupported language" do
      before do
        request.headers["Accept-Language"] = "zz"
      end

      it "locale is empty" do
        expect(controller.detect_locale.to_s).to be_empty
      end
    end

    describe "request with 5 chars a 2 chars supported language" do
      before do
        request.headers["Accept-Language"] = "ca-ES"
      end

      it "locale matches requested language" do
        expect(controller.detect_locale.to_s).to eq("ca")
      end
    end

    describe "request with 2 chars a 5 chars supported language" do
      before do
        request.headers["Accept-Language"] = "pt"
      end

      it "locale matches requested language" do
        expect(controller.detect_locale.to_s).to eq("pt-BR")
      end
    end

    describe "request with a regional language preferred over a supported language" do
      before do
        request.headers["Accept-Language"] = "ca-ES,en;q=0.1"
      end

      it "locale matches the preferred language" do
        expect(controller.detect_locale.to_s).to eq("ca")
      end
    end

    describe "request with an uppercase supported language" do
      before do
        request.headers["Accept-Language"] = "PT-br"
      end

      it "locale matches the available locale" do
        expect(controller.detect_locale.to_s).to eq("pt-BR")
      end
    end

    describe "request with GET locale parameter" do
      before do
        request.headers["Accept-Language"] = "ca-ES"
        controller.params[:locale] = "de"
      end

      it "locale matches GET language" do
        expect(controller.detect_locale.to_s).to eq("de")
      end
    end

    describe "request with GET invalid locale parameter" do
      before do
        request.headers["Accept-Language"] = "ca-ES"
        controller.params[:locale] = "foo"
      end

      it "application uses default locale" do
        controller.switch_locale do
          expect(I18n.locale.to_s).to eq(default_locale)
        end
      end
    end

    describe "request without any detectable language" do
      it "does not save the default locale in the session" do
        controller.switch_locale do
          expect(I18n.locale.to_s).to eq(default_locale)
        end

        expect(controller.session[:user_locale]).to be_nil
      end
    end

    describe "request with bracketed locale parameter" do
      [["ca"], { "a" => "ca" }].each do |locale|
        context "when the locale is #{locale.inspect}" do
          before do
            controller.params[:locale] = locale
          end

          it "uses the default locale without saving it in the session" do
            expect do
              controller.switch_locale do
                expect(I18n.locale.to_s).to eq(default_locale)
              end
            end.not_to raise_error

            expect(controller.session[:user_locale]).to be_nil
          end
        end
      end
    end

    describe "request with header defined language" do
      before do
        request.headers["Accept-Language"] = "ca"
      end

      it "saves the detected locale in the session" do
        controller.switch_locale do
          expect(I18n.locale.to_s).to eq("ca")
        end

        expect(controller.session[:user_locale]).to eq("ca")
      end
    end

    describe "request with session defined language" do
      before do
        controller.session[:user_locale] = "ca"
      end

      it "application uses session language" do
        controller.switch_locale do
          expect(I18n.locale.to_s).to eq("ca")
        end
      end
    end

    describe "request with user session" do
      let(:user) { create(:user, :confirmed, locale: "de", organization:) }

      before do
        allow(controller).to receive(:current_user) { user }
        controller.session[:user_locale] = "ca"
      end

      it "application uses user language" do
        controller.switch_locale do
          expect(I18n.locale.to_s).to eq("de")
        end
      end
    end

    describe "#canonical_url" do
      let!(:organization) { create(:organization, default_locale:) }

      before do
        allow(Decidim).to receive(:default_locale).and_return default_locale
        allow(Decidim).to receive(:available_locales).and_return available_locales
        allow(I18n.config).to receive(:enforce_available_locales).and_return(false)
      end

      it "prefixes internal URLs with the locale" do
        expect(controller.canonical_url("/foo/bar")).to eq("/en/foo/bar")
      end

      it "changes the link to the correct locale" do
        expect(controller.canonical_url("http://example.com/en/foo/bar", "ca")).to eq("http://example.com/ca/foo/bar")
      end

      it "strips the locale from the url" do
        expect(controller.canonical_url("https://example.com/en/foo/bar?locale=ca", "ca")).to eq("https://example.com/ca/foo/bar")
      end

      it "requesting the same language" do
        expect(controller.canonical_url("https://example.com/ca/foo/bar?locale=ca", "ca")).to eq("https://example.com/ca/foo/bar")
      end

      it "requesting multiple languages at once" do
        expect(controller.canonical_url("https://example.com/en/foo/bar?locale=es", "ca")).to eq("https://example.com/ca/foo/bar")
      end

      it "keeps non-locale path segments that start with locale letters" do
        expect(controller.canonical_url("https://example.com/ca/english/foo/bar?locale=es", "ca")).to eq("https://example.com/ca/english/foo/bar")
      end

      it "returns the default locale when it is not a valid locale" do
        expect(controller.canonical_url("https://example.com/en/foo/bar", "zz")).to eq("https://example.com/en/foo/bar")
      end
    end

    describe "#default_url_options" do
      it "includes the current locale by default" do
        allow(I18n).to receive(:locale).and_return(:en)

        expect(controller.send(:default_url_options)).to eq(locale: "en")
      end

      context "when request script_name already includes locale" do
        before do
          allow(controller.request).to receive(:script_name).and_return("/en/admin")
        end

        it "does not inject locale again" do
          expect(controller.send(:default_url_options)).to eq({})
        end
      end
    end
  end
end
