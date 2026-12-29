# frozen_string_literal: true

require "json"

module Decidim
  module Api
    module Middleware
      # Validates the multipart payload before `ApolloUploadServer::Middleware` maps the file
      # parts to the operation variables.
      #
      # The gem parses `operations` and `map` without validating them and assigns every file
      # part to whatever the path resolves to. A malformed payload therefore raised an
      # unhandled exception (HTTP 500), and a path which is not an upload variable placed the
      # file object inside a regular field, storing the client-controlled filename in the
      # record. This middleware answers 400 for those payloads and only lets through the paths
      # which resolve to an upload placeholder, which is the null value the operation declares
      # for an upload variable.
      class MultipartUploadValidation
        # Raised when the multipart payload cannot be executed.
        class InvalidPayload < StandardError; end

        # Public: Initializes the Rack Middleware.
        #
        # app - The Rack application
        def initialize(app)
          @app = app
        end

        # Public: Main entry point for a Rack Middleware.
        #
        # env - A Hash.
        def call(env)
          request = Rack::Request.new(env)
          return @app.call(env) unless multipart?(request)

          params = request.params
          return @app.call(env) unless params["operations"].present? && params["map"].present?

          validate!(params)
          @app.call(env)
        rescue InvalidPayload, ApolloUploadServer::GraphQLDataBuilder::OutOfBounds => e
          error_response(e.message)
        end

        private

        def multipart?(request)
          request.content_type.to_s.include?("multipart/form-data")
        end

        def validate!(params)
          operations = parse(params["operations"], "operations")
          file_mapper = parse(params["map"], "map")

          # The controller executes a single operation, so an array of operations is not
          # something this API can run.
          raise InvalidPayload, I18n.t("decidim.api.errors.specific.invalid_operations") unless operations.is_a?(Hash)
          raise InvalidPayload, I18n.t("decidim.api.errors.specific.invalid_map") unless file_mapper.is_a?(Hash)

          file_mapper.each do |_index, paths|
            raise InvalidPayload, I18n.t("decidim.api.errors.specific.invalid_map") unless paths.is_a?(Array)

            paths.each { |path| validate_path!(operations, path.to_s) }
          end
        end

        def parse(value, field)
          JSON.parse(value)
        rescue JSON::ParserError, TypeError
          raise InvalidPayload, I18n.t("decidim.api.errors.specific.invalid_json", field:)
        end

        def validate_path!(operations, path)
          segments = path.split(".")
          raise InvalidPayload, path_error(path) unless segments.first == "variables" && segments.size > 1

          parent = dig(operations, segments[0..-2])
          raise InvalidPayload, path_error(path) unless placeholder?(parent, segments.last)
        end

        # `Hash#dig` cannot take a String for an array element, so walk the segments and
        # convert the numeric ones.
        def dig(object, segments)
          segments.reduce(object) do |element, segment|
            next element if element.nil?

            case element
            when Array
              index = parse_index(segment)
              index ? element[index] : nil
            when Hash
              element[segment]
            end
          end
        end

        def placeholder?(parent, key)
          case parent
          when Hash
            parent.has_key?(key) && parent[key].nil?
          when Array
            index = parse_index(key)
            index && index < parent.size && parent[index].nil?
          else
            false
          end
        end

        def parse_index(segment)
          Integer(segment)
        rescue ArgumentError, TypeError
          nil
        end

        def path_error(path)
          I18n.t("decidim.api.errors.specific.invalid_upload_path", path:)
        end

        def error_response(message)
          body = {
            "errors" => [{ "message" => message, "extensions" => { "code" => "VALIDATION_ERROR" } }],
            "data" => {}
          }.to_json

          [400, { "content-type" => "application/json", "content-length" => body.bytesize.to_s }, [body]]
        end
      end
    end
  end
end
