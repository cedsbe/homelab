# Media quality and size plan

Plan of 2026-12-18 for the defaults of Radarr, Sonarr and Prowlarr on a small NAS. Nothing here is applied yet. The numbers are a starting point to calibrate with real searches, see "Calibrate first".

## Constraints

Measured on 2026-12-18 from the pods:

| | |
|---|---|
| NAS volume `/volume1` | 1.8 TB, 1.6 TB used (89 %), **217 GB free** |
| `/data/movies` | 567 GB, 221 movies, **2.6 GB per movie on average** |
| `/data/tvShows` | 351 GB, 16 shows, 22 GB per show on average |
| `/data/torrents` | 33 GB, 5 items |
| Jellyfin client side | the M70q iGPU decodes H.264 and HEVC (8 and 10 bit) in hardware, no AV1 |

The volume is shared with other shares (the NAS also exports `/volume1/Movies` and `/volume1/TVShows`, seen earlier). Before adding anything, check in DSM (Storage Analyzer) whether they hold a second copy of the library.

Room to grow: stopping at 95 % full leaves about 125 GB for new downloads. That is about 50 movies at the library average of 2.6 GB, or about 30 at 4 GB. So the size caps matter more than the quality tier.

## What TRaSH Guides say, and where they do not fit

Read on 2026-12-18 by a research agent: the Radarr, Sonarr and Prowlarr sections and the quality, size, naming and hardlink pages. Some long pages were read only partly, the allowed-quality lists of each profile are screenshots that could not be read, and the downloader (qBittorrent), language and "import custom formats" pages were not read. The site showed a banner "Docs built by Pull Request", so it may be a preview build.

- **Defaults are quality first and practically unlimited.** Quality sizes are Preferred 1999 and Max 2000 MB per minute in Radarr, 995 and 1000 in Sonarr (the page says this is "Unlimited"). The Radarr profile "HD Bluray + WEB" quotes 6 to 15 GB for a Bluray 1080p, "Remux + WEB 1080p" 20 to 40 GB.
- **There is no 1080p-only profile.** The closest are "HD Bluray + WEB" (Radarr) and "WEB-1080p" (Sonarr).
- **x265 is blocked by default.** The custom format `x265 (HD)` scores -10000 in the HD profiles. TRaSH says it does not dislike x265 itself, only the usual reasons people use it.
- **The custom formats are the valuable part:** they remove junk (`BR-DISK`, `LQ`, `LQ (Release Title)`, `Extras`, `AV1`), rank release groups (WEB Tier 01 to 03, 1700 / 1650 / 1600) and handle repacks (Repack/Proper 5, 6, 7, with the setting "Proper & Repacks" on "Do Not Prefer").
- **Hardlinks:** one filesystem and one mount for downloads and library, one shared user with `UMASK 022` (or a shared group with `UMASK 002`), never `000`. Our setup already does this: one `/data` mount, all apps as uid 1000.
- **Prowlarr section** only covers a proxy (not needed without a VPN), FlareSolverr (the page says it is "currently non-functional") and indexers with limited APIs. It has no values for priority, seed time or sync.

## Suggested defaults

Principle: **take TRaSH's custom formats and scores, replace its size definitions, and allow x265.** The size limit comes from the quality definitions (MB per minute), not from the profile.

### Radarr, target at most about 4 GB per movie

| Quality (MB per minute) | Min | Preferred | Max |
|---|---|---|---|
| WEBDL-1080p, WEBRip-1080p | 12.5 (TRaSH) | 22 | 33 |
| Bluray-1080p | 20 (TRaSH has 50.8) | 26 | 33 |
| WEBDL-720p, Bluray-720p | 12.5 | 15 | 25 |

- 33 MB per minute is 4.0 GB for a 2 hour movie. Size scales with the runtime: 90 min is 3.0 GB, 150 min is 5.0 GB, 180 min is 5.9 GB. For a hard 4 GB even for long films use 27 (4 GB at 2 h 30).
- Preferred 22 is 2.6 GB for 2 hours, the size of your current average.
- Profile: start from TRaSH "HD Bluray + WEB", allow WEB 1080p, Bluray 1080p (it only fits under the cap as an encode) and 720p as a fallback. Cutoff WEB 1080p. TRaSH's own Bluray minimum (50.8) is above our cap, which is why it is lowered.
- Custom formats: all TRaSH unwanted formats (`-10000`), HQ release group tiers, repack scores, "Proper & Repacks" on "Do Not Prefer". **Change `x265 (HD)` from -10000 to 0.**

### Sonarr, target a reasonable episode

| Quality (MB per minute) | Min | Preferred | Max | 45 min episode | 22 min episode |
|---|---|---|---|---|---|
| WEBDL-1080p, WEBRip-1080p | 15 (TRaSH) | 20 | 30 | up to 1.35 GB | up to 660 MB |
| WEBDL-720p | 10 (TRaSH) | 12 | 20 | up to 900 MB | up to 440 MB |

- Profile: TRaSH "WEB-1080p", with WEB 720p as a fallback. TRaSH has no profile text on Sonarr v5, which is a pre-release, so names may differ.
- Same custom formats as Radarr, with `x265 (HD)` at 0.
- Season packs: TRaSH says a Season Pack custom format with a score above 0 prefers them. They mean fewer torrents to seed on a private tracker. Optional, not planned.

