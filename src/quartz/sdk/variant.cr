module Quartz
  module SDK
    # Flipper firmware variants quartz can target.
    # URL patterns use `{channel}` as placeholder (dev/rc/release) where applicable.
    struct VariantMetadata
      getter name : String
      getter download_url_pattern : String
      getter default_branch : String
      getter api_version_pattern : String
      getter github_repo : String?

      def initialize(@name, @download_url_pattern, @default_branch, @api_version_pattern, @github_repo = nil)
      end
    end

    enum Variant
      Stock
      Unleashed
      Momentum
      RogueMaster

      def metadata : VariantMetadata
        case self
        in Stock
          VariantMetadata.new(
            name: "stock",
            download_url_pattern: "https://update.flipperzero.one/builds/firmware/{channel}/flipper-z-f7-sdk-{channel}.zip",
            default_branch: "release",
            api_version_pattern: "%d.%d",
            github_repo: "flipperdevices/flipperzero-firmware",
          )
        in Unleashed
          VariantMetadata.new(
            name: "unleashed",
            download_url_pattern: "https://api.github.com/repos/DarkFlippers/unleashed-firmware/releases/{channel}",
            default_branch: "release",
            api_version_pattern: "%d.%d",
            github_repo: "DarkFlippers/unleashed-firmware",
          )
        in Momentum
          VariantMetadata.new(
            name: "momentum",
            download_url_pattern: "https://api.github.com/repos/Next-Flip/Momentum-Firmware/releases/{channel}",
            default_branch: "release",
            api_version_pattern: "%d.%d",
            github_repo: "Next-Flip/Momentum-Firmware",
          )
        in RogueMaster
          VariantMetadata.new(
            name: "roguemaster",
            download_url_pattern: "https://api.github.com/repos/RogueMaster/flipperzero-firmware-wPlugins/releases/{channel}",
            default_branch: "main",
            api_version_pattern: "%d.%d",
            github_repo: "RogueMaster/flipperzero-firmware-wPlugins",
          )
        end
      end

      def self.parse(s : String) : Variant
        case s.downcase
        when "stock", "official" then Stock
        when "unleashed"         then Unleashed
        when "momentum"          then Momentum
        when "roguemaster", "rm" then RogueMaster
        else
          raise Quartz::SDK::Error.new("unknown variant: #{s}")
        end
      end
    end
  end
end
