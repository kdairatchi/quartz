require "http/client"
require "uri"
require "json"
require "digest/sha256"
require "file_utils"
require "compress/zip"

module Quartz
  module SDK
    # Fetches and extracts an SDK archive for a variant+channel into a target dir.
    #
    # Flow:
    #   1. Resolve (url, sha256?) via variant-specific strategy
    #   2. Stream body to <target>.partial/archive.{zip|tgz}
    #   3. Verify sha256 if expected
    #   4. Extract into <target>.partial
    #   5. Atomic rename <target>.partial -> <target>
    module Downloader
      DEFAULT_TIMEOUT       = 60.seconds
      DEFAULT_MAX_REDIRECTS = 5

      # Allowlist of SDK/firmware hosts. Extend via QUARTZ_SDK_HOSTS (comma-sep).
      # Blocks SSRF via user-controlled URLs: localhost, RFC1918, link-local, cloud metadata.
      ALLOWED_HOSTS = %w[
        update.flipperzero.one
        github.com
        api.github.com
        objects.githubusercontent.com
        codeload.github.com
        raw.githubusercontent.com
      ]

      class UnsafeHostError < Quartz::Error; end

      private def self.assert_safe_url!(url : String)
        uri = URI.parse(url)
        host = uri.host.to_s.downcase
        raise UnsafeHostError.new("blank host in url: #{url}") if host.empty?
        scheme = uri.scheme.to_s.downcase
        extra = (ENV["QUARTZ_SDK_HOSTS"]? || "").split(',').map(&.strip.downcase).reject(&.empty?)
        # Extras are explicit opt-ins (test servers, mirrors) — skip scheme/IP checks for them.
        return if extra.includes?(host)
        raise UnsafeHostError.new("only https allowed: #{url}") unless scheme == "https"
        unless ALLOWED_HOSTS.includes?(host)
          raise UnsafeHostError.new("host not in allowlist: #{host} (set QUARTZ_SDK_HOSTS to extend)")
        end
        if host =~ /^(\d+\.\d+\.\d+\.\d+|\[.*\])$/
          raise UnsafeHostError.new("ip literal hosts blocked: #{host}")
        end
      end

      struct Source
        getter url : String
        getter sha256 : String?
        getter kind : String # "zip" | "tgz"

        def initialize(@url, @sha256, @kind)
        end
      end

      # Public entrypoint. Returns the final target path.
      def self.fetch(variant : Variant, channel : String, target : Path,
                     expected_sha : String? = nil) : Path
        source = resolve(variant, channel)
        sha = expected_sha || source.sha256

        partial = Path[target.to_s + ".partial"]
        FileUtils.rm_rf(partial.to_s) if Dir.exists?(partial.to_s) || File.exists?(partial.to_s)
        FileUtils.mkdir_p(partial.to_s)

        archive = partial / "archive.#{source.kind}"
        download_to(source.url, archive.to_s)

        if sha && !sha.empty?
          actual = Digest::SHA256.hexdigest(File.read(archive.to_s))
          unless actual.downcase == sha.downcase
            FileUtils.rm_rf(partial.to_s)
            raise Quartz::SDK::DownloadFailed.new(
              "sha256 mismatch for #{source.url}: expected=#{sha} actual=#{actual}"
            )
          end
        end

        extract(archive.to_s, partial.to_s, source.kind)
        File.delete(archive.to_s) if File.exists?(archive.to_s)

        FileUtils.rm_rf(target.to_s) if Dir.exists?(target.to_s)
        File.rename(partial.to_s, target.to_s)
        target
      end

      # Exposed for tests & drivers that want to stream to an arbitrary URL.
      def self.download_to(url : String, dest : String,
                           timeout : Time::Span = DEFAULT_TIMEOUT,
                           max_redirects : Int32 = DEFAULT_MAX_REDIRECTS) : Nil
        current = url
        redirects = 0
        loop do
          assert_safe_url!(current)
          uri = URI.parse(current)
          client = HTTP::Client.new(uri)
          client.connect_timeout = timeout
          client.read_timeout = timeout
          path = uri.request_target

          status : HTTP::Status? = nil
          location : String? = nil

          File.open(dest, "w") do |file|
            client.get(path) do |response|
              status = response.status
              if response.status.redirection?
                location = response.headers["Location"]?
                IO.copy(response.body_io, IO::Memory.new)
              else
                unless response.success?
                  raise Quartz::SDK::DownloadFailed.new(
                    "HTTP #{response.status_code} fetching #{current}"
                  )
                end
                IO.copy(response.body_io, file)
              end
            end
          end
          client.close

          if status && status.not_nil!.redirection? && location
            redirects += 1
            if redirects > max_redirects
              raise Quartz::SDK::DownloadFailed.new("too many redirects (#{redirects}) for #{url}")
            end
            current = absolute_url(current, location.not_nil!)
            next
          end
          break
        end
      end

      private def self.absolute_url(base : String, loc : String) : String
        if loc.starts_with?("http://") || loc.starts_with?("https://")
          loc
        else
          u = URI.parse(base)
          if loc.starts_with?("/")
            "#{u.scheme}://#{u.host}#{u.port ? ":#{u.port}" : ""}#{loc}"
          else
            "#{u.scheme}://#{u.host}#{u.port ? ":#{u.port}" : ""}/#{loc}"
          end
        end
      end

      # --- Extraction -----------------------------------------------------

      def self.extract(archive : String, dest : String, kind : String) : Nil
        case kind
        when "zip"
          extract_zip(archive, dest)
        when "tgz"
          extract_tgz(archive, dest)
        else
          raise Quartz::SDK::DownloadFailed.new("unknown archive kind: #{kind}")
        end
      end

      private def self.extract_zip(archive : String, dest : String) : Nil
        Compress::Zip::File.open(archive) do |zip|
          zip.entries.each do |entry|
            # Reject path traversal
            name = entry.filename
            if name.includes?("..") || name.starts_with?("/")
              raise Quartz::SDK::DownloadFailed.new("unsafe zip entry: #{name}")
            end
            full = File.join(dest, name)
            if name.ends_with?("/")
              FileUtils.mkdir_p(full)
              next
            end
            FileUtils.mkdir_p(File.dirname(full))
            entry.open do |io|
              File.open(full, "w") { |f| IO.copy(io, f) }
            end
          end
        end
      end

      private def self.extract_tgz(archive : String, dest : String) : Nil
        status = Process.run("tar", ["-xzf", archive, "-C", dest])
        unless status.success?
          raise Quartz::SDK::DownloadFailed.new("tar failed extracting #{archive}")
        end
      end

      # --- Source resolution ---------------------------------------------

      def self.resolve(variant : Variant, channel : String) : Source
        case variant
        in Variant::Stock
          resolve_stock(channel)
        in Variant::Unleashed
          resolve_github_asset("DarkFlippers/unleashed-firmware", channel, "tgz", /\.tgz$/)
        in Variant::Momentum
          resolve_github_asset("Next-Flip/Momentum-Firmware", channel, "tgz", /\.tgz$/)
        in Variant::RogueMaster
          resolve_github_asset("RogueMaster/flipperzero-firmware-wPlugins", channel, "zip", /\.zip$/)
        end
      end

      private def self.resolve_stock(channel : String) : Source
        body = http_get_string("https://update.flipperzero.one/firmware/directory.json")
        json = JSON.parse(body)
        channels = json["channels"]?.try(&.as_a?) || raise Quartz::SDK::DownloadFailed.new("directory.json: no channels")
        requested = channel == "latest" ? "release" : channel
        ch = channels.find { |c| c["id"]?.to_s == requested } ||
             raise Quartz::SDK::DownloadFailed.new("channel #{requested} not in directory.json")
        versions = ch["versions"].as_a
        raise Quartz::SDK::DownloadFailed.new("no versions for channel #{requested}") if versions.empty?
        version = versions.first
        files = version["files"].as_a
        sdk_file = files.find do |f|
          f["target"]?.to_s == "f7" && f["type"]?.to_s == "sdk_zip"
        end
        raise Quartz::SDK::DownloadFailed.new("no f7/sdk_zip file in channel #{requested}") unless sdk_file
        url = sdk_file["url"].as_s
        sha = sdk_file["sha256"]?.try(&.as_s?)
        Source.new(url, sha, "zip")
      end

      private def self.resolve_github_asset(repo : String, channel : String,
                                            kind : String, pattern : Regex) : Source
        path = channel == "latest" || channel == "release" ? "latest" : "tags/#{channel}"
        api = "https://api.github.com/repos/#{repo}/releases/#{path}"
        body = http_get_string(api, headers: HTTP::Headers{
          "Accept"     => "application/vnd.github+json",
          "User-Agent" => "quartz-sdk/0.1",
        })
        json = JSON.parse(body)
        assets = json["assets"]?.try(&.as_a?) || raise Quartz::SDK::DownloadFailed.new("GitHub release #{repo}: no assets")
        asset = assets.find { |a| (a["name"]?.to_s =~ pattern) && !(a["name"].as_s.includes?("update")) } ||
                assets.find { |a| a["name"]?.to_s =~ pattern }
        raise Quartz::SDK::DownloadFailed.new("no #{kind} asset in #{repo}@#{path}") unless asset
        url = asset["browser_download_url"].as_s
        Source.new(url, nil, kind)
      end

      private def self.http_get_string(url : String, headers : HTTP::Headers? = nil) : String
        assert_safe_url!(url)
        uri = URI.parse(url)
        client = HTTP::Client.new(uri)
        client.connect_timeout = DEFAULT_TIMEOUT
        client.read_timeout = DEFAULT_TIMEOUT
        response = client.get(uri.request_target, headers: headers)
        client.close
        if response.status.redirection? && (loc = response.headers["Location"]?)
          return http_get_string(absolute_url(url, loc), headers)
        end
        unless response.success?
          raise Quartz::SDK::DownloadFailed.new("HTTP #{response.status_code} fetching #{url}")
        end
        response.body
      end
    end
  end
end
