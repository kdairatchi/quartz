require "../spec_helper"
require "http/server"
require "compress/zip"
require "digest/sha256"
require "file_utils"

private def build_zip_bytes : Bytes
  io = IO::Memory.new
  Compress::Zip::Writer.open(io) do |zip|
    zip.add("sdk.opts", "SDK_VERSION=test\n")
    zip.add("include/api.h", "// stub header\n")
  end
  io.to_slice
end

describe Quartz::SDK::Downloader do
  it "streams an HTTP body to a file and verifies sha256" do
    zip_bytes = build_zip_bytes
    sha = Digest::SHA256.hexdigest(zip_bytes)

    server = HTTP::Server.new do |ctx|
      case ctx.request.path
      when "/sdk.zip"
        ctx.response.content_type = "application/zip"
        ctx.response.write(zip_bytes)
      when "/redirect"
        ctx.response.status_code = 302
        ctx.response.headers["Location"] = "/sdk.zip"
      else
        ctx.response.status_code = 404
      end
    end
    address = server.bind_tcp("127.0.0.1", 0)
    spawn { server.listen }

    ENV["QUARTZ_SDK_HOSTS"] = "127.0.0.1"
    begin
      tmp = File.tempname("quartz-dl", ".bin")
      begin
        Quartz::SDK::Downloader.download_to("http://#{address.address}:#{address.port}/redirect", tmp)
        File.exists?(tmp).should be_true
        actual = Digest::SHA256.hexdigest(File.read(tmp))
        actual.should eq sha
      ensure
        File.delete(tmp) if File.exists?(tmp)
      end
    ensure
      server.close
      ENV.delete("QUARTZ_SDK_HOSTS")
    end
  end

  it "extracts a zip into the destination" do
    zip_bytes = build_zip_bytes
    tmp = File.tempname("quartz-zip", ".zip")
    dest = File.tempname("quartz-dest", "")
    begin
      File.write(tmp, zip_bytes)
      Dir.mkdir_p(dest)
      Quartz::SDK::Downloader.extract(tmp, dest, "zip")
      File.exists?(File.join(dest, "sdk.opts")).should be_true
      File.exists?(File.join(dest, "include", "api.h")).should be_true
    ensure
      File.delete(tmp) if File.exists?(tmp)
      FileUtils.rm_rf(dest) if Dir.exists?(dest)
    end
  end
end
