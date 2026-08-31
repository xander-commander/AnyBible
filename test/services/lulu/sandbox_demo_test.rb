require "test_helper"

class Lulu::SandboxDemoTest < ActiveSupport::TestCase
  class FakeClient
    attr_reader :payload

    def initialize(sandbox: true)
      @sandbox = sandbox
    end

    def sandbox?
      @sandbox
    end

    def create_print_job(payload)
      @payload = payload
      { "id" => 123, "status" => { "name" => "CREATED" } }
    end
  end

  test "creates a one-copy job with Lulu sample files in sandbox" do
    client = FakeClient.new
    result = Lulu::SandboxDemo.new(title: "The Open Canon", client:).call

    assert_equal 123, result["id"]
    assert_equal "The Open Canon", client.payload.dig(:line_items, 0, :title)
    assert_equal 1, client.payload.fetch(:line_items).first.fetch(:quantity)
    assert_equal Lulu::SandboxDemo::POD_PACKAGE_ID, client.payload.dig(:line_items, 0, :printable_normalization, :pod_package_id)
    assert_match(/dropbox\.com/, client.payload.dig(:line_items, 0, :printable_normalization, :interior, :source_url))
    assert_equal "MAIL", client.payload.fetch(:shipping_level)
  end

  test "refuses to create a demo job with a production client" do
    error = assert_raises(Lulu::Client::Error) do
      Lulu::SandboxDemo.new(title: "The Open Canon", client: FakeClient.new(sandbox: false)).call
    end

    assert_match(/only be created.*sandbox/i, error.message)
  end

  test "requires a user supplied Bible title" do
    error = assert_raises(Lulu::Client::Error) do
      Lulu::SandboxDemo.new(title: " ", client: FakeClient.new).call
    end

    assert_match(/Bible title is required/, error.message)
  end
end
