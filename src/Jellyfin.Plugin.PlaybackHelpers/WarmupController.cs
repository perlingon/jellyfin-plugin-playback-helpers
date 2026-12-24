using System.Diagnostics;
using MediaBrowser.Model.Entities;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Library;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.PlaybackHelpers;

/// <summary>
/// Wakes the disks a film or episode lives on before playback starts, so the first seconds
/// don't wait for a spun-down drive. Reads the start and the end of the file, where players
/// look first (headers, then the index of an MP4 or the cues of an MKV), after one small read at a
/// random place: the ends may still be in the server's memory from last time, and then reading
/// them alone would leave the disk asleep.
/// </summary>
[ApiController]
[Route("PlaybackHelpers")]
public class WarmupController : ControllerBase
{
    private const int HeadBytes = 8 * 1024 * 1024;
    private const int TailBytes = 2 * 1024 * 1024;
    private const int ProbeBytes = 4096;

    // Item id -> when it was last read, so opening the same page again doesn't read it again
    private static readonly System.Collections.Concurrent.ConcurrentDictionary<Guid, DateTime> Recent = new();
    private static readonly TimeSpan Cooldown = TimeSpan.FromMinutes(10);

    private readonly ILibraryManager _libraryManager;
    private readonly ILogger<WarmupController> _logger;

    public WarmupController(ILibraryManager libraryManager, ILogger<WarmupController> logger)
    {
        _libraryManager = libraryManager;
        _logger = logger;
    }

    /// <summary>Reads the start and end of the item's file in the background and answers at once.</summary>
    /// <response code="202">The read has started, or the file was read a moment ago.</response>
    /// <response code="404">Not a film, episode or video the server has a file for.</response>
    [HttpPost("Warmup/{itemId}")]
    [Authorize]
    [ProducesResponseType(StatusCodes.Status202Accepted)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public ActionResult Warmup([FromRoute] Guid itemId)
    {
        var item = _libraryManager.GetItemById(itemId);
        if (item is not Video video || item.IsVirtualItem || item.LocationType != LocationType.FileSystem)
        {
            return NotFound();
        }

        var paths = new List<string>();
        paths.Add(video.Path);
        paths.AddRange(video.LocalAlternateVersions);

        var now = DateTime.UtcNow;
        if (Recent.TryGetValue(itemId, out var last) && now - last < Cooldown)
        {
            return Accepted();
        }

        Recent[itemId] = now;
        if (Recent.Count > 500)
        {
            foreach (var old in Recent.Where(p => now - p.Value > Cooldown).Select(p => p.Key).ToList())
            {
                Recent.TryRemove(old, out _);
            }
        }

        _ = Task.Run(() =>
        {
            foreach (var path in paths.Where(p => !string.IsNullOrEmpty(p)).Distinct())
            {
                ReadEnds(path);
            }
        });
        return Accepted();
    }

    private void ReadEnds(string path)
    {
        try
        {
            // Opening the file can be what wakes the disk, so the clock starts before it
            var started = Stopwatch.GetTimestamp();
            using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite, 1, FileOptions.SequentialScan);
            var buffer = new byte[1024 * 1024];
            var middle = stream.Length - HeadBytes - TailBytes;
            if (middle > 0)
            {
                stream.Seek(HeadBytes + Random.Shared.NextInt64(middle), SeekOrigin.Begin);
                _ = stream.Read(buffer, 0, ProbeBytes);
                stream.Seek(0, SeekOrigin.Begin);
            }

            var firstRead = Stopwatch.GetElapsedTime(started);
            var left = HeadBytes;
            while (left > 0)
            {
                var n = stream.Read(buffer, 0, (int)Math.Min(buffer.Length, left));
                if (n <= 0)
                {
                    break;
                }

                left -= n;
            }

            if (stream.Length > HeadBytes + TailBytes)
            {
                stream.Seek(-TailBytes, SeekOrigin.End);
                left = TailBytes;
                while (left > 0)
                {
                    var n = stream.Read(buffer, 0, (int)Math.Min(buffer.Length, left));
                    if (n <= 0)
                    {
                        break;
                    }

                    left -= n;
                }
            }

            _logger.LogInformation(
                "Warmed up {Path} in {Total} ms (disk answered after {First} ms)",
                path,
                (long)Stopwatch.GetElapsedTime(started).TotalMilliseconds,
                (long)firstRead.TotalMilliseconds);
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Could not warm up {Path}", path);
        }
    }
}