### Why allow x265

It is the biggest lever for size: for the same visual quality an HEVC file is generally much smaller than H.264 (my knowledge, not from TRaSH). Jellyfin decodes it in hardware here. The cost: some clients cannot play HEVC directly and Jellyfin has to transcode, and TRaSH's reasons against it (many x265 encodes of poor sources) stay valid, so keep the `LQ` and release group formats active.

### Prowlarr and TorrentLeech

- App sync stays on Full Sync with the "Standard" profile.
- TorrentLeech is a private tracker: set its seed ratio and seed time in the indexer to the tracker's rules, so Radarr and Sonarr only remove a torrent after the goal is met (hit and run).
- The minimum seeders advice (20 to 70) is for public trackers only.
- No proxy, no FlareSolverr unless a Cloudflare error shows up. If TorrentLeech has API query limits, create the two sync profiles from TRaSH's "limited API" page.

### qBittorrent and hardlinks

- Categories `radarr` and `sonarr` already exist as the apps use them. Use Automatic Torrent Management with save paths `/data/torrents/radarr` and `/data/torrents/sonarr` (TRaSH's downloader page was not read, check it).
- Set the share limits in qBittorrent to the tracker rules (action: pause, not delete).
- Hardlinks mean a seeding torrent and its library file are one file on disk. Space is only freed when **both** are deleted.

### Naming (TRaSH, for Plex, Emby and Jellyfin)

- Movie: `{Movie CleanTitle} {(Release Year)} - {{Edition Tags}} {[MediaInfo 3D]}{[Custom Formats]}{[Quality Full]}{[Mediainfo AudioCodec}{ Mediainfo AudioChannels]}{[MediaInfo VideoDynamicRangeType]}{[Mediainfo VideoCodec]}{-Release Group}`
- Movie folder: `{Movie CleanTitle} ({Release Year})`
- Episode: `{Series CleanTitleWithoutYear} {(Series Year)} - S{season:00}E{episode:00} - {Episode CleanTitle:90} {[Custom Formats]}{[Quality Full]}{[Mediainfo AudioCodec}{ Mediainfo AudioChannels]}{[MediaInfo VideoDynamicRangeType]}{[Mediainfo VideoCodec]}{-Release Group}`
- Series folder `{Series CleanTitleWithoutYear} {(Series Year)}`, season folder `Season {season:00}`
- Turn on "Rename Movies" and "Rename Episodes", "Analyze video files", and Show Advanced.
- **Do not rename the existing library.** The 221 movies and 16 shows already have their own names. Renaming moves the files and Jellyfin can see them as new items. Apply the naming to new downloads only.

## Importing the existing library safely

Use Library Import with the new profile, but **import as unmonitored**. Otherwise Radarr and Sonarr see an existing 2 GB file below the cutoff and start downloading "upgrades", which burns space. Only titles you add later are monitored.

## Safety net

In Settings > Media Management > Importing, set Minimum Free Space to about 50 GB (50000 MB): the apps then refuse an import that would leave less (my knowledge, not from TRaSH).

## Configuration as code (decided: Configarr)

All of this lives in the apps' databases on the PVCs, not in Git, and the TRaSH setup is dozens of custom formats and scores. TRaSH lists tools that sync them from a config file: **Recyclarr** (CLI), **Configarr** (made for Docker and Kubernetes), Notifiarr (Patron feature) and Clonarr (web UI). A Kubernetes CronJob running Recyclarr or Configarr with a config in Git, and the API keys in a SealedSecret, would make the quality definitions, profiles, custom formats and naming reproducible and keep up with TRaSH updates. **Decided: Configarr**, deployed as a CronJob in `kubernetes/apps/media/configarr/` (config in a ConfigMap, API keys in a SealedSecret). The dry run was reviewed and it now applies daily at 04:30, so manual edits to these profiles, formats and sizes in the UI are overwritten. Neither app has a global default profile setting: pick the profile in the library import screen and when adding titles. Naming (`media_naming`) is not synced yet. The TV caps are assumed values, not confirmed.

## Calibrate first

Before the cap goes live, search interactively for three titles you know (a 2 hour movie, a long one and a series) and look at the sizes offered. If nothing fits under 33 MB per minute at 1080p WEB, the cap is too tight and the apps would simply grab nothing: raise it or lean on 720p and x265.

## Order

1. Check the other NAS shares for duplicates, clean the 5 items in `/data/torrents` if they are done seeding.
2. Decided: cap 33 MB/min, x265 allowed, Configarr. Still open: confirm the TV caps.
3. Quality definitions, then profiles and custom formats, then naming and media management.
4. Seed limits in Prowlarr and qBittorrent, categories and save paths.
5. Import the library unmonitored.
6. Test one movie and one episode end to end: size under the cap, same inode in `/data/torrents` and the library, visible in Jellyfin.
7. Review after a week: free space, grabs, files rejected by the cap.

## Not validated

- The numbers above, which are a starting point.
- Whether the TRaSH custom formats and the profile names apply as written to Sonarr v5 and Radarr 7.
- The exact allowed qualities of each TRaSH profile (screenshots).
- The Minimum Free Space setting name and the qBittorrent behavior with category paths.
