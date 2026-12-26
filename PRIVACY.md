# Plebeian Privacy Policy

Last updated: December 25, 2026

Plebeian is an app for watching and listening to media from your own Plex,
Jellyfin, or Emby servers. This policy covers the Plebeian app on every
platform.

## The short version

- Plebeian has no servers of its own, ads, or analytics.
- Plebeian stores crash details and logs locally. You can review and share them.
- The app talks directly to the media servers and accounts you connect.

## Data stored on your device

To work, the app keeps the following on your device:

- the addresses of your servers and the access tokens used to sign in
- your profiles, account names, and settings
- your watch progress and playback history
- downloads you choose to save
- cached artwork and library information
- diagnostic logs, which stay on the device unless you save, copy or share them

Access tokens are encrypted before they are saved, but the key is kept on the
same device. Anyone with full access to your device's storage could recover
them.

Your device's own backup feature may include some of this data.

## Data sent to other services

The app only contacts another service to provide a feature you are using. Like
any internet service, it can see your IP address and will handle your data under
its own privacy policy.

- **Your media servers (Plex, Jellyfin, Emby).** The app sends your sign-in
  details, what you browse, search for, and play, your watch progress, and any
  changes you make, such as ratings or artwork you upload. It also identifies
  itself with the app name and version, a randomly generated ID, and your
  device's name and type.
- **Plex.** If you use a Plex account, the app also contacts Plex's own online
  services for sign-in, your profiles and servers, your watchlist, and Plex's
  catalog. See the [Plex privacy policy](https://www.plex.tv/about/privacy-legal/).
- **Discord.** In builds with Discord Rich Presence, you can turn it on in Settings.
  It is off by default. The app then tells the Discord app on your computer what you are
  playing, and Discord shows it on your profile. This can include the title,
  artist or episode, and playback times. The app keeps posters and album art
  out of Discord activity.
- **GitHub and jsDelivr.** Versions of the app that check for updates contact
  these to look for a new release. You can turn off the automatic check in
  Settings.

- **Problem reports.** If you choose Open GitHub from Report a problem, the
  issue form receives your app version and build number. You can review the
  redacted diagnostics, save a text file, or copy the text. You choose what
  to attach or paste. Check for personal details, server names, file paths
  and media titles first. Anyone can read a submitted public issue, including
  its attachments.

The app can also open other apps and websites when you ask it to:

- If you play something in an external player, that player receives the media
  address, which can include an access token for your server.
- Links such as trailers open in your browser or another app.

## Your local network and TV home screen

The app can search your local network for media servers and for other devices
running Plebeian, so you can use one as a remote control.

On some TVs, the app adds the titles, artwork, and progress of what you are
watching to the TV's home screen.

## Security

The app uses encrypted connections (HTTPS) to Plex's online services, GitHub, and
jsDelivr. Connections to your own servers are encrypted only if the server
address uses HTTPS.

## Keeping and deleting your data

Data on your device stays there until you remove it. You can remove a server or
profile, delete downloads, and clear cached images in the app. Clearing the
app's data or uninstalling it removes the rest, except downloads saved to a
folder you chose and any copies in your device's backups.

If you save a diagnostics file, you can delete it from the folder you chose.
You can edit your GitHub issue to remove private details you shared. Public
reports may also be copied by others. To manage data held by GitHub, Plex,
Discord, or your media server, use that service's settings.

## Contact

For privacy questions, contact the maintainer through the
[Plebeian GitHub profile](https://github.com/seanocali).

## Changes

If this policy changes, the new version will be posted here with a new date.
Earlier versions can be seen in this file's history on GitHub.
