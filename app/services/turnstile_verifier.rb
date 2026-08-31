require "json"
require "net/http"

class TurnstileVerifier
  SITEVERIFY_URL = URI("https://challenges.cloudflare.com/turnstile/v0/siteverify")
  TEST_SITE_KEY = "1x00000000000000000000AA"
  TEST_SECRET_KEY = "1x0000000000000000000000000000000AA"
  ACTION = "signup"
  MAX_TOKEN_LENGTH = 2_048

  def self.site_key
    ENV["TURNSTILE_SITE_KEY"].presence || (TEST_SITE_KEY unless Rails.env.production?)
  end

  def self.secret_key
    ENV["TURNSTILE_SECRET_KEY"].presence || (TEST_SECRET_KEY unless Rails.env.production?)
  end

  def self.configured?
    site_key.present? && secret_key.present?
  end

  def self.call(token:, remote_ip:, hostname:)
    new(token:, remote_ip:, hostname:).verified?
  end

  def initialize(token:, remote_ip:, hostname:)
    @token = token.to_s
    @remote_ip = remote_ip
    @hostname = hostname
  end

  def verified?
    return false unless self.class.configured?
    return false if @token.blank? || @token.bytesize > MAX_TOKEN_LENGTH

    result = verify_with_cloudflare
    result["success"] == true && result["action"] == ACTION && result["hostname"] == @hostname
  rescue JSON::ParserError, Net::OpenTimeout, Net::ReadTimeout, OpenSSL::SSL::SSLError, SocketError, SystemCallError, EOFError, IOError => error
    Rails.logger.warn("Turnstile verification unavailable: #{error.class}")
    false
  end

  private

  def verify_with_cloudflare
    request = Net::HTTP::Post.new(SITEVERIFY_URL)
    request.set_form_data(
      secret: self.class.secret_key,
      response: @token,
      remoteip: @remote_ip
    )

    http = Net::HTTP.new(SITEVERIFY_URL.host, SITEVERIFY_URL.port)
    http.use_ssl = true
    http.open_timeout = 2
    http.read_timeout = 4
    response = http.request(request)
    return {} unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  end
end
