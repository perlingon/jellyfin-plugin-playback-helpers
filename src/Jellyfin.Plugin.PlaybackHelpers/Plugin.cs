using MediaBrowser.Common.Configuration;
using MediaBrowser.Common.Plugins;
using MediaBrowser.Model.Plugins;
using MediaBrowser.Model.Serialization;

namespace Jellyfin.Plugin.PlaybackHelpers;

/// <summary>
/// Playback Helpers: lets a client wake the disk a film or episode lives on before playback starts,
/// so a spun-down drive is ready when the first bytes are asked for. No settings, no pages.
/// </summary>
public class Plugin : BasePlugin<BasePluginConfiguration>
{
    public Plugin(IApplicationPaths applicationPaths, IXmlSerializer xmlSerializer)
        : base(applicationPaths, xmlSerializer)
    {
    }

    public override string Name => "Playback Helpers";

    public override Guid Id => Guid.Parse("b3d1f5a2-6c47-4e0a-9a1d-7f2c8e4b5d90");

    public override string Description =>
        "Small server-side helpers for smoother playback in third-party clients. First feature: wake sleeping disks before playback.";
}
