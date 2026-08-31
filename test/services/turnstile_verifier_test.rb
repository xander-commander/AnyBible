require "test_helper"

class TurnstileVerifierTest < ActiveSupport::TestCase
  test "accepts successful signup verification for the request hostname" do
    verifier = verifier_with(
      "success" => true,
      "action" => "signup",
      "hostname" => "example.com"
    )

    assert_predicate verifier, :verified?
  end

  test "rejects a token issued for another action" do
    verifier = verifier_with(
      "success" => true,
      "action" => "login",
      "hostname" => "example.com"
    )

    assert_not verifier.verified?
  end

  test "rejects a token issued for another hostname" do
    verifier = verifier_with(
      "success" => true,
      "action" => "signup",
      "hostname" => "attacker.example"
    )

    assert_not verifier.verified?
  end

  test "rejects missing and oversized tokens before making a request" do
    assert_not TurnstileVerifier.new(token: nil, remote_ip: "127.0.0.1", hostname: "example.com").verified?
    assert_not TurnstileVerifier.new(token: "x" * 2_049, remote_ip: "127.0.0.1", hostname: "example.com").verified?
  end

  private

  def verifier_with(result)
    verifier = TurnstileVerifier.new(token: "verified-token", remote_ip: "127.0.0.1", hostname: "example.com")
    verifier.define_singleton_method(:verify_with_cloudflare) { result }
    verifier
  end
end
