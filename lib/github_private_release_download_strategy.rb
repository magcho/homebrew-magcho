# typed: false
# frozen_string_literal: true

require "download_strategy"
require "utils/github"

# Downloads a release asset from a private GitHub repository.
#
# The formula keeps the normal
#   https://github.com/OWNER/REPO/releases/download/TAG/FILE
# URL; this strategy resolves it to the asset API endpoint and authenticates
# with the same GitHub credentials Homebrew uses elsewhere
# ($HOMEBREW_GITHUB_API_TOKEN, `gh auth token`, or the keychain).
class GitHubPrivateReleaseDownloadStrategy < CurlDownloadStrategy
  URL_PATTERN = %r{\Ahttps://github\.com/([^/]+)/([^/]+)/releases/download/([^/]+)/([^/?#]+)\z}

  def initialize(url, name, version, **meta)
    super
    match = URL_PATTERN.match(url)
    raise ArgumentError, "Invalid GitHub release URL: #{url}" unless match

    _, @owner, @repo, @tag, @filename = *match
  end

  private

  # The github.com URL is not reachable without auth, so skip the HEAD probe.
  def resolve_url_basename_time_file_size(url, timeout: nil)
    [url, @filename, nil, nil, nil, false]
  end

  def _fetch(url:, resolved_url:, timeout:)
    token = GitHub::API.credentials
    if token.blank?
      raise CurlDownloadStrategyError.new(
        url,
        "GitHub credentials are required: set HOMEBREW_GITHUB_API_TOKEN or run `gh auth login`.",
      )
    end

    curl_download asset_api_url,
                  "--header", "Accept: application/octet-stream",
                  "--header", "Authorization: Bearer #{token}",
                  to: temporary_path, timeout:, secrets: [token]
  end

  def asset_api_url
    release = GitHub.get_release(@owner, @repo, @tag)
    asset = release.fetch("assets").find { |a| a["name"] == @filename }
    raise CurlDownloadStrategyError.new(url, "Release asset not found: #{@filename}") unless asset

    asset.fetch("url")
  end
end
