require "json"
require "net/http"

module Lulu
  class Client
    SANDBOX_URL = "https://api.sandbox.lulu.com".freeze
    PRODUCTION_URL = "https://api.lulu.com".freeze
    TOKEN_PATH = "/auth/realms/glasstree/protocol/openid-connect/token".freeze
    ENVIRONMENTS = %w[sandbox production].freeze

    class Error < StandardError
      attr_reader :status

      def initialize(message, status: nil)
        @status = status
        super(message)
      end
    end

    def self.environment
      ENV.fetch("LULU_ENVIRONMENT", "sandbox")
    end

    def self.configured?
      ENV["LULU_CLIENT_KEY"].present? && ENV["LULU_CLIENT_SECRET"].present? && ENVIRONMENTS.include?(environment)
    end

    def initialize(client_key: ENV["LULU_CLIENT_KEY"], client_secret: ENV["LULU_CLIENT_SECRET"], environment: self.class.environment)
      @client_key = client_key
      @client_secret = client_secret
      @environment = environment
      validate_configuration!
    end

    def sandbox?
      @environment == "sandbox"
    end

    def environment
      @environment
    end

    def connection_check
      response = request_json(:get, "/print-jobs/?page_size=1")
      { "count" => response.fetch("count", 0), "environment" => environment }
    end

    def calculate_cost(payload)
      request_json(:post, "/print-job-cost-calculations/", body: payload)
    end

    def create_print_job(payload)
      request_json(:post, "/print-jobs/", body: payload)
    end

    def cover_dimensions(pod_package_id:, page_count:, unit: "pt")
      request_json(:post, "/cover-dimensions/", body: {
        pod_package_id:,
        interior_page_count: page_count,
        unit:
      })
    end

    private

    def validate_configuration!
      raise Error, "Lulu environment must be sandbox or production." unless ENVIRONMENTS.include?(@environment)
      raise Error, "Lulu API credentials are not configured." if @client_key.blank? || @client_secret.blank?
    end

    def base_url
      sandbox? ? SANDBOX_URL : PRODUCTION_URL
    end

    def access_token
      return @access_token if @access_token.present?

      uri = URI("#{base_url}#{TOKEN_PATH}")
      request = Net::HTTP::Post.new(uri)
      request.basic_auth(@client_key, @client_secret)
      request.set_form_data(grant_type: "client_credentials")
      response = perform(uri, request)
      data = parse_response(response)
      raise Error.new("Lulu rejected the API credentials.", status: response.code.to_i) unless response.is_a?(Net::HTTPSuccess)

      @access_token = data["access_token"].presence || raise(Error, "Lulu did not return an access token.")
    end

    def request_json(method, path, body: nil)
      uri = URI("#{base_url}#{path}")
      request_class = method == :post ? Net::HTTP::Post : Net::HTTP::Get
      request = request_class.new(uri)
      request["Authorization"] = "Bearer #{access_token}"
      request["Accept"] = "application/json"
      if body
        request["Content-Type"] = "application/json"
        request.body = JSON.generate(body)
      end

      response = perform(uri, request)
      data = parse_response(response)
      return data if response.is_a?(Net::HTTPSuccess)

      raise Error.new(api_error_message(data, response.code), status: response.code.to_i)
    end

    def perform(uri, request)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.open_timeout = 4
      http.read_timeout = 20
      http.request(request)
    rescue Net::OpenTimeout, Net::ReadTimeout, OpenSSL::SSL::SSLError, SocketError, SystemCallError, EOFError, IOError => error
      Rails.logger.warn("Lulu API unavailable: #{error.class}")
      raise Error, "Could not reach Lulu. Try again in a moment."
    end

    def parse_response(response)
      JSON.parse(response.body.presence || "{}")
    rescue JSON::ParserError
      raise Error.new("Lulu returned an unreadable response.", status: response.code.to_i)
    end

    def api_error_message(data, status)
      detail = data["detail"] || data["message"] || data["error_description"]
      detail.present? ? "Lulu rejected the request: #{detail}" : "Lulu rejected the request (HTTP #{status})."
    end
  end
end
